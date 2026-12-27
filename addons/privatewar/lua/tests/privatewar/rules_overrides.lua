-- Shared rules only; playlist composition is tested by the content owners.
local function rules() return assert(PW.RulesOverrides) end

---@param bot boolean
---@return Player, table<string, number>
local function actor(bot)
    local d = { hp = 100, max = 100, walk = 200, run = 400 }
    return {
        IsValid = function() return true end, IsPlayer = function() return true end,
        IsBot = function() return bot end, Alive = function() return true end,
        Team = function() return 1 end, GetObserverMode = function() return OBS_MODE_NONE end,
        GetNW2Bool = function() return false end,
        Health = function() return d.hp end, GetMaxHealth = function() return d.max end,
        SetHealth = function(_, n) d.hp = n end, SetMaxHealth = function(_, n) d.max = n end,
        GetWalkSpeed = function() return d.walk end, GetRunSpeed = function() return d.run end,
        SetWalkSpeed = function(_, n) d.walk = n end, SetRunSpeed = function(_, n) d.run = n end
    } --[[@as Player]], d
end

return {
    groupName = "PW reduced playlist rules",
    beforeEach = function(state)
        state.regen, state.playlists = PW._Match.healthRegen, PW._Playlist
        state.actors = {}
        state.active = PW.RulesOverrides ~= nil and PW.RulesOverrides._Active()
    end,
    afterEach = function(state)
        PW._Match.healthRegen, PW._Playlist = state.regen, state.playlists
        if PW.RulesOverrides ~= nil then PW.RulesOverrides._Set(state.active) end
        for _, ply in ipairs(state.actors --[[@as Player[] ]]) do assert(PW.PlayerOverrides).Release(ply) end
    end,
    cases = {
        {
            name = "Only accepted rule playlists activate, even without bots, and abort clears the latch",
            func = function()
                local playlists = assert(PW.Playlist)
                PW._Playlist = assert(playlists._NewStore)({})
                PW._Playlist.definitions = { fixture = { _ReducedRules = true }, plain = {}, hardcore = {} }
                for _, id in ipairs({ "fixture", "plain", "hardcore" }) do
                    PW._Playlist.pendingAttempt = { id = id, mode = "tdm", map = "gm_construct" }
                    playlists._ApplyMatchDefaults({})
                    expect(rules()._Active()).to.equal(id == "fixture")
                    PW.Call(assert(PW.Modules.Get("rules_overrides")), "PW_PhaseChange", "LOBBY", "PREMATCH")
                    expect(rules()._Active()).to.beFalse()
                end
                PW._Playlist.pendingAttempt = nil
                rules()._Set(true)
                playlists._ApplyMatchDefaults({})
                expect(rules()._Active()).to.beFalse()
            end
        },
        {
            name = "Changelevel and vote reject missing rules instead of falling back to ordinary TDM",
            func = function()
                local playlists = assert(PW.Playlist)
                local active = ""
                ---@type PW.PhaseName
                local phase = "LOBBY"
                local defs = { { ClassName = "fixture", Name = "Fixture", Modes = { tdm = 1 }, _ReducedRules = true } }
                PW._Playlist = assert(playlists._NewStore)({
                    luaEntries = function() return defs end, facts = function() return {} end,
                    phase = function() return phase end, getActive = function() return active end,
                    setActive = function(id) active = id end
                })
                local ready = false
                stub(rules(), "_Ready").with(function() return ready end)
                expect(playlists._RestoreStart("fixture", "tdm", "gm_construct")).to.beTrue()
                expect(PW._Playlist.restoring == true and PW._Playlist.restoreAttempt == nil).to.beTrue()
                local ok, reason = playlists._CheckWeaponStart("tdm", "gm_construct")
                expect(ok).to.beFalse()
                expect(reason).to.equal("Playlist needs enabled reduced rules, player overrides and HUD")
                ready = true
                expect(playlists._CheckWeaponStart("tdm", "gm_construct")).to.beTrue()
                playlists._AcceptStart("tdm", "gm_construct")
                expect(PW._Playlist.restoring == nil).to.beTrue()
                playlists._ApplyMatchDefaults({})
                expect(rules()._Active()).to.beTrue()
                ready = false
                phase = "VOTE"
                local vote, why = playlists._CheckWeaponStart("tdm", "gm_construct")
                expect(vote).to.beFalse()
                expect(why).to.equal(reason)
                phase = "LOBBY"
                expect(playlists._CheckWeaponStart("tdm", "gm_construct")).to.beTrue()
            end
        },
        {
            name = "Both actors spawn at 35, compose movement, never regenerate and release without healing",
            func = function(state)
                local overrides = assert(PW.PlayerOverrides)
                local provider = assert(PW.Modules.Get("player_overrides"))
                local regen = assert(PW.Modules.Get("health_regen"))
                stub(PW, "Stat").with(function() return 1.2 end)
                for _, bot in ipairs({ false, true }) do
                    local ply, d = actor(bot)
                    table.insert(state.actors, ply)
                    rules()._Set(true)
                    PW.Call(provider, "PW_PlayerSpawned", ply)
                    expect({ d.hp, d.max, d.walk, d.run }).to.deepEqual({ 35, 35, 180, 360 })
                    d.hp = 15
                    PW._Match.healthRegen = { roundPaused = false,
                        hurt = { [ply] = { startsAt = CurTime() - 10, granted = 0 } } }
                    PW.Call(regen, "_Tick")
                    expect(d.hp).to.equal(15)
                    rules()._Set(false)
                    expect(overrides.Release(ply)).to.beTrue()
                    expect({ d.hp, d.max, d.walk, d.run }).to.deepEqual({ 15, 100, 200, 400 })
                    expect(PW.Ask("PW_PlayerOverrides", ply) == nil).to.beTrue()
                end
            end
        },
        {
            name = "Sprint exhausts after three seconds, cannot pulse when held and recovers after a pause",
            func = function()
                local step, s = rules()._Step, rules()._Fresh()
                for _ = 1, 30 do expect(step(s, 0.1, true, true, false)).to.beTrue() end
                expect(step(s, 0.1, true, true, false)).to.beFalse()
                for _ = 1, 10 do expect(step(s, 0.1, true, true, false)).to.beFalse() end
                for _ = 1, 50 do step(s, 0.1, false, true, false) end
                expect(step(s, 0.1, true, true, false)).to.beTrue()
                expect(s.energy <= 3 and s.energy > 2.8).to.beTrue()
            end
        },
        {
            name = "Jump blocks sprint through landing plus half a second, not permanently or on held jump",
            func = function()
                local step, s = rules()._Step, rules()._Fresh()
                expect(step(s, 0.1, true, true, true)).to.beFalse()
                for _ = 1, 10 do expect(step(s, 0.1, true, false, true)).to.beFalse() end
                for _ = 1, 5 do expect(step(s, 0.1, true, true, true)).to.beFalse() end
                expect(step(s, 0.1, true, true, true)).to.beTrue()
            end
        },
        {
            name = "Reduced HUD allows only marked elements and hides native fallback even without replacement",
            func = function()
                local hud = assert(PW.HUD)
                local elements = { { ClassName = "equipment" }, { ClassName = "hitmarker" },
                    { ClassName = "vitals" }, { ClassName = "weapon" },
                    { ClassName = "streaks", Reduced = true }, { ClassName = "popups", Reduced = true } }
                    --[[@as PW.HudElement[] ]]
                local out = {}
                expect(hud._Select(elements, "LIVE", { reduced = true }, out)).to.equal(2)
                expect(out[1].ClassName).to.equal("popups")
                expect(out[2].ClassName).to.equal("streaks")
                expect(hud._Select(elements, "LIVE", {}, out)).to.equal(6)
                for _, id in ipairs({ "CHudHealth", "CHudAmmo", "CHudSecondaryAmmo", "CHudBattery" }) do
                    expect(hud._NativeHidden(id, nil, "LIVE", false, true)).to.beTrue()
                    expect(hud._NativeHidden(id, nil, "LIVE", false, false)).to.beFalse()
                end
                expect(hud._NativeHidden("CHudChat", nil, "LIVE", true, true)).to.beFalse()
            end
        }
    }
}
