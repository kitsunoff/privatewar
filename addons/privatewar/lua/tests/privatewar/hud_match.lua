-- Independent match settings, replicated HUD selection and mixed popup queues.
---@return PW.HudLib
local function hud() return assert(PW.HUD) end

local keys = { "radar", "hitmarker", "vitals", "weapon", "equipment", "scorepopups", "medals" }

---@param key string
---@return integer
local function blocked(key)
    return hud()._MatchMask("LIVE", function(id) return id ~= "hud." .. key end)
end

return {
    groupName = "PW HUD match settings",
    afterEach = function(state)
        if state.registry then state.registry._Release() end
    end,
    cases = {
        {
            name = "Seven independent match booleans default on and opt into weapon playlists",
            func = function()
                local module = assert(PW.Modules.Get("hud")) --[[@as PW.Module]]
                local settings = assert(module.Settings)
                ---@type table<integer, boolean>, table<string, boolean>
                local seen, custom = {}, {}
                for _, group in ipairs(PW.Settings.GetGroups("match")) do
                    for _, field in ipairs(group.fields) do custom[field.def.id] = true end
                end
                for _, key in ipairs(keys) do
                    expect(custom["hud." .. key]).to.beTrue()
                    local field = assert(settings[key])
                    expect(field.scope).to.equal("match")
                    expect(field.type).to.equal("bool")
                    expect(field.default).to.beTrue()
                    expect(field.weaponPlaylist).to.beTrue()
                    local mask = blocked(key)
                    expect(mask ~= 0 and not seen[mask]).to.beTrue()
                    seen[mask] = true
                end
            end
        },
        {
            name = "Phase publisher retains flags for late join and clears on vote, abort or ordinary next match",
            func = function()
                ---@type table, table<string, integer>
                local module, globals = {}, {}
                local source = assert(CompileFile("privatewar/modules/hud/init.lua"))
                local enabled = false
                setfenv(source, setmetatable({ MODULE = module, PW = {
                    HUD = hud(), Setting = function(id) return enabled or id ~= "hud.weapon" end
                }, SetGlobal2Int = function(key, value) globals[key] = value end }, { __index = _G }))
                source()
                for _, phase in ipairs({ "PREMATCH", "LIVE", "POSTMATCH", "VOTE", "PREMATCH", "LOBBY" }) do
                    module:PW_PhaseChange(phase)
                    local outside = phase == "VOTE" or phase == "LOBBY"
                    expect(globals.pw_hud_mask).to.equal(outside and 0 or blocked("weapon"))
                end
                enabled = true
                module:PW_PhaseChange("PREMATCH")
                expect(globals.pw_hud_mask).to.equal(0)
            end
        },
        {
            name = "A same-phase mask change rebuilds selection without disabling other elements or mixed popups",
            func = function(test)
                local registry = PW.Registry.New("test_hud_match", { preRegister = function() end })
                test.registry = registry
                ---@type table<string, boolean>
                local drawn = {}
                local ids = { "radar", "hitmarker", "vitals", "weapon", "equipment", "popups", "streaks",
                    "perk_cards", "voice", "dom", "match_status" }
                for _, id in ipairs(ids) do
                    registry.Register({ Draw = function() drawn[id] = true end }, id)
                end
                registry.ResolveAll()
                local state = hud()._NewState()
                for index = 1, #keys + 1 do
                    local key = keys[index] or "none"
                    drawn = {}
                    hud()._Paint(state, registry, "LIVE", { mask = blocked(key) })
                    for _, id in ipairs(ids) do
                        expect(drawn[id] == true).to.equal(id ~= key)
                    end
                end
            end
        },
        {
            name = "Joining with pw_hud 0 reads the current restrictions before painting and releases them on exit",
            func = function()
                local lib = setmetatable({}, { __index = hud() })
                ---@type table<string, function>, table
                local hooks, module = {}, {}
                local phase, mask = "LIVE", blocked("weapon")
                local source = assert(CompileFile("privatewar/modules/hud/cl_init.lua"))
                setfenv(source, setmetatable({
                    CLIENT = true, SERVER = false, MODULE = module,
                    PW = { HUD = lib, Phase = { GetPhase = function() return phase end },
                        HookFor = function(_, name, fn) hooks[name] = fn end },
                    hook = { Add = function(name, _, fn) hooks[name] = fn end },
                    CreateClientConVar = function() return { GetBool = function() return false end } end,
                    GetGlobal2Int = function(key, default) return key == "pw_hud_mask" and mask or default end
                }, { __index = _G }))
                source()
                for _, current in ipairs({ "LIVE", "POSTMATCH", "PREMATCH" }) do
                    phase = current
                    expect(hooks.HUDShouldDraw(module, "CHudAmmo")).to.beFalse()
                    expect(hooks.HUDShouldDraw(module, "CHudHealth") == nil).to.beTrue()
                end
                phase = "LOBBY"
                expect(hooks.HUDShouldDraw(module, "CHudAmmo") == nil).to.beTrue()
                phase, mask = "LIVE", 0
                expect(hooks.HUDShouldDraw(module, "CHudAmmo") == nil).to.beTrue()
            end
        },
        {
            name = "Forced native suppression is independent even with pw_hud 0 or no replacement",
            func = function()
                local hide = hud()._NativeHidden
                for _, name in ipairs({ "CHudHealth", "CHudBattery", "CHudAmmo", "CHudSecondaryAmmo", "CHudCrosshair",
                    "CHudDeathNotice", "CHudScoreboard" }) do
                    for _, active in ipairs({ false, true }) do
                        expect(hide(name, nil, "LIVE", active, blocked("vitals"))).to.equal(
                            name == "CHudHealth" or name == "CHudBattery")
                        expect(hide(name, nil, "LIVE", active, blocked("weapon"))).to.equal(
                            name == "CHudAmmo" or name == "CHudSecondaryAmmo")
                        expect(hide(name, nil, "LIVE", active, 0)).to.beFalse()
                        expect(hide(name, nil, "LOBBY", active, blocked("weapon"))).to.beFalse()
                    end
                end
            end
        },
        {
            name = "Client drops blocked events before queueing, never downgrades medals to score popups",
            func = function()
                local mask, id, phase = blocked("medals"), "first", "LIVE"
                local lib = setmetatable({ _ReadMask = function() return mask end }, { __index = hud() })
                ---@type table<string, function>
                local receivers = {}
                local scores, medals = lib._PopupNew(), lib._MedalNew()
                local pw = {
                    _HudPopups = scores, _HudMedals = medals,
                    HUD = lib, Phase = { GetPhase = function() return phase end }, HookFor = function() end,
                    Medals = { Ids = { "first" } }, Registries = { score_events = { Get = function(key)
                        return { Name = key, Medal = key == "first", IsValid = function() return true end }
                    end } }
                }
                local source = assert(CompileFile("privatewar/hud/popups.lua"))
                setfenv(source, setmetatable({ CLIENT = true, SERVER = false, HUDELEMENT = {}, PW = pw,
                    language = { GetPhrase = function(key) return key end },
                    net = { Receive = function(name, fn) receivers[name] = fn end,
                        ReadString = function() return id end, ReadUInt = function() return 10 end }
                }, { __index = _G }))
                source()
                local receive = assert(receivers.pw_score_popup)
                receive()
                expect(medals.count + scores.count).to.equal(0)
                id = "kill"
                receive()
                mask = blocked("scorepopups")
                receive()
                expect(scores.list[1].points).to.equal(10)
                id = "first"
                receive()
                phase, mask = "LOBBY", 0
                receive()
                expect(medals.count).to.equal(1)
            end
        },
        {
            name = "Score and medal filters preserve unlocks and level ups, exit retires even undrawn entries",
            func = function()
                local lib = hud()
                for _, key in ipairs({ "scorepopups", "medals" }) do
                    local scores, medals = lib._PopupNew(), lib._MedalNew()
                    lib._PopupAdd(scores, "kill", "Kill", 100, 1)
                    lib._MedalAdd(medals, "first", "First", 10, 1)
                    lib._MedalCurrent(medals, 1)
                    lib._QueueUnlock(medals, { "a", "b" }, "event", "LIVE")
                    lib._MedalAdd(medals, "last", "Last", 20, 2)
                    lib._LevelUpAdd(medals, 5)
                    lib._FilterPopups(scores, medals, "LIVE", blocked(key))
                    expect(scores.count).to.equal(key == "medals" and 1 or 0)
                    expect(medals.count).to.equal(key == "medals" and 2 or 4)
                    if key == "medals" then
                        expect(medals.list[1].kind).to.equal("unlock")
                        expect(medals.list[2].kind).to.equal("levelup")
                    end
                    lib._FilterPopups(scores, medals, "VOTE", 0)
                    expect(scores.count + medals.count).to.equal(0)
                    expect(#scores.list + #medals.list).to.equal(0)
                end
            end
        }
    }
}
