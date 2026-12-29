local function lib() return assert(PW.Playlist) end

local requirements = { "health_regen", "hud", "match_rules", "movement", "player_overrides" }
local overrides = {
    ["player_overrides.maxhealth"] = 35, ["player_overrides.speedscale"] = 1,
    ["health_regen.enabled"] = false, ["movement.stamina"] = false,
    ["hud.radar"] = false, ["hud.hitmarker"] = false, ["hud.vitals"] = false,
    ["hud.weapon"] = false, ["hud.equipment"] = false, ["hud.scorepopups"] = false, ["hud.medals"] = false
}

return {
    groupName = "PW Hardcore playlist",
    beforeEach = function(state)
        state.playlist = PW._Playlist
        state.pending, state.snapshot = PW._Settings.pending, PW._Settings.snapshot
        local entry = assert(assert(PW.Playlists).Get("hardcore"))
        local selected = ""
        PW._Playlist = assert(lib()._NewStore)({
            luaEntries = function() return { entry } end,
            pool = function() return { game.GetMap() } end,
            getActive = function() return selected end, setActive = function(id) selected = id end,
            phase = function() return "LOBBY" end, broadcast = function() end,
            weaponScope = function() error("Hardcore must not require a weapon pack") end,
            start = function(mode, map)
                local ok, _, scope, admission = lib()._CheckWeaponStart(mode, map)
                if not ok then return false end
                expect(scope).to.beNil()
                state.values, state.required = lib()._AcceptStart(mode, map, scope, admission)
                return true
            end
        })
    end,
    afterEach = function(state)
        PW._Playlist = state.playlist
        PW._Settings.pending, PW._Settings.snapshot = state.pending, state.snapshot
    end,
    cases = {
        {
            name = "Hardcore accepts ordinary TDM weapons and overrides only this match, not Custom",
            func = function(state)
                local entry = assert(lib().Get("hardcore"))
                expect(entry.Modes).to.deepEqual({ tdm = 1 })
                expect(entry.Weapons).to.beNil()
                expect(entry.Classes).to.beNil()
                expect(entry.Settings).to.deepEqual(overrides)
                local mode = assert(PW.Registries.modes.Get("tdm"))
                PW._Settings.pending = { ["movement.stamina"] = true, ["player_overrides.speedscale"] = 0.75,
                    ["health_regen.enabled"] = true, ["loadout.budget"] = 8 }
                local custom = PW.Settings._ForFile(mode)
                expect(lib().Start("hardcore")).to.beTrue()
                expect(state.required).to.deepEqual(requirements)
                PW.Settings._NewMatch(mode, state.values)
                local snapshot = assert(PW._Settings.snapshot)
                for id, value in pairs(overrides) do expect(snapshot[id]).to.equal(value) end
                expect(snapshot["loadout.budget"]).to.equal(8)
                PW.Settings._EndMatch()
                expect(lib().SetActive("")).to.beTrue()
                PW.Settings._NewMatch(mode)
                expect(PW._Settings.snapshot).to.deepEqual(custom)
            end
        },
        {
            name = "A pending disable of any provider blocks the selected playlist before match admission",
            func = function(state)
                local original, disabled = GetConVar, ""
                stub(_G, "GetConVar").with(function(name)
                    if name ~= disabled then return original(name) end
                    return { GetBool = function() return false end }
                end)
                for _, id in ipairs(requirements) do
                    expect(lib().SetActive("hardcore")).to.beTrue()
                    disabled = "pw_module_" .. id .. "_enabled"
                    lib().RefreshAvailability()
                    expect(lib().GetSelection().canStart).to.beFalse()
                    expect(lib().GetSelection().retained).to.beFalse()
                    expect(lib().Pick("hardcore")).to.beNil()
                    local ok, reason = lib().Start("hardcore")
                    expect(ok).to.beFalse()
                    expect(string.find(assert(reason), id, 1, true) ~= nil).to.beTrue()
                    expect(state.values).to.beNil()
                    disabled = ""
                end
                expect(lib().Start("hardcore")).to.beTrue()
            end
        }
    }
}
