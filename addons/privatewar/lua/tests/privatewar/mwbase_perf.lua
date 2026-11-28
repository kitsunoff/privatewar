-- T-3.8 MW Base performance profile, the T-11.8 analogue (changes/planned/mwbase-integration.md sections 6 and 8.2;
-- 04-weapons.md d.7). Pure cases run the shared helper PW.WeaponConVars over fake ConVars and an in-memory backup
-- with the MW Base profile tables, and the per-weapon cut rules over plain facts; they need only the addon
-- privatewar-mwbase. The live cases need MW Base and are skipped with one log line without it.

---Fails the case when a value is nil; returns it narrowed for the type checker.
---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.MwBaseLib
local function lib()
    return must(rawget(PW, "MwBase") --[[@as PW.MwBaseLib?]])
end

---@return PW.WeaponConVarsLib
local function helper()
    return must(rawget(PW, "WeaponConVars") --[[@as PW.WeaponConVarsLib?]])
end

---@type table<string, boolean>
local logged = {}

---@return boolean
local function noAddon()
    if rawget(PW, "MwBase") ~= nil and rawget(PW, "WeaponConVars") ~= nil then return false end
    if not logged.addon then
        logged.addon = true
        print("[PW] MW Base perf cases SKIPPED: PW.MwBase is missing, the addon privatewar-mwbase is not mounted")
    end
    return true
end

---@return boolean
local function noMw()
    if noAddon() then return true end
    if rawget(_G, "MW_ATTS") ~= nil and weapons.GetStored("mg_base") ~= nil then return false end
    if not logged.mw then
        logged.mw = true
        print("[PW] MW Base perf live cases SKIPPED: MW Base is not installed (the global MW_ATTS is missing)")
    end
    return true
end

---Fake ConVars for one realm of the profile: every ConVar of the realm at value; returns the table and a copy.
---@param realm "server"|"client"
---@param value string
---@return table<string, string> current
---@return table<string, string> original
local function fakeConVars(realm, value)
    ---@type table<string, string>
    local current = {}
    ---@type table<string, string>
    local original = {}
    for name in pairs(lib().PerfConVars[realm]) do current[name], original[name] = value, value end
    return current, original
end

---@param current table<string, string>
---@param onSet? fun()
---@return PW.ConVarIO
local function fakeIO(current, onSet)
    return {
        get = function(name) return current[name] end,
        set = function(name, value)
            if onSet ~= nil then onSet() end
            current[name] = value
        end
    }
end

---@return PW.ConVarBackup backup
---@return { data: table<string, string>?, writes: integer } box
local function fakeBackup()
    ---@type { data: table<string, string>?, writes: integer }
    local box = { data = nil, writes = 0 }
    ---@type PW.ConVarBackup
    local backup = {
        read = function() return box.data ~= nil and table.Copy(box.data) or nil end,
        write = function(values)
            box.writes = box.writes + 1
            box.data = table.Copy(values)
        end,
        remove = function() box.data = nil end
    }
    return backup, box
end

---@return PW.ConVarSwap
local function newSwap()
    return { on = false, saved = {} }
end

---@param realm "server"|"client"
---@param localCarried boolean
---@param botOwned boolean
---@return PW.MwPerfFacts
local function facts(realm, localCarried, botOwned)
    return { realm = realm, localCarried = localCarried, botOwned = botOwned }
end

local realms = { "server", "client" }

---A bot for the live cases, created on demand and kicked by the group's afterAll.
---@param state table<string, any>
---@return Player
local function bot(state)
    local fixture = state.fixture --[[@as table<string, Player>]]
    local found = fixture.bot
    if found == nil or not IsValid(found) then
        found = player.CreateNextBot("PW mw perf test")
        assert(IsValid(found), "could not create a bot: needs a listen server with free slots")
        fixture.bot = found
    end
    if not found:Alive() then found:Spawn() end
    return found
end

---The first spawnable MW Base assault rifle (any MW gun when there is none).
---@return string
local function rifle()
    ---@type string?
    local any = nil
    for _, listed in ipairs(weapons.GetList() --[[@as table<string, any>[] ]]) do
        local class = listed.ClassName
        if isstring(class) and class ~= "mg_base" and weapons.IsBasedOn(class, "mg_base") and listed.Spawnable == true
            and istable(listed.Customization) then
            if listed.SubCategory == "Assault Rifles" then return class end
            any = any or class
        end
    end
    return must(any)
end

return {
    groupName = "PW MW Base performance profile",
    beforeAll = function(state)
        state.fixture = {} -- case state is copied; the bot lives in the shared fixture table
    end,
    afterAll = function(state)
        local found = (state.fixture --[[@as table<string, Player>]]).bot
        if found ~= nil and IsValid(found) then found:Kick("PW mw perf test finished") end
    end,
    cases = {
        {
            name = "Perf: deck maps exactly to the client and server values of the profile table; off is empty",
            skip = noAddon,
            func = function()
                expect(lib().PerfConVars.client).to.deepEqual({ mgbase_fx_blur = "0", mgbase_fx_debris = "0" })
                expect(lib().PerfConVars.server).to.deepEqual({
                    mgbase_sv_full_penetration = "0", mgbase_debug_range = "0", mgbase_debug_reverb = "0",
                    mgbase_debug_projectiles = "0"
                })
                for _, realm in ipairs(realms) do
                    expect(helper().PerfValues("deck", lib().PerfConVars[realm])).to.deepEqual(lib().PerfConVars[realm])
                    expect(helper().PerfValues("off", lib().PerfConVars[realm])).to.deepEqual({})
                end
                expect(table.concat(lib().PerfProfiles, " ")).to.equal("deck off")
                for name in pairs(lib().PerfConVars.client) do expect(lib().PerfConVars.server[name]).to.beNil() end
                expect(lib().PerfBackupPath("server")).to.equal("privatewar/mwbase_perf_server.json")
                expect(lib().PerfBackupPath("client")).to.equal("privatewar/mwbase_perf_client.json")
                local opts = lib().PerfOptions("server", fakeIO({}))
                expect(opts.setting).to.equal("mwbase.perf")
                expect(opts.prefix).to.equal("mwbase")
                expect(opts.label).to.equal("MW Base")
                expect(opts.values).to.equal(lib().PerfConVars.server)
                expect(opts.store).to.equal(PW._MwBase.perf)
            end
        },
        {
            name = "Perf: deck per-weapon cuts are reverb, ricochet and third-person shells; penetration and bot " ..
                "tracers stay off",
            skip = noAddon,
            func = function()
                expect(lib().PerfWeaponCuts.deck).to.deepEqual({ reverb = true, ricochet = true, tp_shells = true,
                    penetration = false, bot_tracers = false })
                expect(next(lib().PerfWeaponCuts.off or {})).to.beNil()
                expect(lib().PerfCutRealms).to.deepEqual({ reverb = "both", ricochet = "both", tp_shells = "client",
                    penetration = "both", bot_tracers = "server" })
                expect(lib()._PerfCuts("deck", facts("client", false, true))).to.deepEqual({ "reverb", "ricochet",
                    "tp_shells" })
                expect(lib()._PerfCuts("deck", facts("server", false, true))).to.deepEqual({ "reverb", "ricochet" })
                expect(lib()._PerfCuts("off", facts("client", false, true))).to.deepEqual({})
                expect(lib()._PerfCuts("unknown", facts("server", false, false))).to.deepEqual({})
            end
        },
        {
            name = "Perf: mwbase.perf is a host setting in the schema, deck by default, with a description",
            skip = noAddon,
            func = function()
                ---@type PW.SettingDef?
                local found = nil
                for _, group in ipairs(PW.Settings.GetGroups("server")) do
                    for _, field in ipairs(group.fields) do
                        if field.def.id == "mwbase.perf" then found = field.def end
                    end
                end
                local def = must(found)
                expect(def.scope).to.equal("server")
                expect(def.type).to.equal("enum")
                expect(def.default).to.equal("deck")
                expect(table.concat(must(def.options), " ")).to.equal("deck off")
                expect(def.label).to.equal("MW Base performance profile")
                expect(string.find(must(def.description), "Steam Deck", 1, true)).toNot.beNil()
            end
        },
        {
            name = "Perf: deck sets the values of its realm and backs up the originals; off restores, drops the backup",
            skip = noAddon,
            func = function()
                for _, realm in ipairs(realms) do
                    local values = lib().PerfConVars[realm]
                    local current, original = fakeConVars(realm, "5")
                    local backup, box = fakeBackup()
                    local swap = newSwap()
                    helper().ApplyPerf(swap, "deck", values, fakeIO(current), backup)
                    for name, value in pairs(values) do expect(current[name]).to.equal(value) end
                    expect(box.data).to.deepEqual(original)
                    expect(box.writes).to.equal(1)
                    helper().ApplyPerf(swap, "off", values, fakeIO(current), backup)
                    expect(current).to.deepEqual(original)
                    expect(next(swap.saved)).to.beNil()
                    expect(box.data).to.beNil()
                end
            end
        },
        {
            name = "Perf: applying deck twice keeps the player's originals in the swap and the backup",
            skip = noAddon,
            func = function()
                for _, realm in ipairs(realms) do
                    local values = lib().PerfConVars[realm]
                    local current, original = fakeConVars(realm, "5")
                    local backup, box = fakeBackup()
                    local swap = newSwap()
                    helper().ApplyPerf(swap, "deck", values, fakeIO(current), backup)
                    helper().ApplyPerf(swap, "deck", values, fakeIO(current), backup)
                    expect(box.writes).to.equal(1)
                    expect(swap.saved).to.deepEqual(original)
                    expect(box.data).to.deepEqual(original)
                end
            end
        },
        {
            name = "Perf: a missing ConVar (MW Base not installed or another version) is skipped without error",
            skip = noAddon,
            func = function()
                for _, realm in ipairs(realms) do
                    local values = lib().PerfConVars[realm]
                    local current, original = fakeConVars(realm, "5")
                    local missing = next(values) --[[@as string]]
                    current[missing], original[missing] = nil, nil
                    local backup, box = fakeBackup()
                    local swap = newSwap()
                    helper().ApplyPerf(swap, "deck", values, fakeIO(current), backup)
                    expect(current[missing]).to.beNil()
                    expect(box.data).to.deepEqual(original)
                    helper().RestorePerf(swap, values, fakeIO(current), backup)
                    expect(current).to.deepEqual(original)
                    ---@type table<string, string>
                    local none = {}
                    helper().ApplyPerf(newSwap(), "deck", values, fakeIO(none), backup)
                    expect(next(none)).to.beNil()
                    expect(box.data).to.deepEqual({})
                end
            end
        },
        {
            name = "Perf: off leaves MW Base alone after the restore; the player's later changes stay",
            skip = noAddon,
            func = function()
                for _, realm in ipairs(realms) do
                    local values = lib().PerfConVars[realm]
                    local current = fakeConVars(realm, "5")
                    local backup, box = fakeBackup()
                    local sets = 0
                    local io = fakeIO(current, function() sets = sets + 1 end)
                    local swap = newSwap()
                    helper().ApplyPerf(swap, "off", values, io, backup)
                    expect(sets).to.equal(0)
                    expect(box.writes).to.equal(0)
                    helper().ApplyPerf(swap, "deck", values, io, backup)
                    helper().ApplyPerf(swap, "off", values, io, backup)
                    for name in pairs(current) do current[name] = "9" end
                    local afterRestore = sets
                    helper().ApplyPerf(swap, "off", values, io, backup)
                    expect(sets).to.equal(afterRestore)
                    for _, value in pairs(current) do expect(value).to.equal("9") end
                end
            end
        },
        {
            name = "Perf: ShutDown restores the originals, the lock and the HUD values and deletes the backup",
            skip = noAddon,
            func = function()
                ---@type table<string, string>
                local current = { mgbase_sv_customization = "1", mgbase_sv_customization_limit = "3",
                    mgbase_hud_firemode = "1", mgbase_hud_controls = "1" }
                for name in pairs(lib().PerfConVars.server) do current[name] = "1" end
                for name in pairs(lib().PerfConVars.client) do current[name] = "1" end
                local original = table.Copy(current) --[[@as table<string, string>]]
                local io = fakeIO(current)
                local lock, hud, server, client = newSwap(), newSwap(), newSwap(), newSwap()
                local serverBackup, serverBox = fakeBackup()
                local clientBackup, clientBox = fakeBackup()
                helper().Swap(lock, lib().LockConVars, true, io)
                helper().Swap(hud, lib().ClientHudConVars, true, io)
                helper().ApplyPerf(server, "deck", lib().PerfConVars.server, io, serverBackup)
                helper().ApplyPerf(client, "deck", lib().PerfConVars.client, io, clientBackup)
                expect(current.mgbase_sv_customization).to.equal("0")
                expect(current.mgbase_hud_controls).to.equal("0")
                -- What the two realms' ShutDown hooks do.
                helper().Swap(lock, lib().LockConVars, false, io)
                helper().RestorePerf(server, lib().PerfConVars.server, io, serverBackup)
                helper().Swap(hud, lib().ClientHudConVars, false, io)
                helper().RestorePerf(client, lib().PerfConVars.client, io, clientBackup)
                expect(current).to.deepEqual(original)
                expect(serverBox.data).to.beNil()
                expect(clientBox.data).to.beNil()
                local module = must(PW.Modules.Get("mwbase")) --[[@as table<string, any>]]
                local hooks = must(rawget(module, "_EngineHooks")) --[[@as table<string, function>]]
                expect(isfunction(hooks.ShutDown)).to.beTrue()
                expect(isfunction(hooks.Think)).to.beTrue()
            end
        },
        {
            name = "Perf: a backup left without ShutDown restores the originals first, then deck applies again",
            skip = noAddon,
            func = function()
                for _, realm in ipairs(realms) do
                    local values = lib().PerfConVars[realm]
                    ---@type table<string, string>
                    local current = {}
                    for name, value in pairs(values) do current[name] = value end
                    local _, original = fakeConVars(realm, "3")
                    local backup, box = fakeBackup()
                    local left = table.Copy(original) --[[@as table<string, string>]]
                    left.mgbase_not_in_profile = "1"
                    box.data = left
                    local swap = newSwap()
                    expect(helper().RecoverPerf(swap, values, fakeIO(current), backup)).to.equal(table.Count(original))
                    expect(current).to.deepEqual(original)
                    expect(box.data).to.beNil()
                    helper().ApplyPerf(swap, "deck", values, fakeIO(current), backup)
                    expect(box.data).to.deepEqual(original)
                    expect(helper().RecoverPerf(swap, values, fakeIO(current), backup)).to.equal(0)
                end
            end
        },
        {
            name = "Perf: third-person shell cut applies only to weapons not carried by the local player",
            skip = noAddon,
            func = function()
                expect(table.HasValue(lib()._PerfCuts("deck", facts("client", false, false)), "tp_shells")).to.beTrue()
                expect(table.HasValue(lib()._PerfCuts("deck", facts("client", true, false)), "tp_shells")).to.beFalse()
                expect(table.HasValue(lib()._PerfCuts("deck", facts("server", false, false)), "tp_shells")).to.beFalse()
            end
        },
        {
            name = "Perf: bot tracer cut applies only to bot-owned weapons when enabled",
            skip = noAddon,
            cleanup = function()
                -- An error in a cleanup hangs the runner: guard against a missing addon or table.
                local found = rawget(PW, "MwBase") --[[@as PW.MwBaseLib?]]
                local cuts = found ~= nil and found.PerfWeaponCuts or nil
                if cuts ~= nil and cuts.deck ~= nil then cuts.deck.bot_tracers = false end
            end,
            func = function()
                local cuts = lib()._PerfCuts("deck", facts("server", false, true))
                expect(table.HasValue(cuts, "bot_tracers")).to.beFalse()
                lib().PerfWeaponCuts.deck.bot_tracers = true
                expect(table.HasValue(lib()._PerfCuts("deck", facts("server", false, true)), "bot_tracers")).to.beTrue()
                expect(table.HasValue(lib()._PerfCuts("deck", facts("server", false, false)), "bot_tracers"))
                    .to.beFalse()
                cuts = lib()._PerfCuts("deck", facts("client", false, true))
                expect(table.HasValue(cuts, "bot_tracers")).to.beFalse()
                lib().PerfWeaponCuts.deck.bot_tracers = false
            end
        },
        {
            name = "Perf: ApplyCuts sets the instance fields and undoes what the next build would leave behind",
            skip = noAddon,
            func = function()
                local wep = {
                    Bullet = { Penetration = { MaxCount = 3 } },
                    Secondary = { Bullet = {} },
                    GetClass = function() return "mg_no_such_class" end
                } --[[@as table<string, any>]]
                local gun = wep --[[@as PW.MwBaseWeapon]]
                lib().ApplyCuts(gun, { "bot_tracers", "penetration", "reverb", "ricochet", "tp_shells" })
                expect(isfunction(wep.CreateAndResumeReverbJob)).to.beTrue()
                expect(wep.LastReverbState).to.beTrue()
                expect(wep.Bullet.Ricochet).to.beFalse()
                expect(wep.Secondary.Bullet.Ricochet).to.beFalse()
                expect(wep.Bullet.Penetration.MaxCount).to.equal(0)
                expect(isfunction(wep.HandleEjection)).to.beTrue()
                expect(isfunction(wep.FireTracer)).to.beTrue()
                expect(wep.pwMwCuts).to.deepEqual({ bot_tracers = true, penetration = true, reverb = true,
                    ricochet = true, tp_shells = true })
                -- The class defines no Ricochet and no HandleEjection, so MW Base's build would keep ours: undone.
                lib().ApplyCuts(gun, {})
                expect(wep.Bullet.Ricochet).to.beNil()
                expect(wep.Secondary.Bullet.Ricochet).to.beNil()
                expect(wep.HandleEjection).to.beNil()
                expect(wep.pwMwCuts).to.beNil()
            end
        },
        {
            name = "Perf: the live server ConVars follow the profile, the backup file exists while deck is on",
            skip = noMw,
            func = function()
                local control = must(lib().Perf)
                local active = tostring(PW.Setting("mwbase.perf"))
                local server = lib().PerfConVars.server
                local path = lib().PerfBackupPath("server")
                for name in pairs(server) do
                    expect(must(GetConVar(name)):IsFlagSet(FCVAR_REPLICATED)).to.beTrue()
                end
                if active == "deck" then
                    expect(PW._MwBase.perf.on).to.beTrue()
                    expect(file.Exists(path, "DATA")).to.beTrue()
                    for name, value in pairs(server) do expect(GetConVar(name):GetString()).to.equal(value) end
                end
                control.Apply("off")
                expect(PW._MwBase.perf.on).to.beFalse()
                expect(file.Exists(path, "DATA")).to.beFalse()
                ---@type table<string, string>
                local original = {}
                for name in pairs(server) do original[name] = GetConVar(name):GetString() end
                control.Apply("deck")
                expect(file.Exists(path, "DATA")).to.beTrue()
                for name, value in pairs(server) do expect(GetConVar(name):GetString()).to.equal(value) end
                control.Restore()
                expect(file.Exists(path, "DATA")).to.beFalse()
                for name, value in pairs(original) do expect(GetConVar(name):GetString()).to.equal(value) end
                control.Apply(active)
            end
        },
        {
            name = "Perf: per-weapon cuts survive a rebuild and off leaves the class behaviour at the next build",
            skip = noMw,
            cleanup = function(state)
                local saved = state.savedPerf --[[@as string?]]
                if saved ~= nil then PW.Settings.Set("mwbase.perf", saved) end
            end,
            func = function(state)
                state.savedPerf = tostring(PW.Setting("mwbase.perf"))
                expect(PW.Settings.Set("mwbase.perf", "deck")).to.beTrue()
                local ply = bot(state)
                local class = rifle()
                if ply:HasWeapon(class) then ply:StripWeapon(class) end
                local wep = must(PW.WeaponAmmo.Give(ply, class, { magazines = 1 })) --[[@as PW.MwBaseWeapon]]
                local stored = must(weapons.Get(class)) --[[@as table<string, any>]]
                wep:BuildCustomizedGun()
                expect(wep.CreateAndResumeReverbJob).toNot.equal(stored.CreateAndResumeReverbJob)
                expect(wep.LastReverbState).to.beTrue()
                expect(wep.Bullet.Ricochet).to.beFalse()
                expect(wep.Bullet.Penetration == nil or wep.Bullet.Penetration.MaxCount
                    == stored.Bullet.Penetration.MaxCount).to.beTrue()
                expect(wep.FireTracer).to.equal(stored.FireTracer)
                expect(PW.Settings.Set("mwbase.perf", "off")).to.beTrue()
                wep:BuildCustomizedGun()
                expect(wep.CreateAndResumeReverbJob).to.equal(stored.CreateAndResumeReverbJob)
                expect(wep.Bullet.Ricochet).to.equal(stored.Bullet.Ricochet)
                expect(wep.pwMwCuts).to.beNil()
                expect(PW.Settings.Set("mwbase.perf", state.savedPerf)).to.beTrue()
                ply:StripWeapon(class)
            end
        }
    }
}
