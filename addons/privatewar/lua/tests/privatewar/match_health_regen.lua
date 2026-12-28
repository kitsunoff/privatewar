---@class PW.RegenTestActor
---@field hp integer
---@field max integer
---@field armor integer
---@field bot boolean
---@field valid boolean
---@field alive boolean
---@field observer integer
---@field team integer
---@field held boolean
---@field SetHealth fun(self: PW.RegenTestActor, value: integer)

---@param bot boolean
---@return PW.RegenTestActor
local function actor(bot)
    local ply = { hp = 100, max = 100, armor = 50, bot = bot, valid = true, alive = true,
        observer = OBS_MODE_NONE, team = 1, held = false }
    ply.IsValid = function() return ply.valid end
    ply.IsPlayer = function() return true end
    ply.Alive = function() return ply.alive end
    ply.IsBot = function() return ply.bot end
    ply.Team = function() return ply.team end
    ply.SetTeam = function(_, team) ply.team = team end
    ply.GetObserverMode = function() return ply.observer end
    ply.GetNW2Bool = function() return ply.held end
    ply.Health = function() return ply.hp end
    ply.GetMaxHealth = function() return ply.max end
    ply.SetHealth = function(_, hp) ply.hp = hp end
    return ply
end

---@return table<string, table<any, function>>
local function subscriptions() return hook.GetTable() --[[@as table<string, table<any, function>>]] end

---@param name string
---@param ... any
---@return any
local function engine(name, ...)
    if name == "EntityTakeDamage" then
        local rules = assert(PW.Modules.Get("match_rules"))
        return assert(assert(rules._EngineHooks)[name])(rules, ...)
    end
    local regen = PW.Modules.Get("health_regen")
    if regen == nil then return end
    local callback = (subscriptions()[name] or {})[regen]
    if callback ~= nil then return callback(regen, ...) end
end

---@param name string
---@param ... any
local function notify(name, ...)
    local callback = assert((subscriptions()[name] or {})["PW.HealthRegen"])
    callback(...)
end

---@param ply PW.RegenTestActor
---@param amount number
---@param hp integer
---@param took? boolean
local function hit(ply, amount, hp, took)
    local damage = { GetAttacker = function() return NULL end, GetDamage = function() return amount end }
    local blocked = engine("EntityTakeDamage", ply, damage) == true
    if not blocked then ply.hp = hp end
    engine("PostEntityTakeDamage", ply, damage, not blocked and took ~= false)
end

---@param state table<string, any>
---@param at number
local function step(state, at)
    state.now = at
    PW._Match.phase = state.phase
    assert(PW.Match)._Tick()
end

---@return table<string, function>, table<string, any>
local function reinclude()
    local previous = rawget(_G, "MODULE")
    local definition = {}
    ---@type table<string, function>
    local saved = {}
    for name, callbacks in pairs(subscriptions()) do saved[name] = callbacks["PW.HealthRegen"] end
    rawset(_G, "MODULE", definition)
    local ok, err = pcall(include, "privatewar/modules/health_regen/init.lua")
    rawset(_G, "MODULE", previous)
    for name, callback in pairs(saved) do hook.Add(name, "PW.HealthRegen", callback) end
    assert(ok, tostring(err))
    return assert(rawget(definition, "_EngineHooks")), definition
end

return {
    groupName = "PW match passive health regeneration",
    beforeEach = function(state)
        state.snapshot = PW._Settings.snapshot
        PW._Settings.snapshot = { ["health_regen.enabled"] = true }
        state.now, state.phase, state.blocked = 10, "LIVE", false
        state.human, state.bot = actor(false), actor(true)
        state.oldMatch, state.oldRules, state.oldMode = PW._Match, PW._MatchRules, PW.ActiveMode
        PW._Match = assert(PW.Match)._NewStore({ clock = function() return state.now end })
        PW._Match.phase, PW._Match.mode = "LIVE", { ClassName = "pwt_health_regen", Teams = 0 }
        PW.ActiveMode = PW._Match.mode
        PW._MatchRules = assert(PW.MatchRules)._NewStore()
        stub(_G, "CurTime").with(function() return state.now end)
        stub(assert(PW.Match), "GetPhase").with(function() return state.phase end)
        local ask, dispatch = PW.Ask, PW.Notify
        stub(PW, "Ask").with(function(name, ...)
            if state.blocked and name == "PW_CanTakeDamage" then return false end
            return ask(name, ...)
        end)
        stub(PW, "Notify").with(function(name, actorArg, ...)
            if name == "PW_PlayerKilled" and not isentity(actorArg) then return end
            dispatch(name, actorArg, ...)
        end)
        notify("PW_MatchEnd")
    end,
    afterEach = function(state)
        PW._Settings.snapshot = state.snapshot
        if state.disabled then PW.Modules._Enable("health_regen") end
        notify("PW_MatchEnd")
        local bot = state.nativeBot --[[@as Player?]]
        if bot ~= nil and IsValid(bot) then bot:Kick("PW passive health test complete") end
        PW._Match, PW._MatchRules, PW.ActiveMode = state.oldMatch, state.oldRules, state.oldMode
    end,
    cases = {
        { name = "Match setting suppresses new and outstanding recovery for both actors", func = function(s)
            hit(s.human, 60, 40)
            PW._Settings.snapshot = { ["health_regen.enabled"] = false }
            hit(s.bot, 80, 20)
            step(s, 20)
            expect({ s.human.hp, s.bot.hp }).to.deepEqual({ 40, 20 })
            notify("PW_MatchEnd")
            PW._Settings.snapshot = { ["health_regen.enabled"] = true }
            step(s, 30)
            expect({ s.human.hp, s.bot.hp }).to.deepEqual({ 40, 20 })
            hit(s.bot, 5, 15)
            step(s, 36)
            expect(s.bot.hp).to.equal(35)
        end },
        { name = "Passive HP: waits five seconds then accrues twenty whole HP per second", func = function(s)
            local ply = s.human --[[@as PW.RegenTestActor]]
            hit(ply, 60, 40)
            step(s, 14.99)
            expect(ply.hp).to.equal(40)
            step(s, 15)
            expect(ply.hp).to.equal(40)
            step(s, 15.04)
            expect(ply.hp).to.equal(40)
            step(s, 15.05)
            expect(ply.hp).to.equal(41)
            step(s, 15.125)
            expect(ply.hp).to.equal(42)
            step(s, 16)
            expect(ply.hp).to.equal(60)
            step(s, 16)
            expect(ply.hp).to.equal(60)
            step(s, 17.5)
            expect(ply.hp).to.equal(90)
        end },
        { name = "Passive HP: zero, armor-only and blocked hits do not restart the clock", func = function(s)
            local ply = s.human --[[@as PW.RegenTestActor]]
            hit(ply, 60, 40)
            step(s, 12)
            hit(ply, 0, 40)
            step(s, 13)
            ply.armor = 35
            hit(ply, 15, 40)
            step(s, 14)
            hit(ply, 25, 40, false)
            s.blocked = true
            hit(ply, 30, 10)
            s.blocked = false
            step(s, 16)
            expect(ply.hp).to.equal(60)
            expect(ply.armor).to.equal(35)
        end },
        { name = "Passive HP: human and bot use independent clocks and an actual hit resets only its victim",
            func = function(s)
                hit(s.human, 60, 40)
                step(s, 11)
                hit(s.bot, 60, 40)
                step(s, 15.125)
                expect(s.human.hp).to.equal(42)
                expect(s.bot.hp).to.equal(40)
                hit(s.human, 2, 40)
                step(s, 17)
                expect(s.human.hp).to.equal(40)
                expect(s.bot.hp).to.equal(60)
                step(s, 20.165)
                expect(s.human.hp).to.equal(40)
                step(s, 20.175)
                expect(s.human.hp).to.equal(41)
            end },
        { name = "Passive HP: applies on top of existing heals, respects live max HP and never strips overheal",
            func = function(s)
                local ply = s.human --[[@as PW.RegenTestActor]]
                ply.hp, ply.max = 400, 400
                hit(ply, 60, 340)
                step(s, 13)
                ply:SetHealth(390) -- Another heal remains immediate, even during the passive delay.
                expect(ply.hp).to.equal(390)
                step(s, 15.25)
                expect(ply.hp).to.equal(395)
                ply.max = 398 -- A mode can change the ceiling mid-life.
                step(s, 16)
                expect(ply.hp).to.equal(398)
                ply:SetHealth(420)
                step(s, 17)
                expect(ply.hp).to.equal(420)
            end },
        { name = "Passive HP: spawn, death and disconnect hooks discard each old life", func = function(s)
            local ply = s.human --[[@as PW.RegenTestActor]]
            for _, boundary in ipairs({ "PlayerSpawn", "DoPlayerDeath", "PlayerSilentDeath", "PlayerDisconnected" }) do
                hit(ply, 10, ply.hp - 10)
                engine(boundary, ply)
                local hp = ply.hp
                step(s, s.now + 6)
                expect(ply.hp).to.equal(hp)
            end
            hit(ply, 10, ply.hp - 10)
            step(s, s.now + 6)
            expect(ply.hp).to.equal(70)
        end },
        { name = "Passive HP: retired actors never heal or recover old progress on reentry", func = function(s)
            ---@type (fun(ply: PW.RegenTestActor, retired: boolean))[]
            local toggles = {
                function(ply, retired) ply.valid = not retired end,
                function(ply, retired) ply.alive = not retired end,
                function(ply, retired) ply.observer = retired and OBS_MODE_ROAMING or OBS_MODE_NONE end,
                function(ply, retired) ply.team = retired and TEAM_SPECTATOR or 1 end,
                function(ply, retired) ply.held = retired end
            }
            for _, toggle in ipairs(toggles) do
                local ply = actor(false)
                hit(ply, 50, 50)
                toggle(ply, true)
                step(s, s.now + 6)
                expect(ply.hp).to.equal(50)
                toggle(ply, false)
                step(s, s.now + 1)
                expect(ply.hp).to.equal(50)
            end
        end },
        { name = "Passive HP: damage and elapsed time outside LIVE cannot carry over", func = function(s)
            local ply = s.human --[[@as PW.RegenTestActor]]
            hit(ply, 30, 70)
            notify("PW_MatchEnd")
            for _, phase in ipairs({ "POSTMATCH", "VOTE", "LOBBY", "PREMATCH" }) do
                s.phase = phase
                hit(ply, 5, ply.hp - 5)
                step(s, s.now + 6)
            end
            expect(ply.hp).to.equal(50)
            s.phase = "LIVE"
            step(s, s.now + 6)
            expect(ply.hp).to.equal(50)
        end },
        { name = "Passive HP: rounds suspend healing until fresh round damage", func = function(s)
            local ply = s.human --[[@as PW.RegenTestActor]]
            notify("PW_RoundPreparing", 1, false)
            hit(ply, 20, 80)
            step(s, 16)
            expect(ply.hp).to.equal(80)
            notify("PW_RoundStart", 1, false)
            hit(ply, 10, 70)
            step(s, 22)
            expect(ply.hp).to.equal(90)
            notify("PW_RoundEnd", 1, 1, { 1, 0 })
            hit(ply, 10, 80)
            step(s, 28)
            expect(ply.hp).to.equal(80)
            notify("PW_RoundPreparing", 2, false)
            notify("PW_RoundStart", 2, false)
            step(s, 34)
            expect(ply.hp).to.equal(80)
        end },
        { name = "Passive HP: terminal mode Think retires healing before the frame grants HP", func = function(s)
            local ply = s.human --[[@as PW.RegenTestActor]]
            hit(ply, 50, 50)
            local mode = assert(PW._Match.mode)
            mode.Think = function() notify("PW_RoundEnd", 1, 1, { 1, 0 }) end
            step(s, 16)
            expect(ply.hp).to.equal(50)
        end },
        { name = "Passive HP: a new phase or mode during Think prevents the old frame from healing", func = function(s)
            local ply = s.human --[[@as PW.RegenTestActor]]
            local mode = assert(PW._Match.mode)
            hit(ply, 50, 50)
            local changePhase = true
            mode.Think = function()
                if changePhase then
                    PW._Match.phase = "POSTMATCH"
                else
                    PW._Match.mode = { ClassName = "pwt_new_mode", Teams = 0 }
                end
            end
            step(s, 16)
            expect(ply.hp).to.equal(50)
            changePhase = false
            step(s, 17)
            expect(ply.hp).to.equal(50)
        end },
        { name = "Passive HP: reinclude keeps timing but discards unfinished hits and old lives", func = function(s)
            local ply = s.human --[[@as PW.RegenTestActor]]
            hit(ply, 60, 40)
            step(s, 15.25)
            expect(ply.hp).to.equal(45)
            local damage = { GetAttacker = function() return NULL end, GetDamage = function() return 5 end }
            engine("EntityTakeDamage", ply, damage)
            local hooks, definition = reinclude()
            ply.hp = 40
            hooks.PostEntityTakeDamage(definition, ply, damage, true)
            s.now = 16
            hooks._PW_AfterModeThink(definition)
            expect(ply.hp).to.equal(55)
            engine("PlayerSpawn", ply)
            s.now = 17
            hooks._PW_AfterModeThink(definition)
            expect(ply.hp).to.equal(55)
            notify("PW_RoundEnd", 1, 1, { 1, 0 })
            local pausedHooks, pausedDefinition = reinclude()
            pausedHooks._PW_PlayerDamageAccepted(pausedDefinition, ply)
            ply.hp = 50
            pausedHooks.PostEntityTakeDamage(pausedDefinition, ply, damage, true)
            s.now = 24
            pausedHooks._PW_AfterModeThink(pausedDefinition)
            expect(ply.hp).to.equal(50)
        end },
        { name = "Passive HP: disable and re-enable in the same life cannot resume an old window", func = function(s)
            local ply = s.human --[[@as PW.RegenTestActor]]
            local mode = PW._Match.mode
            hit(ply, 50, 50)
            step(s, 12)
            s.disabled = true
            PW.Modules._Disable("health_regen", "test disable")
            PW.Modules._Enable("health_regen")
            s.disabled = false
            step(s, 16)
            expect(ply.hp).to.equal(50)
            expect(PW._Match.phase).to.equal("LIVE")
            expect(PW._Match.mode).to.equal(mode)
            hit(ply, 10, 40)
            step(s, 22)
            expect(ply.hp).to.equal(60)
        end },
        { name = "Passive HP: a SetHealth error quarantines the module without breaking the match tick",
            func = function(s)
                local ply = s.human --[[@as PW.RegenTestActor]]
                local writeAttempts, modeTicks = 0, 0
                local mode = assert(PW._Match.mode)
                mode.Think = function() modeTicks = modeTicks + 1 end
                stub(ply, "SetHealth").with(function()
                    writeAttempts = writeAttempts + 1
                    error("test SetHealth failure")
                end)
                stub(PW._Call, "log").with(function() end)
                hit(ply, 50, 50)
                s.disabled = true
                local survived = pcall(step, s, 16)
                expect(survived).to.beTrue()
                expect(writeAttempts).to.equal(1)
                expect(IsValid(PW.Modules.Get("health_regen"))).to.beFalse()
                expect(PW.Modules._DisabledReason("health_regen")).to.exist()
                expect(PW._Match.phase).to.equal("LIVE")
                expect(PW._Match.mode).to.equal(mode)
                step(s, 17)
                expect(writeAttempts).to.equal(1)
                expect(modeTicks).to.equal(2)
            end },
        { name = "Passive HP: disabling clears pending recovery even across module reload", func = function(s)
            local ply = s.human --[[@as PW.RegenTestActor]]
            hit(ply, 50, 50)
            s.disabled = true
            PW.Modules._Disable("health_regen", "test disable")
            step(s, 16)
            expect(ply.hp).to.equal(50)
            notify("PW_RoundEnd", 1, 1, { 1, 0 })
            reinclude()
            PW.Modules._Enable("health_regen")
            s.disabled = false
            hit(ply, 10, 40)
            step(s, 22)
            expect(ply.hp).to.equal(40)
            notify("PW_RoundStart", 2, false)
            hit(ply, 10, 30)
            step(s, 28)
            expect(ply.hp).to.equal(50)
        end },
        { name = "Passive HP: missing module leaves damage and the match tick functional", func = function(s)
            local ply = s.human --[[@as PW.RegenTestActor]]
            local get = PW.Modules.Get
            stub(PW.Modules, "Get").with(function(id)
                if id ~= "health_regen" then return get(id) end
            end)
            expect(subscriptions()._PW_PlayerDamageAccepted).to.exist()
            s.disabled = true
            PW.Modules._Disable("health_regen", "test missing subscription")
            notify("PW_RegistriesLoaded")
            hit(ply, 40, 60)
            step(s, 16)
            expect(ply.hp).to.equal(60)
        end },
        { name = "Passive HP native: TakeDamageInfo drives timed healing and native spawn retires its window",
            func = function(s)
                local bot = player.CreateNextBot("PW passive health test")
                assert(IsValid(bot), "native passive health test needs one player slot")
                s.nativeBot = bot
                stub(assert(PW.Spawns), "_ProtectionTime").with(function() return 0 end)
                local spawn = assert(assert(PW.MatchRules).Spawn)
                spawn(bot)
                bot:GodDisable()
                bot:SetArmor(0)
                local maximum, health = bot:GetMaxHealth(), bot:Health()
                local damage = DamageInfo()
                damage:SetAttacker(game.GetWorld())
                damage:SetInflictor(game.GetWorld())
                damage:SetDamageType(DMG_GENERIC)
                damage:SetDamage(50)
                bot:TakeDamageInfo(damage)
                local damaged = bot:Health()
                expect(health - damaged).to.equal(50)
                expect(bot:Alive()).to.beTrue()
                step(s, 14.99)
                expect(bot:Health()).to.equal(damaged)
                step(s, 16)
                expect(bot:Health()).to.equal(damaged + 20)
                expect(bot:GetMaxHealth()).to.equal(maximum)
                expect(bot:Armor()).to.equal(0)
                spawn(bot)
                bot:SetHealth(damaged)
                step(s, 17)
                expect(bot:Health()).to.equal(damaged)
            end }
    }
}
