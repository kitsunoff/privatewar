-- Corner checks and walking near sites (changes/planned/snd-bot-behaviour.md step 4; maintainer decisions 7 and 8,
-- 2026-11-28; 07-bots.md d.6, d.15; docs/api/bots-blackboard.md `corner_check`; TASKS.md T-5.12). Pure cases over
-- plain data: the difficulty field, watch points, corner pre-aim, glances, the walking view order, and the S&D walk
-- rule of PW.BotTactics.Travel. One cost case times the per-tick view choice on the server.

---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.BotGoalLib
local function goal() return must(PW.BotGoal) end

---@return PW.BotTacticsLib
local function tactics() return must(PW.BotTactics) end

local tierIds = { "recruit", "regular", "hardened", "veteran" }

---@param point PW.BotWatchPoint?
---@return Vector
local function posOf(point)
    return must(point).pos
end

---An L-shaped corridor of areas 1-2-3 (east) then 4-5 (north) with one side doorway area 9 off area 2.
---@return PW.BotWatchInput
local function corridor()
    ---@type table<integer, integer[]>
    local adjacent = { [1] = { 2 }, [2] = { 1, 3, 9 }, [3] = { 2, 4 }, [4] = { 3, 5 }, [5] = { 4 }, [9] = { 2 } }
    ---@type PW.BotAreaPoints
    local centres = { [1] = Vector(0, 0, 0), [2] = Vector(200, 0, 0), [3] = Vector(400, 0, 0),
        [4] = Vector(400, 200, 0), [5] = Vector(400, 400, 0), [9] = Vector(200, -300, 0) }
    return { path = { 1, 2, 3, 4, 5 }, neighbours = function(id) return adjacent[id] or {} end, centres = centres,
        spots = { [3] = { Vector(450, -40, 0), Vector(470, -120, 0) }, [4] = { Vector(350, 260, 0) } } }
end

---@param over table<string, any>?
---@return PW.BotWalkViewInput
local function viewInput(over)
    ---@type table<string, any>
    local v = { points = { Vector(400, 0, 0), Vector(800, 0, 0), Vector(1200, 0, 0) }, index = 1,
        pos = Vector(0, 0, 0), look = Vector(160, 0, 0), facing = Vector(1, 0, 0),
        watch = { { pos = Vector(300, 400, 0), index = 1, key = "side" } }, state = goal().NewWatchState(),
        now = 10, cornerCheck = 1, sprint = false, hasTarget = false, random = function() return 0 end }
    for k, value in pairs(over or {}) do v[k] = value end
    return v --[[@as PW.BotWalkViewInput]]
end

---A fake brain ctx for Travel: tactics facts, objective facts with the given mode and zones, a recorded intent.
---@param pos Vector
---@param mode string
---@return PW.BotBrainCtx
local function travelCtx(pos, mode)
    local f = { at = 0, pos = pos, health = 100, maxHealth = 100, clip = 30, capacity = 30, reserve = 90,
        reloading = false, lethal = 0, tactical = 0, profile = tactics().ProfileFor(nil, nil, "regular") }
    f.profile.mobility = 1
    ---@type PW.BotObjective[]
    local objs = { { id = "snd_A_hold", pos = Vector(0, 0, 0), radius = 160, action = "hold", weight = 1, want = 1,
        zone = { pos = Vector(0, 0, 0), radius = 160, above = 96, below = 16 } } }
    local board = { tactics = f, intent = { buttons = 0 } }
    ---@type table<string, any>
    local ctx = { board = board, now = 1, _api = {
        facts = function() return { pos = pos, mode = mode, objectives = objs, mates = {}, deaths = {},
            candidates = {}, stationary = false, teamwork = 1 } end } }
    function ctx:Intent() return self.board.intent end
    function ctx:SetTarget(t) self.target = t end
    return ctx --[[@as PW.BotBrainCtx]]
end

return {
    groupName = "PW bots corner checks",
    cases = {
        {
            name = "Mandatory (T-5.12): corner_check is in every tier, 0..1, read by goal, 0.1/0.4/0.7/0.9",
            func = function()
                local profiles = must(PW.BotProfiles)
                ---@type number[]
                local values = {}
                for i, id in ipairs(tierIds) do
                    local data = must(PW.BotDifficulties).Get(id) --[[@as table<string, any>]]
                    local value = tonumber(data.corner_check)
                    expect(value ~= nil and value >= 0 and value <= 1).to.beTrue()
                    values[i] = value or -1
                end
                expect(values).to.deepEqual({ 0.1, 0.4, 0.7, 0.9 })
                for i = 2, #values do expect(values[i] >= values[i - 1]).to.beTrue() end
                local readers = must(profiles.Readers("difficulty").corner_check)
                expect(table.HasValue(readers, "goal")).to.beTrue()
                local lacking = profiles.Snapshot(must(PW.BotDifficulties).Get("regular") --[[@as PW.Entity]])
                lacking.corner_check = nil
                local problems = profiles.Audit("difficulty", { lacking })
                expect(#problems).to.equal(1)
                expect(string.find(problems[1], "lacks corner_check", 1, true) ~= nil).to.beTrue()
            end
        },
        {
            name = "Corner check: glance interval is 8 - 6 x corner_check; 0 never glances or pre-aims",
            func = function()
                expect(goal().GlanceEvery(0)).to.beNil()
                expect(goal().GlanceEvery(0.25)).to.equal(6.5)
                expect(goal().GlanceEvery(1)).to.equal(2)
                local point, kind = goal().WalkView(viewInput({ cornerCheck = 0,
                    points = { Vector(100, 0, 0), Vector(100, 300, 0) } }))
                expect(kind).to.equal("ahead")
                expect(point).to.equal(Vector(160, 0, 0))
            end
        },
        {
            name = "Watch points: an L corridor yields the doorway and no path area; cap, spots and indices hold",
            func = function()
                local watch = goal().WatchPoints(corridor())
                ---@type table<string, integer>
                local byPos = {}
                for _, w in ipairs(watch) do byPos[tostring(w.pos)] = w.index end
                expect(byPos[tostring(Vector(200, -300, 0))]).to.equal(2)
                for _, onPath in ipairs({ Vector(0, 0, 0), Vector(200, 0, 0), Vector(400, 0, 0),
                    Vector(400, 200, 0), Vector(400, 400, 0) }) do
                    expect(byPos[tostring(onPath)]).to.beNil()
                end
                expect(byPos[tostring(Vector(450, -40, 0))]).to.equal(3)
                expect(byPos[tostring(Vector(470, -120, 0))]).to.beNil()
                expect(byPos[tostring(Vector(350, 260, 0))]).to.equal(4)
                expect(#watch).to.equal(3)
                expect(#goal().WatchPoints(corridor(), { max = 2 })).to.equal(2)
                expect(#goal().WatchPoints(corridor(), { spotsPerArea = 2 })).to.equal(4)
            end
        },
        {
            name = "Corner pre-aim: straight path nil; 90 degree turn 150 ahead beyond it; a far turn nil",
            func = function()
                local straight = { Vector(150, 0, 0), Vector(400, 0, 0), Vector(800, 0, 0) }
                expect(goal().CornerPreaim(straight, 1, Vector(0, 0, 0))).to.beNil()
                local turn = { Vector(150, 0, 0), Vector(150, 600, 0) }
                local point, at = goal().CornerPreaim(turn, 1, Vector(0, 0, 0))
                expect(point).to.equal(Vector(150, 200, 0))
                expect(at).to.equal(1)
                local far = { Vector(400, 0, 0), Vector(400, 600, 0) }
                expect(goal().CornerPreaim(far, 1, Vector(0, 0, 0))).to.beNil()
            end
        },
        {
            name = "Glances: behind, too close or recently checked points are rejected; the best side wins",
            func = function()
                ---@type PW.BotWatchPoint[]
                local watch = {
                    { pos = Vector(-400, 50, 0), index = 1, key = "behind" },
                    { pos = Vector(50, 50, 0), index = 1, key = "close" },
                    { pos = Vector(0, 500, 0), index = 1, key = "checked" },
                    { pos = Vector(100, 600, 0), index = 1, key = "side" },
                    { pos = Vector(900, 100, 0), index = 1, key = "ahead" }
                }
                ---@type PW.BotGlanceInput
                local g = { watch = watch, pos = Vector(0, 0, 0), heading = Vector(1, 0, 0), index = 1,
                    checked = { checked = 5 }, now = 10, random = function() return 0 end }
                expect(must(goal().PickGlance(g)).key).to.equal("side")
                g.checked = { checked = 5, side = 9 }
                expect(goal().PickGlance(g)).to.beNil()
                g.checked = { checked = -1, side = 9 }
                expect(must(goal().PickGlance(g)).key).to.equal("checked")
                ---@type PW.BotWatchPoint[]
                local twins = { { pos = Vector(0, 500, 0), index = 1, key = "left" },
                    { pos = Vector(0, -500, 0), index = 1, key = "right" } }
                local function pick(roll)
                    return must(goal().PickGlance({ watch = twins, pos = Vector(0, 0, 0), heading = Vector(1, 0, 0),
                        index = 1, checked = {}, now = 0, random = function() return roll end })).key
                end
                expect(pick(0.1)).to.equal(pick(0.1))
                expect(pick(0.1) ~= pick(0.9)).to.beTrue()
            end
        },
        {
            name = "Follower view: sprinting keeps the look-ahead; a target suppresses glances",
            func = function()
                local point, kind = goal().WalkView(viewInput({ sprint = true }))
                expect(kind).to.equal("ahead")
                expect(point).to.equal(Vector(160, 0, 0))
                local turning = { Vector(150, 0, 0), Vector(150, 600, 0) }
                point, kind = goal().WalkView(viewInput({ sprint = true, points = turning }))
                expect(kind).to.equal("ahead")
                local v = viewInput({ hasTarget = true })
                point, kind = goal().WalkView(v)
                expect(kind).to.equal("ahead")
                expect(v.state.glance).to.beNil()
                expect(next(v.state.checked)).to.beNil()
            end
        },
        {
            name = "Follower view: turns toward a watch point for a glance and returns to the path afterwards",
            func = function()
                local v = viewInput()
                local point, kind = goal().WalkView(v)
                expect(kind).to.equal("glance")
                expect(point).to.equal(Vector(300, 400, 0))
                local untilTime = must(v.state.glance).untilTime
                expect(untilTime >= 10.4 and untilTime <= 10.8).to.beTrue()
                v.now = 10.2
                point, kind = goal().WalkView(v)
                expect(kind).to.equal("glance")
                v.now = 11
                point, kind = goal().WalkView(v)
                expect(kind).to.equal("ahead")
                expect(point).to.equal(Vector(160, 0, 0))
                expect(v.state.nextGlance).to.equal(12)
                v.now = 15
                point, kind = goal().WalkView(v)
                expect(kind).to.equal("ahead") -- a glance is due again, but the point was checked at 10 (10 s memory)
                v.now = 30
                expect(select(2, goal().WalkView(v))).to.equal("glance")
            end
        },
        {
            name = "Follower view: a corner is pre-aimed with probability corner_check, rolled once per corner",
            func = function()
                local turn = { Vector(150, 0, 0), Vector(150, 600, 0) }
                local yes = viewInput({ points = turn, cornerCheck = 0.4, random = function() return 0.3 end,
                    watch = {} })
                local point, kind = goal().WalkView(yes)
                expect(kind).to.equal("corner")
                expect(point).to.equal(Vector(150, 200, 0))
                yes.random = function() return 0.99 end
                expect(select(2, goal().WalkView(yes))).to.equal("corner")
                local no = viewInput({ points = turn, cornerCheck = 0.4, random = function() return 0.5 end,
                    watch = {} })
                expect(select(2, goal().WalkView(no))).to.equal("ahead")
                expect(no.state.corners[1]).to.equal(false)
            end
        },
        {
            name = "Follower view: a watch point inside the central view cone counts as checked",
            func = function()
                ---@type PW.BotWatchPoint[]
                local watch = { { pos = Vector(500, 100, 0), index = 1, key = "front" },
                    { pos = Vector(0, 500, 0), index = 1, key = "side" } }
                ---@type PW.BotChecked
                local checked = {}
                goal().MarkSeen(watch, Vector(0, 0, 0), Vector(1, 0, 0), checked, 3)
                expect(checked.front).to.equal(3)
                expect(checked.side).to.beNil()
                expect(posOf(watch[1])).to.equal(Vector(500, 100, 0))
            end
        },
        {
            name = "Walk rule: Travel does not sprint near an S&D site; sprints as before elsewhere and in other modes",
            func = function()
                stub(tactics(), "Random").returns(0)
                local near = travelCtx(Vector(900, 0, 0), "snd")
                expect(tactics().Travel(near, Vector(0, 0, 0))).to.beFalse()
                expect(near:Intent().sprint).to.beNil()
                local far = travelCtx(Vector(3000, 0, 0), "snd")
                expect(tactics().Travel(far, Vector(0, 0, 0))).to.beTrue()
                expect(far:Intent().sprint).to.beTrue()
                local tdm = travelCtx(Vector(900, 0, 0), "tdm")
                expect(tactics().Travel(tdm, Vector(0, 0, 0))).to.beTrue()
                local f = must(far.board.tactics)
                f.pos = Vector(1000, 0, 0)
                expect(tactics().WalkGuard(far:Intent(), f)).to.beTrue()
                expect(far:Intent().sprint).to.beNil()
                local other = must(tdm.board.tactics)
                expect(tactics().WalkGuard(tdm:Intent(), other)).to.beFalse()
                expect(tdm:Intent().sprint).to.beTrue()
                expect(tactics().WalkZones(false, { { id = "x", pos = Vector(0, 0, 0), radius = 1, action = "hold",
                    weight = 1, want = 1, zone = { pos = Vector(0, 0, 0), radius = 1, above = 1, below = 1 } } }))
                    .to.beNil()
                expect(tactics().IsSnd("snd")).to.beTrue()
                expect(tactics().IsSnd("tdm")).to.beFalse()
            end
        },
        {
            name = "Corner check cost: one walking-view choice over 24 watch points stays cheap on the server",
            func = function()
                ---@type PW.BotWatchPoint[]
                local watch = {}
                for i = 1, 24 do
                    watch[i] = { pos = Vector(i * 60, (i % 2 == 0 and 1 or -1) * 300, 0), index = 1 + i % 5,
                        key = "w" .. i }
                end
                ---@type Vector[]
                local points = {}
                for i = 1, 40 do points[i] = Vector(i * 100, (i % 3) * 40, 0) end
                local v = viewInput({ watch = watch, points = points, cornerCheck = 0.7,
                    random = function() return 0.5 end })
                local runs = 2000
                local started = SysTime()
                for i = 1, runs do
                    v.now = i * 0.1
                    goal().WalkView(v)
                end
                local us = (SysTime() - started) / runs * 1e6
                print(string.format("[PW] corner check cost: %.2f us per follower tick (24 watch points)", us))
                expect(us < 200).to.beTrue()
            end
        }
    }
}
