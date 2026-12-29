local function owner() return assert(PW.Modules.Get("player_overrides")) end

---@param bot boolean
---@return Player, table<string, number>
local function actor(bot)
    local d = { hp = 100, max = 100, walk = 200, run = 400 }
    return {
        IsValid = function() return true end, IsPlayer = function() return true end,
        IsBot = function() return bot end, Alive = function() return d.hp > 0 end,
        Health = function() return d.hp end, GetMaxHealth = function() return d.max end,
        SetHealth = function(_, n) d.hp = n end, SetMaxHealth = function(_, n) d.max = n end,
        GetWalkSpeed = function() return d.walk end, GetRunSpeed = function() return d.run end,
        SetWalkSpeed = function(_, n) d.walk = n end, SetRunSpeed = function(_, n) d.run = n end
    } --[[@as Player]], d
end

---@param hp number
---@param speed number
local function settings(hp, speed)
    PW._Settings.snapshot = { ["player_overrides.maxhealth"] = hp, ["player_overrides.speedscale"] = speed }
end

return {
    groupName = "PW match player settings",
    beforeEach = function(s)
        s.snapshot, s.perks, s.mode = PW._Settings.snapshot, PW._Perks, PW.ActiveMode
        PW._Perks = assert(assert(PW.Perks)._NewStore)({ send = function() end })
        PW.ActiveMode = { ClassName = "test_settings", Teams = 2, PW_PlayerOverrides = function() return s.role end }
        s.phase = "LIVE"
        stub(assert(PW.Match), "GetPhase").with(function() return s.phase end)
        settings(35, 0.75)
    end,
    afterEach = function(s)
        PW.Call(owner(), "PW_MatchEnd")
        PW._Settings.snapshot, PW._Perks, PW.ActiveMode = s.snapshot, s.perks, s.mode
    end,
    cases = {
        { name = "Custom match fields opt in individually with neutral defaults", func = function()
            local index = PW.Settings._CurrentIndex()
            for id, default in pairs({ ["player_overrides.maxhealth"] = 0, ["player_overrides.speedscale"] = 1,
                ["health_regen.enabled"] = true, ["movement.stamina"] = false }) do
                local def = assert(index[id], id)
                expect({ def.scope, def.weaponPlaylist, def.default }).to.deepEqual({ "match", true, default })
            end
        end },
        { name = "Post-base spawn composes with perks and stim; respawn replaces the baseline", func = function(s)
            for _, bot in ipairs({ false, true }) do
                local ply, d = actor(bot)
                local spawn = assert(hook.GetTable().PlayerSpawn[owner()])
                local lib = assert(PW.PlayerOverrides)
                s.phase = "PREMATCH"
                spawn(owner(), ply)
                assert(PW._Perks).stats[ply] = { move_speed = 1.2 }
                PW.Call(owner(), "PW_PlayerStatsChanged", ply)
                expect({ d.max, d.walk }).to.deepEqual({ 100, 200 })
                PW.Call(owner(), "PW_PlayerSpawned", ply)
                expect({ d.hp, d.max, d.walk, d.run }).to.deepEqual({ 35, 35, 180, 360 })
                s.phase, d.hp = "LIVE", 15
                lib.MoveSource(ply, "stim", 1.25)
                lib.Refresh(ply)
                expect({ d.hp, d.walk, d.run }).to.deepEqual({ 15, 225, 450 })
                d.hp = 0
                spawn(owner(), ply)
                expect({ d.hp, d.max, d.walk }).to.deepEqual({ 0, 100, 200 })
                d.hp, d.max, d.walk, d.run = 120, 120, 180, 360
                PW.Call(owner(), "PW_PlayerSpawned", ply)
                expect({ d.hp, d.max, d.walk, d.run }).to.deepEqual({ 35, 35, 162, 324 })
                lib.Release(ply)
                expect({ d.hp, d.max, d.walk, d.run }).to.deepEqual({ 35, 120, 180, 360 })
            end
        end },
        { name = "All end orders including OPR release before the LIVE snapshot disappears", func = function()
            local modules = { O = owner(), P = assert(PW.Modules.Get("perks")), R = assert(PW.Modules.Get("movement")) }
            for _, order in ipairs({ "OPR", "ORP", "ROP", "RPO", "POR", "PRO" }) do
                local ply, d = actor(false)
                assert(PW._Perks).players[ply] = { ids = {}, instances = {} }
                PW.Call(owner(), "PW_PlayerSpawned", ply)
                expect({ d.hp, d.max, d.walk, d.run }).to.deepEqual({ 35, 35, 150, 300 })
                d.hp = 9
                for id in string.gmatch(order, ".") do PW.Call(modules[id], "PW_MatchEnd") end
                assert(PW.PlayerOverrides).MoveSource(ply, "stim")
                expect({ d.hp, d.max, d.walk, d.run }).to.deepEqual({ 9, 100, 200, 400 })
                expect(assert(PW.PlayerOverrides).Release(ply)).to.beFalse()
            end
        end },
        { name = "Abort without MatchEnd restores living players and ordinary next spawn", func = function(s)
            local ply, d = actor(true)
            for _, phase in ipairs({ "PREMATCH", "LIVE" }) do
                s.phase = phase
                settings(35, 1)
                PW.Call(owner(), "PW_PlayerSpawned", ply)
                expect({ d.hp, d.max, d.walk }).to.deepEqual({ 35, 35, 200 })
                s.phase, d.hp = "LOBBY", 12
                PW.Call(owner(), "PW_PhaseChange", s.phase, phase)
                expect({ d.hp, d.max, d.walk }).to.deepEqual({ 12, 100, 200 })
                settings(0, 1)
                s.phase, d.hp = "LIVE", 100
                PW.Call(owner(), "PW_PlayerSpawned", ply)
                expect({ d.hp, d.max, d.walk, d.run }).to.deepEqual({ 100, 100, 200, 400 })
            end
        end },
        { name = "Disable observer releases owned values and stim even without module callbacks", func = function()
            local ply, d = actor(false)
            PW.Call(owner(), "PW_PlayerSpawned", ply)
            local lib = assert(PW.PlayerOverrides)
            lib.MoveSource(ply, "stim", 1.2)
            d.hp = 13
            local disable = assert(hook.GetTable().PW_EntityDisabled["PW.PlayerOverrides"])
            disable("modules", "movement")
            expect(d.max == 35 and math.abs(d.walk - 180) < 1e-6).to.beTrue()
            disable("modules", "player_overrides")
            expect({ d.hp, d.max, d.walk, d.run }).to.deepEqual({ 13, 100, 200, 400 })
            expect(lib.Refresh(ply)).to.beFalse()
        end },
        { name = "Late stim cleanup ignores a valid handle without player methods", func = function()
            local handle = { IsValid = function() return true end } --[[@as Player]]
            local lib = assert(PW.PlayerOverrides)
            lib.MoveSource(handle, "stim")
            local ok, reason = lib.Refresh(handle)
            expect(ok).to.beFalse()
            expect(reason).to.equal("invalid player")
        end },
        { name = "Neutral health leaves mode HP intact; speed independently multiplies role", func = function(s)
            local ply, d = actor(false)
            s.role = { maxHealth = 400, spawnHealth = 400, walkSpeedMult = 1.15, runSpeedMult = 1.15 }
            settings(0, 0.75)
            PW.Call(owner(), "PW_PlayerSpawned", ply)
            expect({ d.hp, d.max }).to.deepEqual({ 400, 400 })
            expect(math.abs(d.walk - 172.5) < 1e-6 and math.abs(d.run - 345) < 1e-6).to.beTrue()
        end }
    }
}
