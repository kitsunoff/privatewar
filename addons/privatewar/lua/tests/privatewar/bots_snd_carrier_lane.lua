-- S&D carrier lane (playtest regression 2026-11-28): the bomb carrier headed to plant, then veered away and wandered.
-- The plant action drew its via-point lane once per objective visit, from the bot's position at that moment, so every
-- interruption (fight, cover, reload, re-rank) sent the carrier toward a new lateral point, also after it had already
-- walked its via leg. The lane is drawn once per bot, round and objective; a new visit reuses it.
-- Pure brain contexts drive the real plant handler; navmesh projection and the round seed are stubbed.

---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.BotObjectivesLib
local function objectives() return must(PW.BotObjectives) end

local botId = 7
local start, site = Vector(0, 0, 0), Vector(4000, 0, 0)

---@return PW.BotObjective
local function plant()
    return { id = "snd_A_plant", action = "plant", revision = 1, pos = site, radius = 160, weight = 1, want = 1,
        eligible = { [botId] = true }, zone = { pos = site, radius = 160, above = 96, below = 16 } }
end

---A round seed whose pick for botId is a lateral via (the first or the last of three candidates).
---@return integer
local function lateralSeed()
    for seed = 1, 1000 do
        local h = PW.BotNav.Hash01(seed, botId)
        if (h >= 0.25 and h < 0.5) or h >= 0.75 then return seed end
    end
    error("no lateral seed")
end

---@return PW.BotBrainCtx
local function context()
    local ctx = must(PW.BotBrain).NewState().ctx
    ctx.bot = { IsValid = function() return true end, Alive = function() return true end,
        UserID = function() return botId end, GetPos = function() return start end } --[[@as Player]]
    ctx.board, ctx.state, ctx.now = { bot = ctx.bot, intent = { buttons = 0 } }, {}, 10
    ctx._api = { random = function() return 0.5 end,
        facts = function() return { pos = start, objectives = {}, mates = {}, deaths = {}, candidates = {},
            stationary = false, teamwork = 1 } end,
        clearGoal = function() ctx.board.goal = nil end,
        setGoal = function(_, point, radius, priority)
            local goal = ctx.board.goal
            if goal ~= nil and goal.point:Distance(point) <= 1 then return true, goal.status end
            ctx.board.goal = { point = point, projected = point, radius = radius, priority = priority,
                status = "moving", since = ctx.now }
            return true, "moving"
        end }
    return ctx
end

---@param ctx PW.BotBrainCtx
---@param pos Vector
local function moveTo(ctx, pos)
    must(objectives().Facts(ctx)).pos = pos
end

---@param ctx PW.BotBrainCtx
---@return Vector
local function goalPoint(ctx)
    return must(ctx.board.goal).point
end

---@param stub any
---@param seed integer
local function stubWorld(stub, seed)
    stub(must(PW.BotGoal), "Project").with(function(p) return Vector(p.x, p.y, p.z) end)
    stub(must(PW.BotNav), "RoundSeed").returns(seed)
end

return {
    groupName = "PW S&D carrier lane",
    beforeEach = function(state)
        state.call = PW._Call
        state.lanes = objectives()._Lanes
        PW._Call = { log = function() end, failed = {}, profile = {} }
        objectives()._Lanes = {}
    end,
    afterEach = function(state)
        PW._Call = state.call
        objectives()._Lanes = state.lanes
    end,
    cases = {
        {
            name = "SND carrier: an interrupted plant visit keeps the via point of the round",
            func = function()
                stubWorld(stub, lateralSeed())
                local ctx, target = context(), plant()
                moveTo(ctx, start)
                expect(objectives().RunAction(ctx, target).kind).to.equal("continue")
                local via = goalPoint(ctx)
                expect(via:Distance(site) > 160).to.beTrue()
                expect(math.abs(via.y) > 100).to.beTrue() -- lateral, not on the direct line
                objectives().EndAction(ctx) -- what OnSuspend does when a fight or cover interrupts the objective
                ctx.now = 14
                moveTo(ctx, start + (via - start) * 0.3)
                expect(objectives().RunAction(ctx, target).kind).to.equal("continue")
                expect(goalPoint(ctx)).to.equal(via)
                objectives().EndAction(ctx)
            end
        },
        {
            name = "SND carrier: after the via leg an interrupted visit goes straight to the site, never sideways",
            func = function()
                stubWorld(stub, lateralSeed())
                local ctx, target = context(), plant()
                moveTo(ctx, start)
                objectives().RunAction(ctx, target)
                local via = goalPoint(ctx)
                ctx.now = 20
                moveTo(ctx, via)
                objectives().RunAction(ctx, target)
                expect(goalPoint(ctx)).to.equal(site)
                for i = 1, 4 do
                    objectives().EndAction(ctx)
                    ctx.now = 20 + i
                    moveTo(ctx, via + (site - via) * (i * 0.1))
                    expect(objectives().RunAction(ctx, target).kind).to.equal("continue")
                    expect(goalPoint(ctx)).to.equal(site)
                end
                objectives().EndAction(ctx)
            end
        },
        {
            name = "SND carrier: a new round or a re-picked site draws a new lane; other bots keep their own",
            func = function()
                local memory = {}
                local made = 0
                local function make()
                    made = made + 1
                    return { via = Vector(made, 0, 0), last = Vector(made, 0, 0), deadline = 40 }
                end
                local lib = objectives()
                local target = plant()
                local first = lib.RememberLane(memory, botId, lib.LaneKey(11, target), make)
                expect(lib.RememberLane(memory, botId, lib.LaneKey(11, target), make)).to.equal(first)
                expect(made).to.equal(1)
                local other = lib.RememberLane(memory, botId + 1, lib.LaneKey(11, target), make)
                expect(other == first).to.beFalse()
                expect(lib.RememberLane(memory, botId, lib.LaneKey(11, target), make)).to.equal(first)
                local nextRound = plant()
                nextRound.revision = 2
                expect(lib.RememberLane(memory, botId, lib.LaneKey(12, nextRound), make) == first).to.beFalse()
                local repicked = plant()
                repicked.id = "snd_B_plant"
                expect(lib.LaneKey(12, repicked) == lib.LaneKey(12, nextRound)).to.beFalse()
                expect(made).to.equal(3)
            end
        },
        {
            name = "SND carrier: the attack site never changes while the same bot carries the bomb",
            func = function()
                local snd = must(PW.SND)
                local map = { sites = {
                    { id = "A", pos = Vector(0, 0, 0), approach = Vector(0, 0, 0), radius = 160, above = 96,
                        below = 16 },
                    { id = "B", pos = Vector(900, 0, 0), approach = Vector(900, 0, 0), radius = 160, above = 96,
                        below = 16 }
                }, bomb = Vector(0, 0, 0), spawns = {} }
                local actors = { { id = "a", userId = 1, team = 1 }, { id = "b", userId = 2, team = 1 } }
                local state = snd.NewRound(map --[[@as PW.SNDMapData]], actors --[[@as PW.SNDActor[] ]], 0, 1, "a",
                    "A")
                local flips = 0
                local function random(n)
                    flips = flips + 1
                    return (flips % n) + 1
                end
                for _ = 1, 50 do
                    expect(snd.RefreshAttackSite(state, random)).to.beFalse()
                    expect(state.attackSite).to.equal("A")
                end
                expect(flips).to.equal(0)
            end
        }
    }
}
