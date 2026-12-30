-- A real player bot holds E via the ordinary behaviour -> intent -> StartCommand path. No teleport/damage smoke.
local resources = include("privatewar_fixtures/resource_lifecycle.lua") --[[@as PW.TestFixtureResources]]

---@generic T
---@param value T?
---@return T
local function must(value) assert(value ~= nil, "expected input contract") return value end

---@param bot Player
---@param action string
---@return PW.BotBrainCtx, PW.BotBehavior
local function context(bot, action)
    local pos, id = bot:GetPos(), bot:UserID()
    local objective = { id = "input_site", pos = pos, radius = 64, action = action, weight = 1, want = 1,
        revision = 1, eligible = { [id] = true }, zone = { pos = pos, radius = 64, above = 72, below = 16 } }
    ---@type table<string, any>
    local board = { bot = bot, intent = { buttons = 0 }, order = { id = objective.id, objective = objective,
        type = action, priority = 1, since = 0 } }
    ---@type table<string, any>
    local ctx = { bot = bot, board = board, now = CurTime(), state = {}, order = board.order,
        _api = { facts = function()
            return { pos = bot:GetPos(), team = bot:Team(), objectives = {}, mates = {}, deaths = {},
                candidates = {}, stationary = false, teamwork = 1 }
        end } }
    ctx.Intent = function() return board.intent end
    ctx.ClearGoal = function() board.goal = nil end
    ctx.SetGoal = function(_, point, radius, priority)
        board.goal = { point = point, projected = point, radius = radius, priority = priority,
            status = "moving", since = CurTime() }
        return true, "moving"
    end
    ctx.GoalStatus = function() return board.goal ~= nil and board.goal.status or nil end
    ctx.SetTarget = function(_, target) board.target = target board.intent.target = target end
    return ctx --[[@as PW.BotBrainCtx]], must(PW.BotBehaviors.Get("objective")) --[[@as PW.BotBehavior]]
end

---@param bot Player
local function spawnFixtureBot(bot)
    bot:UnSpectate()
    local rules = must(PW.MatchRules)
    bot:SetTeam(rules.FreeTeam)
    rules.Spawn(bot)
end

---@param state table<string, any>
---@param replace fun(tbl: table, key: string): GLuaTest_Stub
---@param schedule fun(delay: number, callback: fun())
---@return Player
local function spawnInputBot(state, replace, schedule)
    local bot = must(state.bot --[[@as Player?]])
    assert(IsValid(bot), "S&D input smoke needs its fixture bot")
    assert(must(PW.Match).GetPhase() == "LOBBY", "S&D input smoke needs the lobby")
    local unspawn = PW._Jip.unspawn
    -- These two isolated input cases need a body. Lobby PlayerSpawn normally parks it on a later frame.
    replace(PW._Jip, "unspawn").with(function(ply)
        if ply ~= bot then unspawn(ply) end
    end)
    state.parkInputBot = function()
        if IsValid(bot) then unspawn(bot) end
    end
    spawnFixtureBot(bot)
    local tick, deadline = engine.TickCount(), CurTime() + 2
    ---@type Vector?
    local groundedPos
    repeat
        resources.Yield(schedule)
        assert(IsValid(bot) and bot:Alive() and bot:GetObserverMode() == OBS_MODE_NONE,
            "S&D input smoke bot is not playable after spawn")
        local current = engine.TickCount()
        if current > tick then
            -- Spawn can leave the bot falling past the fixture zone's lower bound.
            local pos = bot:GetPos()
            local settled = bot:OnGround() and bot:GetVelocity():LengthSqr() <= 1
            if settled and groundedPos ~= nil and groundedPos:DistToSqr(pos) <= 1 then return bot end
            groundedPos, tick = settled and pos or nil, current
        end
    until CurTime() >= deadline
    error(string.format("S&D input smoke bot did not settle within 2s (ground=%s pos=%s velocity=%s)",
        tostring(bot:OnGround()), tostring(bot:GetPos()), tostring(bot:GetVelocity())))
end

---@param state table<string, any>
---@param bot Player
---@param ctx PW.BotBrainCtx
---@param behavior PW.BotBehavior
local function startInput(state, bot, ctx, behavior)
    state.stopInput = function()
        if not IsValid(bot) then return end
        must(PW.BotInput).SetScripted(bot, nil)
        PW.Call(behavior, "OnEnd", bot, ctx)
    end
    PW.Call(behavior, "OnStart", bot, ctx)
    must(PW.BotInput).SetScripted(bot, ctx:Intent())
end

---@param state table<string, any>
local function cleanupInput(state)
    if state.stopInput ~= nil then state.stopInput() end
    if state.parkInputBot ~= nil then state.parkInputBot() end
end

---Exercise the real objective handler without moving the actor or granting progress.
---@param bot Player
---@param action string
---@param offset Vector
---@param use boolean
---@param check function
local function checkApproach(bot, action, offset, use, check)
    local ctx, behavior = context(bot, action)
    local target = must(ctx.order).objective
    -- Subtract toward zero to keep an exact boundary across float exponent changes at arbitrary spawns.
    local origin = bot:GetPos()
    if origin.x > 0 then offset.x = -offset.x end
    target.pos = origin + offset
    assert(target.pos:DistToSqr(origin) == offset:LengthSqr(), "fixture changed the interaction distance")
    target.radius = action == "plant" and 320 or 72
    target.zone = { pos = target.pos, radius = action == "plant" and 320 or 48, above = 96, below = 16 }
    PW.Call(behavior, "OnStart", bot, ctx)
    PW.Call(behavior, "Update", bot, ctx)
    check(bit.band(ctx:Intent().buttons, IN_USE) ~= 0).to.equal(use)
    if not use then check(must(ctx.board.goal).point).to.equal(target.pos) end
    PW.Call(behavior, "OnEnd", bot, ctx)
end

return {
    groupName = "PW SND ordinary input",
    beforeAll = function(state)
        state.bot = player.CreateNextBot("PW SND input")
    end,
    afterAll = function(state)
        timer.Remove("PW.SNDInputSmoke")
        timer.Remove("PW.SNDModeSmoke")
        timer.Remove("PW.SNDIntroHandoff")
        if PW.ActiveMode ~= nil and PW.ActiveMode.ClassName == "snd" then must(PW.Match).Abort("S&D test cleanup") end
        local bot = state.bot --[[@as Player?]]
        if bot ~= nil and IsValid(bot) then must(PW.BotInput).SetScripted(bot, nil) bot:Kick("SND input finished") end
    end,
    cases = {
        { name = "SND input: plant needs the 3D approach range even inside a wide site", func = function(state)
            local bot = must(state.bot --[[@as Player?]])
            spawnFixtureBot(bot)
            stub(util, "TraceLine").with(function() return { Hit = false, Fraction = 1 } end)
            checkApproach(bot, "plant", Vector(255, 0, 0), true, expect)
            checkApproach(bot, "plant", Vector(256, 0, 0), true, expect)
            checkApproach(bot, "plant", Vector(257, 0, 0), false, expect)
            checkApproach(bot, "plant", Vector(250, 0, -80), false, expect)
        end },
        { name = "SND input: defuse uses the sphere rather than the navigation cylinder", func = function(state)
            local bot = must(state.bot --[[@as Player?]])
            spawnFixtureBot(bot)
            stub(util, "TraceLine").with(function() return { Hit = false, Fraction = 1 } end)
            checkApproach(bot, "defuse", Vector(72, 0, 0), true, expect)
            checkApproach(bot, "defuse", Vector(73, 0, 0), false, expect)
            checkApproach(bot, "defuse", Vector(40, 0, 0), true, expect)
            checkApproach(bot, "defuse", Vector(40, 0, -64), false, expect)
        end },
        { name = "SND input: a blocked ray keeps the carrier moving instead of holding use", func = function(state)
            local bot = must(state.bot --[[@as Player?]])
            spawnFixtureBot(bot)
            stub(util, "TraceLine").with(function() return { Hit = true, Fraction = 0.5 } end)
            checkApproach(bot, "plant", Vector(180, 0, 0), false, expect)
            checkApproach(bot, "defuse", Vector(40, 0, 0), false, expect)
        end },
        { name = "SND input: rejected arrivals try bounded distinct alternatives and release on success",
            func = function(state)
                local bot = must(state.bot --[[@as Player?]])
                spawnFixtureBot(bot)
                local blocked = true
                stub(util, "TraceLine").with(function() return { Hit = blocked, Fraction = blocked and 0.5 or 1 } end)
                local ctx, behavior = context(bot, "plant")
                PW.Call(behavior, "OnStart", bot, ctx)
                local attempts, last = 0, nil
                for _ = 1, 10 do
                    PW.Call(behavior, "Update", bot, ctx)
                    expect(bit.band(ctx:Intent().buttons, IN_USE)).to.equal(0)
                    local goal = ctx.board.goal
                    if goal ~= nil and goal.status == "moving" then
                        if last ~= nil then expect(goal.point:Distance(last) > 8).to.beTrue() end
                        expect(must(PW.BotCommander).ArrivalFits(must(ctx.order).objective, goal.point,
                            goal.radius)).to.beTrue()
                        attempts, last, goal.status = attempts + 1, goal.point, "arrived"
                    end
                    ctx.now = ctx.now + 0.25
                end
                expect(attempts >= 2 and attempts <= 5).to.beTrue()
                blocked = false
                PW.Call(behavior, "Update", bot, ctx)
                expect(bit.band(ctx:Intent().buttons, IN_USE) ~= 0).to.beTrue()
                expect(ctx.board.goal).to.beNil()
                PW.Call(behavior, "OnEnd", bot, ctx)
            end },
        { name = "SND input: plant defuse hold use and suspend end revision range release it", func = function(state)
            local bot = must(state.bot --[[@as Player?]])
            expect(IsValid(bot)).to.beTrue()
            spawnFixtureBot(bot)
            expect(bot:Alive()).to.beTrue()
            for _, action in ipairs({ "plant", "defuse" }) do
                local ctx, behavior = context(bot, action)
                PW.Call(behavior, "OnStart", bot, ctx)
                PW.Call(behavior, "Update", bot, ctx)
                expect(bit.band(ctx:Intent().buttons, IN_USE) ~= 0).to.beTrue()
                PW.Call(behavior, "OnSuspend", bot, ctx)
                expect(bit.band(ctx:Intent().buttons, IN_USE)).to.equal(0)
                PW.Call(behavior, "OnResume", bot, ctx)
                PW.Call(behavior, "Update", bot, ctx)
                expect(bit.band(ctx:Intent().buttons, IN_USE) ~= 0).to.beTrue()
                must(must(ctx.order).objective.zone).pos = bot:GetPos() + Vector(0, 0, 200)
                ctx.now = ctx.now + 1
                PW.Call(behavior, "Update", bot, ctx)
                expect(bit.band(ctx:Intent().buttons, IN_USE)).to.equal(0)
                PW.Call(behavior, "OnEnd", bot, ctx)
                expect(bit.band(ctx:Intent().buttons, IN_USE)).to.equal(0)
            end
        end },
        { name = "SND input: real StartCommand holds E through an ordinary five-second plant", async = true,
            coroutine = true, timeout = 15, cleanup = cleanupInput, func = function(state)
                local bot = spawnInputBot(state, stub, timer.Simple)
                expect(bot:OnGround()).to.beTrue()
                local ctx, behavior = context(bot, "plant")
                local lib = must(PW.SND)
                local pos, now = bot:GetPos(), CurTime()
                local map = { sites = {
                    { id = "A", pos = pos, approach = pos, radius = 160, above = 96, below = 16 },
                    { id = "B", pos = pos + Vector(500, 0, 0), approach = pos + Vector(500, 0, 0),
                        radius = 160, above = 96, below = 16 }
                }, bomb = pos, spawns = { [1] = { { pos = pos, yaw = 0 } }, [2] = { { pos = pos, yaw = 0 } } } }
                local actors = { { id = "bot", userId = bot:UserID(), team = 1, pos = pos, alive = true,
                    use = false, clear = true, generation = 1 },
                { id = "opponent", userId = 999, team = 2, pos = pos + Vector(500, 0, 0), alive = true,
                    use = false, clear = true, generation = 1 } }
                local round = lib.NewRound(map, actors, now, 1, "bot")
                startInput(state, bot, ctx, behavior)
                timer.Create("PW.SNDInputSmoke", 0.1, 80, function()
                    ctx.now = CurTime()
                    PW.Call(behavior, "Update", bot, ctx)
                    actors[1].pos, actors[1].use = bot:GetPos(), bot:KeyDown(IN_USE)
                    lib.Step(round, CurTime(), actors)
                    if round.phase ~= "planted" and CurTime() - now < 7.8 then return end
                    timer.Remove("PW.SNDInputSmoke")
                    expect(round.phase).to.equal("planted")
                    expect(round.fuse >= now + 50).to.beTrue()
                    expect(CurTime() - now >= 5).to.beTrue()
                    done()
                end)
            end },
        { name = "SND input: sole real defender holds E through an ordinary seven-and-half-second defuse",
            async = true, coroutine = true, timeout = 18, cleanup = cleanupInput, func = function(state)
                local bot = spawnInputBot(state, stub, timer.Simple)
                expect(bot:OnGround()).to.beTrue()
                local ctx, behavior = context(bot, "defuse")
                local lib, pos, now = must(PW.SND), bot:GetPos(), CurTime()
                -- A planted-round fixture; only actual bot usercmd input can perform the tested defuse.
                local map = { sites = {
                    { id = "A", pos = pos, approach = pos, radius = 160, above = 96, below = 16 },
                    { id = "B", pos = pos + Vector(500, 0, 0), approach = pos + Vector(500, 0, 0),
                        radius = 160, above = 96, below = 16 }
                }, bomb = pos, spawns = { [1] = { { pos = pos, yaw = 0 } }, [2] = { { pos = pos, yaw = 0 } } } }
                local actors = { { id = "defender", userId = bot:UserID(), team = 2, pos = pos, alive = true,
                    use = false, clear = true, generation = 1 },
                { id = "attacker", userId = 999, team = 1, pos = pos + Vector(500, 0, 0), alive = true,
                    use = false, clear = true, generation = 1 } }
                local round = lib.NewRound(map, actors, now, 1, "attacker")
                round.phase, round.carrier, round.site, round.fuse = "planted", nil, "A", now + 45
                startInput(state, bot, ctx, behavior)
                timer.Create("PW.SNDInputSmoke", 0.1, 110, function()
                    ctx.now = CurTime()
                    PW.Call(behavior, "Update", bot, ctx)
                    actors[1].pos, actors[1].use = bot:GetPos(), bot:KeyDown(IN_USE)
                    lib.Step(round, CurTime(), actors)
                    if round.phase ~= "resolved" and CurTime() - now < 10.8 then return end
                    timer.Remove("PW.SNDInputSmoke")
                    expect(round.phase).to.equal("resolved")
                    expect(round.winner).to.equal(2)
                    expect(CurTime() - now >= 7.5).to.beTrue()
                    done()
                end)
            end },
        { name = "SND bots: sole real attacker travels from authored spawn plants and guards through ordinary inputs",
            async = true, timeout = 70, func = function(state)
                local bot = must(state.bot --[[@as Player?]])
                local host = must(player.GetHumans()[1])
                local match, goals, brain = must(PW.Match), must(PW.BotGoal), must(PW.BotBrain)
                expect(match.GetPhase()).to.equal("LOBBY")
                expect(game.GetMap()).to.equal("gm_construct")
                bot:SetTeam(1)
                host:SetTeam(2)
                local mode = must(PW.Modes.Get("snd"))
                ---@type PW.BotBoard
                local board = { bot = bot, team = 1, intent = { buttons = 0 } }
                stub(goals, "BoardOf").with(function(ply) return ply == bot and board or nil end)
                local objective = must(PW.BotBehaviors.Get("objective")) --[[@as PW.BotBehavior]]
                local idle = must(PW.BotBehaviors.Get("idle")) --[[@as PW.BotBehavior]]
                local brainState = brain.NewState()
                local env = { bot = bot, board = board, behaviors = { objective, idle }, mode = "snd",
                    random = function() return 0.5 end, api = { mode = "snd" } }
                local function cleanup()
                    timer.Remove("PW.SNDModeSmoke")
                    brain.Stop(brainState, env, CurTime(), "S&D smoke complete")
                    must(PW.BotInput).SetScripted(bot, nil)
                    goals._Drop(bot)
                    match.Abort("S&D smoke complete")
                end
                -- Let already-kicked bots from earlier groups leave; do not kick or teleport any other actor.
                timer.Simple(0.5, function()
                    expect(#player.GetBots()).to.equal(1)
                    expect(match.Start(mode)).to.beTrue()
                    expect(match._SetPhase("LIVE")).to.beTrue()
                    must(PW.BotInput).SetScripted(bot, board.intent)
                    local now, plantedAt, traveled = CurTime(), nil, 0
                    local start = bot:GetPos()
                    timer.Create("PW.SNDModeSmoke", 0.1, 620, function()
                        brain.Think(brainState, env, CurTime())
                        local active = mode._SND --[[@as PW.SNDState?]]
                        traveled = math.max(traveled, bot:GetPos():Distance(start))
                        if active ~= nil and active.phase == "planted" and plantedAt == nil then
                            plantedAt = CurTime()
                        end
                        local guarded = plantedAt ~= nil and CurTime() - plantedAt >= 1.5
                        if not guarded and CurTime() - now < 61 then return end
                        local wonPlant = active ~= nil and active.phase == "planted"
                        local objectives = active ~= nil and must(PW.SND).Objectives(active, 1) or {}
                        local frame = brainState.stack[#brainState.stack]
                        local guardAction = frame ~= nil and frame.state.action == "hold"
                        cleanup()
                        expect(wonPlant).to.beTrue()
                        expect(traveled > 1000).to.beTrue()
                        expect(must(objectives[1]).action).to.equal("hold")
                        expect(guarded).to.beTrue()
                        expect(guardAction).to.beTrue()
                        done()
                    end)
                end)
            end },
        { name = "SND round two leaves its own intermission and starts immediately with no shared intro",
            async = true, timeout = 30, func = function(state)
                local bot = must(state.bot --[[@as Player?]])
                local match, intro = must(PW.Match), must(PW.MatchIntro)
                local mode = must(PW.Modes.Get("snd")) --[[@as PW.SNDMode]]
                local setting = PW.Setting
                stub(PW, "Setting").with(function(id)
                    if id == "match.introfreeze" then return 0 end
                    if id == "match.roundfreeze" then return 3 end
                    if id == "snd.roundtime" then return 4 end
                    if id == "snd.intermission" then return 1 end
                    return setting(id)
                end)
                expect(match.GetPhase()).to.equal("LOBBY")
                expect(match.Start(mode)).to.beTrue()
                expect(match._SetPhase("LIVE")).to.beTrue()
                local sawIntermission, began = false, false
                local timeout = CurTime() + 12
                timer.Create("PW.SNDIntroHandoff", 0.05, 0, function()
                    local now = CurTime()
                    assert(now < timeout, "S&D did not release the second round input")
                    local round = must(mode._Rounds)
                    if round.phase == "intermission" and round.round == 1 then
                        expect(bot:IsFrozen()).to.beTrue()
                        sawIntermission = true
                    end
                    if round.phase ~= "round" or round.round ~= 2 then return end
                    if not began then
                        expect(sawIntermission).to.beTrue()
                        expect(bot:Alive() and not bot:IsFrozen()).to.beTrue()
                        expect(bot:GetNW2Bool("pw_snd_alive", false)).to.beTrue()
                        expect(intro.Window()).to.beNil()
                        expect(not intro.Freezes(bot) and round.at <= now).to.beTrue()
                        expect(must(mode._SND).deadline).to.equal(round.at + 4)
                        PW.BotInput.SetScripted(bot, { buttons = IN_USE })
                        began = true
                        return
                    end
                    if not bot:KeyDown(IN_USE) then return end
                    expect(intro.Freezes(bot)).to.beFalse()
                    expect(must(mode._SND).deadline).to.equal(round.at + 4)
                    timer.Remove("PW.SNDIntroHandoff")
                    PW.BotInput.SetScripted(bot, nil)
                    match.Abort("S&D intro handoff complete")
                    done()
                end)
            end }
    }
}
