-- Test-first coverage of the real commander -> objective action -> goal boundary.
-- The injected navigation and positions are deterministic; native CUserCmd remains a separate smoke gate.
---@generic T
---@param value T?
---@return T
local function must(value) assert(value ~= nil, "Hardpoint crowding dependency absent") return value end

---@param radius number
---@param revision? integer
---@return PW.BotObjective
local function objective(radius, revision)
    local zone = { pos = Vector(0, 0, 0), radius = radius, above = 100, below = 20 }
    return { id = "hp_crowding_" .. tostring(revision or 1), revision = revision or 1, action = "hold",
        pos = zone.pos, radius = math.min(48, radius / 4), weight = 1, want = 2, urgency = 1,
        eligible = { [1] = true, [2] = true }, zone = zone }
end

---@param id integer
---@param order PW.BotOrder
---@param pos Vector
---@return PW.BotBrainCtx
local function context(id, order, pos)
    local bot = { IsValid = function() return true end, UserID = function() return id end } --[[@as Player]]
    ---@type PW.BotBoard
    local board = { bot = bot, team = 1, intent = { buttons = 0 }, order = order }
    ---@type PW.BotBrainCtx
    return { bot = bot, board = board, now = 100, state = {}, contacts = {}, memory = {}, _api = {}, order = order,
        factsAt = 100, facts = { pos = pos, team = 1, mode = "hardpoint", objectives = { order.objective },
            mates = {}, deaths = {}, candidates = {}, stationary = false, teamwork = 1 },
        Intent = function() return must(board.intent) end,
        SetGoal = function(_, point, radius, priority)
            board.goal = { point = point, projected = point, radius = radius, priority = priority,
                status = "moving", since = 100 }
            return true, "moving"
        end,
        ClearGoal = function() board.goal = nil end,
        GoalStatus = function() return board.goal ~= nil and board.goal.status or nil end,
        SetTarget = function() end, Contact = function() end, SearchPlan = function() end }
end

---@param contexts PW.BotBrainCtx[]
---@param target PW.BotObjective
local function assign(contexts, target)
    ---@type PW.CommanderBot[]
    local bots = {}
    for index, ctx in ipairs(contexts) do bots[index] = { id = index, pos = must(ctx.facts).pos } end
    local orders = must(PW.BotCommander).Assign(bots, { target }, {}, 100)
    for index, ctx in ipairs(contexts) do ctx.order, ctx.board.order = must(orders[index]), must(orders[index]) end
end

---@param ctx PW.BotBrainCtx
local function update(ctx)
    local behavior = must(must(PW.BotBehaviors).Get("objective")) --[[@as PW.BotBehavior]]
    local result = behavior:Update(ctx.bot, ctx)
    assert(result ~= nil and result.kind == "continue", "objective action did not continue")
end

---@param actor Player
---@param order PW.BotOrder
---@param pos Vector
---@return PW.BotBrainCtx
local function realContext(actor, order, pos)
    local ctx = context(actor:UserID(), order, pos)
    order.objective.eligible = { [actor:UserID()] = true }
    local board, api = ctx.board, must(PW.Bot)
    ctx.bot, board.bot = actor, actor
    ctx.SetGoal = function(_, point, radius, priority) return api.SetGoal(actor, point, radius, priority) end
    ctx.ClearGoal = function() api.ClearGoal(actor) end
    return ctx
end

local cleanupIntact = true

---@param test table
---@param makeStub fun(tbl: table, key: string): GLuaTest_Stub
local function setupFixture(test, makeStub)
    local goals, nav, actions = must(PW.BotGoal), must(PW.BotNav), must(PW.ObjectiveActions)
    test.originalTraceHull, test.originalProject, test.originalValid = util.TraceHull, goals.Project, IsValid
    test.originalBoard, test.originalRequest, test.originalCancel = goals.BoardOf, nav.RequestPath, nav.Cancel
    test.originalGet, test.originalMode = actions.Get, PW.ActiveMode
    local ok, err = pcall(function()
        ---@param point Vector
        test.project = function(point) return point end
        ---@param _ table
        test.traceHull = function(_) return { StartSolid = false, AllSolid = false } end
        PW.ActiveMode = must(PW.Modes.Get("hardpoint"))
        local valid = IsValid
        makeStub(_G, "IsValid").with(function(value)
            if istable(value) and isfunction(value.IsValid) then return value:IsValid() end
            return valid(value)
        end)
        makeStub(goals, "Project").with(function(point) return test.project(point) end)
        makeStub(util, "TraceHull").with(function(data) return test.traceHull(data) end)
    end)
    if not ok then
        util.TraceHull, goals.Project, _G.IsValid = test.originalTraceHull, test.originalProject, test.originalValid
        goals.BoardOf, nav.RequestPath, nav.Cancel = test.originalBoard, test.originalRequest, test.originalCancel
        actions.Get, PW.ActiveMode = test.originalGet, test.originalMode
        error(err)
    end
end

---@param failAt integer
---@return fun(tbl: table<any, any>, key: string): GLuaTest_Stub
local function failingStub(failAt)
    local calls = 0
    return function(tbl, key)
        ---@param fn function
        local function with(fn) tbl[key] = fn end
        local replacement = { with = with }
        calls = calls + 1
        tbl[key] = function() end
        if calls == failAt then error("synthetic setup failure") end
        return replacement --[[@as GLuaTest_Stub]]
    end
end

return {
    groupName = "PW Hardpoint objective crowding",
    beforeAll = function() cleanupIntact = true end,
    beforeEach = function(test) setupFixture(test, stub) end,
    afterEach = function(test)
        local goals, nav, actions = must(PW.BotGoal), must(PW.BotNav), must(PW.ObjectiveActions)
        cleanupIntact = cleanupIntact and rawequal(util.TraceHull, test.originalTraceHull)
            and rawequal(goals.Project, test.originalProject) and rawequal(IsValid, test.originalValid)
            and rawequal(goals.BoardOf, test.originalBoard) and rawequal(nav.RequestPath, test.originalRequest)
            and rawequal(nav.Cancel, test.originalCancel) and rawequal(actions.Get, test.originalGet)
        util.TraceHull, goals.Project, _G.IsValid = test.originalTraceHull, test.originalProject, test.originalValid
        goals.BoardOf, nav.RequestPath, nav.Cancel = test.originalBoard, test.originalRequest, test.originalCancel
        actions.Get, PW.ActiveMode = test.originalGet, test.originalMode
    end,
    cases = {
        {
            name = "Hardpoint crowding: failed setup restores globals after every installed stub",
            func = function()
                local goals, nav, actions = must(PW.BotGoal), must(PW.BotNav), must(PW.ObjectiveActions)
                local trace, project, valid, mode = util.TraceHull, goals.Project, IsValid, PW.ActiveMode
                local board, request, cancel, get = goals.BoardOf, nav.RequestPath, nav.Cancel, actions.Get
                for failAt = 1, 3 do
                    local ok = pcall(setupFixture, {}, failingStub(failAt))
                    expect(ok).to.beFalse()
                    expect(rawequal(util.TraceHull, trace)).to.beTrue()
                    expect(rawequal(goals.Project, project)).to.beTrue()
                    expect(rawequal(IsValid, valid)).to.beTrue()
                    expect(rawequal(PW.ActiveMode, mode)).to.beTrue()
                    expect(rawequal(goals.BoardOf, board) and rawequal(nav.RequestPath, request)
                        and rawequal(nav.Cancel, cancel) and rawequal(actions.Get, get)).to.beTrue()
                end
            end
        },
        {
            name = "Hardpoint support: do not restart a distant trip; screen nearby and collapse on loss",
            func = function()
                local target = objective(160)
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(-1500, 0, 0))
                local slot = nil
                stub(must(PW.Hardpoint), "ScreenSlot").with(function() return slot end)
                stub(util, "TraceLine").with(function() return { Hit = false, Fraction = 1 } end)
                update(ctx)
                local trip = must(ctx.board.goal)
                slot = 1
                update(ctx)
                expect(rawequal(ctx.board.goal, trip)).to.beTrue()
                must(ctx.facts).pos = Vector(-300, 0, 0)
                update(ctx)
                local outer = must(ctx.board.goal)
                expect(outer.point:Distance2D(target.pos) > 160).to.beTrue()
                update(ctx)
                expect(rawequal(ctx.board.goal, outer)).to.beTrue()
                slot = nil
                update(ctx)
                local back = must(ctx.board.goal)
                expect(must(PW.BotCommander).ArrivalFits(target, must(back.projected), back.radius)).to.beTrue()
            end
        },
        {
            name = "Hardpoint crowding: assigned bots approach distinct contained arrival discs",
            func = function()
                local target = objective(160)
                local initial = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local contexts = { context(1, initial, Vector(-500, 0, 0)), context(2, initial, Vector(-500, 0, 0)) }
                assign(contexts, target)
                for _, ctx in ipairs(contexts) do
                    update(ctx)
                    local goal = must(ctx.board.goal)
                    expect(goal.priority).to.equal("objective")
                    expect(must(PW.BotCommander).ArrivalFits(target, must(goal.projected), goal.radius)).to.beTrue()
                    expect(must(ctx.order).objective.urgency).to.equal(1)
                end
                local a, b = must(contexts[1].board.goal), must(contexts[2].board.goal)
                expect(must(a.projected):Distance2D(must(b.projected)) > a.radius + b.radius).to.beTrue()
                local hp = must(PW.Hardpoint)
                local source = must(target.zone)
                local zone = { id = "synthetic", pos = source.pos, radius = source.radius,
                    above = source.above, below = source.below }
                local actors = {
                    { team = 1, pos = must(a.projected), alive = true, observer = false, eligible = true },
                    { team = 1, pos = must(b.projected), alive = true, observer = false, eligible = true }
                }
                local presence = hp.Presence(zone, actors)
                expect(presence.control).to.equal(1)
                expect(hp.ScoreDelta(presence, 1)[1]).to.equal(1)
            end
        },
        {
            name = "Hardpoint crowding: occupied teammate slot is avoided without moving a running goal",
            func = function()
                local target = objective(160)
                target.want, target.eligible = 1, { [1] = true }
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(-500, 0, 0))
                local occupied = Vector(100.8, 0, 0)
                must(ctx.facts).mates = { occupied }
                update(ctx)
                local goal = must(ctx.board.goal)
                expect(must(goal.projected):Distance2D(occupied) > 32).to.beTrue()
                must(ctx.facts).mates = { must(goal.projected) }
                ctx.now, ctx.factsAt = 100.1, 100.1
                update(ctx)
                expect(ctx.board.goal).to.equal(goal)
            end
        },
        {
            name = "Hardpoint crowding: fully occupied slots still pursue the scoring zone",
            func = function()
                local target = objective(12)
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(-500, 0, 0))
                must(ctx.facts).mates = { Vector(), Vector(5, 0, 0) }
                for index = 0, 4 do
                    ctx.now, ctx.factsAt = 100 + index / 10, 100 + index / 10
                    update(ctx)
                    if ctx.board.goal ~= nil then break end
                end
                local goal = must(ctx.board.goal)
                expect(must(PW.BotCommander).ArrivalFits(target, must(goal.projected), goal.radius)).to.beTrue()
            end
        },
        {
            name = "Hardpoint crowding: collapsed projections remain contained without claiming separation",
            func = function(test)
                local target = objective(160)
                local initial = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local contexts = { context(1, initial, Vector(-500, 0, 0)), context(2, initial, Vector(-500, 0, 0)) }
                local goals = must(PW.BotGoal)
                test.project = function() return target.pos end
                for _, ctx in ipairs(contexts) do
                    ctx.SetGoal = function(_, point, radius, priority)
                        local projected = goals.Project(point)
                        ctx.board.goal = { point = point, projected = projected, radius = radius, priority = priority,
                            status = "moving", since = 100 }
                        return true, "moving"
                    end
                end
                assign(contexts, target)
                for _, ctx in ipairs(contexts) do
                    update(ctx)
                    local goal = must(ctx.board.goal)
                    expect(must(PW.BotCommander).ArrivalFits(target, must(goal.projected), goal.radius)).to.beTrue()
                end
                expect(must(must(contexts[1].board.goal).projected):Distance2D(
                    must(must(contexts[2].board.goal).projected))).to.equal(0)
            end
        },
        {
            name = "Hardpoint crowding: blocked outer slots and center fall back to the inner cylinder",
            func = function(test)
                local target = objective(160)
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(-500, 0, 0))
                test.traceHull = function(data)
                    local trace = data --[[@as { start: Vector }]]
                    local distance = trace.start:Distance2D(target.pos)
                    return { StartSolid = distance < 5 or distance > 75, AllSolid = false }
                end
                for index = 0, 5 do
                    ctx.now, ctx.factsAt = 100 + index / 10, 100 + index / 10
                    update(ctx)
                    if ctx.board.goal ~= nil then break end
                end
                local goal = must(ctx.board.goal)
                expect(goal.point:Distance2D(target.pos) < 75).to.beTrue()
                expect(goal.point:Distance2D(target.pos) > 5).to.beTrue()
                expect(must(PW.BotCommander).ArrivalFits(target, must(goal.projected), goal.radius)).to.beTrue()
                expect(must(ctx.order).objective.urgency).to.equal(1)
            end
        },
        {
            name = "Hardpoint crowding: tiny and undersized zones retain a contained objective goal",
            func = function()
                for _, radius in ipairs({ 12, 32, 160 }) do
                    local target = objective(radius)
                    target.want = 1
                    local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                    local ctx = context(1, order, Vector(-500, 0, 0))
                    assign({ ctx }, target)
                    update(ctx)
                    local goal = must(ctx.board.goal)
                    expect(goal.priority).to.equal("objective")
                    expect(must(PW.BotCommander).ArrivalFits(target, must(goal.projected), goal.radius)).to.beTrue()
                end
            end
        },
        {
            name = "Hardpoint crowding: unreachable goal retries are bounded",
            func = function()
                local target = objective(160)
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(-500, 0, 0))
                local attempts = 0
                ctx.SetGoal = function(_, point, radius, priority)
                    attempts = attempts + 1
                    ctx.board.goal = { point = point, projected = nil, radius = radius, priority = priority,
                        status = "unreachable", since = 100, reason = "off navmesh" }
                    return true, "unreachable"
                end
                for index = 1, 20 do
                    ctx.now, ctx.factsAt = 100 + index / 10, 100 + index / 10
                    update(ctx)
                end
                expect(attempts <= 6).to.beTrue()
                expect(ctx.board.goal == nil or ctx.board.goal.status ~= "moving").to.beTrue()
            end
        },
        {
            name = "Hardpoint crowding: candidate scan projects each point at most once per attempt",
            func = function(test)
                local target = objective(160)
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(-500, 0, 0))
                local projections, traces = 0, 0
                test.project = function(point)
                    projections = projections + 1
                    return point
                end
                test.traceHull = function()
                    traces = traces + 1
                    return { StartSolid = true, AllSolid = false }
                end
                update(ctx)
                expect(projections <= 4).to.beTrue()
                expect(traces <= 4).to.beTrue()
                expect(ctx.board.goal).to.beNil()
                for index = 1, 4 do
                    ctx.now, ctx.factsAt = 100 + index / 10, 100 + index / 10
                    update(ctx)
                    expect(projections <= 4 * (index + 1)).to.beTrue()
                    expect(traces <= 4 * (index + 1)).to.beTrue()
                end
            end
        },
        {
            name = "Hardpoint crowding: exhausted candidates back off but continue retrying",
            func = function(test)
                local target = objective(160)
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(-500, 0, 0))
                local projections = 0
                test.project = function()
                    projections = projections + 1
                    return nil
                end
                for index = 0, 4 do
                    ctx.now, ctx.factsAt = 100 + index / 10, 100 + index / 10
                    update(ctx)
                end
                local initial = projections
                expect(initial).to.equal(17)
                ctx.now, ctx.factsAt = 101, 101
                update(ctx)
                expect(projections).to.equal(initial)
                ctx.now, ctx.factsAt = 104.5, 104.5
                update(ctx)
                expect(projections > initial).to.beTrue()
                expect(must(ctx.order).objective.urgency).to.equal(1)
            end
        },
        {
            name = "Hardpoint crowding: actual goal API retains a valid moving goal without repeated paths",
            func = function()
                local actor = must(player.GetHumans()[1])
                local api, goals = must(PW.Bot), must(PW.BotGoal)
                local target = objective(160)
                target.pos = actor:GetPos() + Vector(600, 0, 0)
                must(target.zone).pos = target.pos
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = realContext(actor, order, actor:GetPos())
                stub(goals, "BoardOf").with(function(ply) return ply == actor and ctx.board or nil end)
                local requests = 0
                stub(must(PW.BotNav), "RequestPath").with(function()
                    requests = requests + 1
                    return { status = "queued", partial = false, cached = false, iterations = 0,
                        slices = 0, done = false, from = 1, to = 2 }
                end)
                stub(must(PW.BotNav), "Cancel").with(function() end)
                local ok, err = pcall(function()
                    update(ctx)
                    local goal = must(ctx.board.goal)
                    expect(goals.Arrived(actor:GetPos(), must(goal.projected), goal.radius)).to.beFalse()
                    expect(must(PW.BotCommander).ArrivalFits(target, must(goal.projected), goal.radius)).to.beTrue()
                    expect(requests).to.equal(1)
                    for index = 1, 10 do
                        ctx.now, ctx.factsAt = 100 + index / 10, 100 + index / 10
                        update(ctx)
                    end
                    expect(requests).to.equal(1)
                end)
                api.ClearGoal(actor)
                goals._Drop(actor)
                assert(ok, tostring(err))
            end
        },
        {
            name = "Hardpoint crowding: actual unreachable callback blacklists a candidate and selects fallback",
            func = function()
                local actor = must(player.GetHumans()[1])
                local api, goals = must(PW.Bot), must(PW.BotGoal)
                local target = objective(160)
                target.pos = actor:GetPos() + Vector(600, 0, 0)
                must(target.zone).pos = target.pos
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = realContext(actor, order, actor:GetPos())
                stub(goals, "BoardOf").with(function(ply) return ply == actor and ctx.board or nil end)
                local requests = 0
                ---@type fun(handle: PW.NavHandle)?
                local callback
                stub(must(PW.BotNav), "RequestPath").with(function(_, _, onResult)
                    requests = requests + 1
                    callback = onResult
                    return { status = "queued", partial = false, cached = false, iterations = 0,
                        slices = 0, done = false, from = 1, to = 2 }
                end)
                stub(must(PW.BotNav), "Cancel").with(function() end)
                local ok, err = pcall(function()
                    update(ctx)
                    local first = must(ctx.board.goal)
                    local old = must(first.projected)
                    must(callback)({ status = "unreachable", partial = false, cached = false, iterations = 0,
                        slices = 0, done = true, from = 1, to = 2 })
                    expect(must(ctx.board.goal).status).to.equal("unreachable")
                    local accepted, status = api.SetGoal(actor, old, first.radius, "objective")
                    expect(accepted).to.beFalse()
                    expect(status).to.equal("unreachable")
                    ctx.now, ctx.factsAt = 101, 101
                    update(ctx)
                    local nextGoal = must(ctx.board.goal)
                    expect(nextGoal.status).to.equal("moving")
                    expect(goals.PointKey(must(nextGoal.projected)) == goals.PointKey(old)).to.beFalse()
                    local fits = must(PW.BotCommander).ArrivalFits(target, must(nextGoal.projected), nextGoal.radius)
                    expect(fits).to.beTrue()
                    expect(requests).to.equal(2)
                end)
                api.ClearGoal(actor)
                goals._Drop(actor)
                assert(ok, tostring(err))
            end
        },
        {
            name = "Hardpoint crowding: blocked off mesh and wrong floor candidates never start paths",
            func = function(test)
                local actor = must(player.GetHumans()[1])
                local api, goals = must(PW.Bot), must(PW.BotGoal)
                local target = objective(160)
                target.pos = actor:GetPos() + Vector(600, 0, 0)
                must(target.zone).pos = target.pos
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = realContext(actor, order, actor:GetPos())
                stub(goals, "BoardOf").with(function(ply) return ply == actor and ctx.board or nil end)
                local blocked, projections, requests = false, 0, 0
                test.project = function(point)
                    projections = projections + 1
                    if blocked then return nil end
                    if projections == 1 then return point + Vector(0, 0, 500) end
                    if projections == 2 then return point + Vector(1000, 0, 0) end
                    return point
                end
                test.traceHull = function()
                    return { StartSolid = projections == 3, AllSolid = false }
                end
                stub(must(PW.BotNav), "RequestPath").with(function()
                    requests = requests + 1
                    return { status = "queued", partial = false, cached = false, iterations = 0,
                        slices = 0, done = false, from = 1, to = 2 }
                end)
                stub(must(PW.BotNav), "Cancel").with(function() end)
                local ok, err = pcall(function()
                    update(ctx)
                    local goal = must(ctx.board.goal)
                    expect(requests).to.equal(1)
                    expect(projections >= 3).to.beTrue()
                    expect(must(PW.BotCommander).ArrivalFits(target, must(goal.projected), goal.radius)).to.beTrue()
                    api.ClearGoal(actor)
                    ctx.state = {}
                    blocked, requests, projections = true, 0, 0
                    for index = 1, 20 do
                        ctx.now, ctx.factsAt = 200 + index / 10, 200 + index / 10
                        update(ctx)
                    end
                    expect(requests).to.equal(0)
                    expect(projections <= 50).to.beTrue()
                end)
                api.ClearGoal(actor)
                goals._Drop(actor)
                assert(ok, tostring(err))
            end
        },
        {
            name = "Hardpoint crowding: SND site and planted holds retain their existing approach",
            func = function()
                PW.ActiveMode = must(PW.Modes.Get("snd"))
                for _, position in ipairs({ Vector(20, 0, 0), Vector(-20, 0, 0) }) do
                    ---@type PW.BotObjective
                    local target = { id = "snd_site_hold", revision = 1, action = "hold", pos = position,
                        radius = 160, weight = 1, want = 128, eligible = { [1] = true },
                        zone = { pos = Vector(), radius = 160, above = 100, below = 20 } }
                    local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                    local ctx = context(1, order, Vector(-500, 0, 0))
                    must(ctx.facts).mode = "snd"
                    update(ctx)
                    expect(must(ctx.board.goal).point).to.equal(target.pos)
                    expect(must(ctx.board.goal).radius).to.equal(40)
                end
            end
        },
        {
            name = "Hardpoint crowding: inherited SND hold does not depend on capture registry availability",
            func = function()
                PW.ActiveMode = must(PW.Modes.Get("snd"))
                local actions = must(PW.ObjectiveActions)
                local original = actions.Get
                stub(actions, "Get").with(function(id)
                    if id == "capture" then return nil end
                    return original(id)
                end)
                ---@type PW.BotObjective
                local target = { id = "snd_site_hold", revision = 1, action = "hold", pos = Vector(20, 0, 0),
                    radius = 160, weight = 1, want = 128, eligible = { [1] = true },
                    zone = { pos = Vector(), radius = 160, above = 100, below = 20 } }
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(-500, 0, 0))
                must(ctx.facts).mode = "snd"
                update(ctx)
                expect(must(ctx.board.goal).point).to.equal(target.pos)
            end
        },
        {
            name = "SND screen: release the old watch angle when moving, never clear another aim owner",
            func = function()
                PW.ActiveMode = must(PW.Modes.Get("snd"))
                local hold = must(must(PW.ObjectiveActions).Get("hold")) --[[@as PW.ObjectiveAction]]
                local target = objective(160)
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(-40, 0, 0))
                local look = Vector(-600, 0, 64)
                ctx.SetTarget = function(_, point) ctx.board.target = point end
                ctx:SetGoal(Vector(100, 0, 0), 16, "objective")
                must(PW.BotObjectives).LookAt(ctx, look)
                hold:Update(ctx.bot, ctx, target, { goal = ctx.board.goal, watch = look })
                expect(ctx.board.target).to.beNil()
                local replacement = Vector(0, 400, 64)
                must(PW.BotObjectives).LookAt(ctx, replacement)
                hold:Update(ctx.bot, ctx, target, { goal = ctx.board.goal, watch = look })
                expect(ctx.board.target).to.equal(replacement)
            end
        },
        {
            name = "Hardpoint crowding: a derived hold retains its own movement strategy outside Hardpoint",
            func = function()
                PW.ActiveMode = must(PW.Modes.Get("snd"))
                local hold = must(must(PW.ObjectiveActions).Get("hold")) --[[@as PW.ObjectiveAction]]
                local child = { ClassName = "child_hold", BaseClass = hold, Motion = "guard",
                    Update = hold.Update } --[[@as PW.ObjectiveAction]]
                setmetatable(child, { __index = hold })
                local target = objective(160)
                target.eligible = { [1] = true }
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(-500, 0, 0))
                child:Update(ctx.bot, ctx, target, {})
                expect(must(ctx.board.goal).priority).to.equal("guard")
            end
        },
        {
            name = "Hardpoint crowding: arrived hold clears sprint and drifts without per tick replanning",
            func = function()
                local target = objective(160)
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(-500, 0, 0))
                update(ctx)
                local first = must(ctx.board.goal)
                first.status = "arrived"
                must(ctx.facts).pos = must(first.projected)
                must(ctx.board.intent).sprint = true
                ctx.now, ctx.factsAt = 100.1, 100.1
                update(ctx)
                expect(must(ctx.board.intent).sprint == true).to.beFalse()
                expect(ctx.board.goal).to.equal(first)
                ctx.now, ctx.factsAt = 107, 107
                update(ctx)
                local second = must(ctx.board.goal)
                expect(second == first).to.beFalse()
                expect(must(PW.BotCommander).ArrivalFits(target, must(second.projected), second.radius)).to.beTrue()
            end
        },
        {
            name = "Hardpoint crowding: displaced arrival resumes the objective without repeated replanning",
            func = function()
                local target = objective(160)
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(-500, 0, 0))
                update(ctx)
                local old = must(ctx.board.goal)
                old.status = "arrived"
                must(ctx.facts).pos = Vector(400, 0, 0)
                ctx.now, ctx.factsAt = 101, 101
                update(ctx)
                local resumed = must(ctx.board.goal)
                expect(resumed == old).to.beFalse()
                expect(resumed.status).to.equal("moving")
                expect(must(ctx.order).objective.urgency).to.equal(1)
                expect(must(PW.BotCommander).ArrivalFits(target, must(resumed.projected), resumed.radius)).to.beTrue()
                ctx.now, ctx.factsAt = 101.1, 101.1
                update(ctx)
                expect(ctx.board.goal).to.equal(resumed)
            end
        },
        {
            name = "Hardpoint crowding: wrong floor arrival does not churn the goal every brain tick",
            func = function()
                local target = objective(160)
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(0, 0, -50))
                local attempts = 0
                ctx.SetGoal = function(_, point, radius, priority)
                    attempts = attempts + 1
                    ctx.board.goal = { point = point, projected = point, radius = radius, priority = priority,
                        status = "arrived", since = 100 }
                    return true, "arrived"
                end
                for index = 1, 20 do
                    ctx.now, ctx.factsAt = 100 + index / 10, 100 + index / 10
                    update(ctx)
                end
                expect(attempts <= 4).to.beTrue()
            end
        },
        {
            name = "Hardpoint crowding: real goal wrong-floor arrival has bounded retries",
            func = function()
                local actor = must(player.GetHumans()[1])
                local api, goals = must(PW.Bot), must(PW.BotGoal)
                local target = objective(12)
                target.pos = actor:GetPos() + Vector(0, 0, 50)
                must(target.zone).pos = target.pos
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = realContext(actor, order, actor:GetPos())
                stub(goals, "BoardOf").with(function(ply) return ply == actor and ctx.board or nil end)
                local requests = 0
                stub(must(PW.BotNav), "RequestPath").with(function()
                    requests = requests + 1
                    return nil
                end)
                local ok, err = pcall(function()
                    for index = 1, 20 do
                        ctx.now, ctx.factsAt = 100 + index / 10, 100 + index / 10
                        update(ctx)
                    end
                    expect(must(PW.BotCommander).Inside(target, actor:GetPos())).to.beFalse()
                    expect(must(ctx.board.goal).status).to.equal("moving")
                    expect(requests >= 1 and requests <= 2).to.beTrue()
                    expect(goals.Arrived(actor:GetPos(), must(must(ctx.board.goal).projected),
                        must(ctx.board.goal).radius)).to.beFalse()
                end)
                api.ClearGoal(actor)
                goals._Drop(actor)
                assert(ok, tostring(err))
            end
        },
        {
            name = "Hardpoint crowding: wrong-floor first destination covers all slot angles",
            func = function()
                local goals = must(PW.BotGoal)
                local origin = Vector(1200, -1700, 32)
                for slot = 0, 7 do
                    local angle = slot * math.pi * 2 / 8
                    local ring = Vector(math.cos(angle) * 100.8, math.sin(angle) * 100.8, 0)
                    local target = objective(160)
                    target.pos = origin - ring + Vector(0, 0, 50)
                    must(target.zone).pos = target.pos
                    local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                    local ctx = context(slot + 1, order, origin)
                    target.eligible = {}
                    for id = 1, slot + 1 do must(target.eligible)[id] = true end
                    local requests = 0
                    ctx.SetGoal = function(_, point, radius, priority)
                        local status = goals.Arrived(origin, point, radius) and "arrived" or "moving"
                        if status == "moving" then requests = requests + 1 end
                        ctx.board.goal = { point = point, projected = point, radius = radius, priority = priority,
                            status = status, since = 100 }
                        return true, status
                    end
                    update(ctx)
                    local first = must(ctx.board.goal)
                    expect(first.status).to.equal("arrived")
                    expect(goals.Arrived(origin, must(first.projected), first.radius)).to.beTrue()
                    expect(must(PW.BotCommander).Inside(target, origin)).to.beFalse()
                    ctx.now, ctx.factsAt = 104.1, 104.1
                    update(ctx)
                    local nextGoal = must(ctx.board.goal)
                    expect(nextGoal.status).to.equal("moving")
                    expect(requests).to.equal(1)
                    expect(must(PW.BotCommander).ArrivalFits(target, must(nextGoal.projected),
                        nextGoal.radius)).to.beTrue()
                end
            end
        },
        {
            name = "Hardpoint crowding: real goal wrong-floor arrival tries another scoring destination",
            func = function()
                local actor = must(player.GetHumans()[1])
                local api, goals = must(PW.Bot), must(PW.BotGoal)
                local target = objective(160)
                local slot = (actor:UserID() - 1) % 8
                local angle = slot * math.pi * 2 / 8
                local ring = Vector(math.cos(angle) * 100.8, math.sin(angle) * 100.8, 0)
                target.pos = actor:GetPos() - ring + Vector(0, 0, 50)
                must(target.zone).pos = target.pos
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = realContext(actor, order, actor:GetPos())
                local firstId = actor:UserID() - slot
                for id = firstId, actor:UserID() - 1 do must(target.eligible)[id] = true end
                local initial = target.pos + ring
                expect(goals.Arrived(actor:GetPos(), initial, 16)).to.beTrue()
                stub(goals, "BoardOf").with(function(ply) return ply == actor and ctx.board or nil end)
                local requests = 0
                stub(must(PW.BotNav), "RequestPath").with(function()
                    requests = requests + 1
                    return { status = "queued", partial = false, cached = false, iterations = 0,
                        slices = 0, done = false, from = 1, to = 2 }
                end)
                stub(must(PW.BotNav), "Cancel").with(function() end)
                local ok, err = pcall(function()
                    update(ctx)
                    expect(must(ctx.board.goal).status).to.equal("arrived")
                    expect(goals.Arrived(actor:GetPos(), must(must(ctx.board.goal).projected),
                        must(ctx.board.goal).radius)).to.beTrue()
                    expect(must(PW.BotCommander).Inside(target, actor:GetPos())).to.beFalse()
                    ctx.now, ctx.factsAt = 104.1, 104.1
                    update(ctx)
                    expect(must(ctx.board.goal).status).to.equal("moving")
                    expect(requests).to.equal(1)
                    expect(must(PW.BotCommander).ArrivalFits(target, must(must(ctx.board.goal).projected),
                        must(ctx.board.goal).radius)).to.beTrue()
                end)
                api.ClearGoal(actor)
                goals._Drop(actor)
                assert(ok, tostring(err))
            end
        },
        {
            name = "Hardpoint crowding: players do not block static hull checks in a tiny contested zone",
            func = function(test)
                local target = objective(12)
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(-500, 0, 0))
                local blocked = false
                test.traceHull = function(data)
                    local trace = data --[[@as { mask: integer, filter: Player[] }]]
                    expect(trace.mask).to.equal(MASK_PLAYERSOLID)
                    expect(istable(trace.filter)).to.beTrue()
                    return { StartSolid = blocked, AllSolid = false }
                end
                update(ctx)
                expect(ctx.board.goal).to.exist()
                ctx.board.goal, ctx.state, blocked = nil, {}, true
                update(ctx)
                expect(ctx.board.goal).to.beNil()
            end
        },
        {
            name = "Hardpoint crowding: a refused objective cannot erase a higher priority goal",
            func = function()
                local target = objective(160)
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(-500, 0, 0))
                ---@type PW.BotGoal
                local tactical = { point = Vector(1000, 0, 0), projected = Vector(1000, 0, 0), radius = 16,
                    status = "moving", priority = "tactical", since = 99 }
                ctx.board.goal = tactical
                ctx.SetGoal = function() return false, "moving" end
                update(ctx)
                expect(ctx.board.goal).to.equal(tactical)
            end
        },
        {
            name = "Hardpoint crowding: blocked objective does not leave a lower priority leg moving away",
            func = function(test)
                local target = objective(160)
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(-500, 0, 0))
                ctx.board.goal = { point = Vector(-1000, 0, 0), projected = Vector(-1000, 0, 0), radius = 16,
                    priority = "hunt", status = "moving", since = 99 }
                must(ctx.board.intent).sprint = true
                test.project = function() return nil end
                update(ctx)
                expect(ctx.board.goal).to.beNil()
                expect(must(ctx.board.intent).sprint == true).to.beFalse()
                expect(must(ctx.order).objective.urgency).to.equal(1)
            end
        },
        {
            name = "Hardpoint crowding: a preexisting same priority goal is not directly cleared",
            func = function()
                for _, point in ipairs({ Vector(), Vector(1000, 0, 0) }) do
                    local target = objective(160)
                    local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                    local ctx = context(1, order, Vector(-500, 0, 0))
                    local prior = { point = point, projected = point, radius = 16, priority = "objective",
                        status = "moving", since = 99 } --[[@as PW.BotGoal]]
                    ctx.board.goal = prior
                    local cleared = 0
                    ctx.ClearGoal = function() cleared = cleared + 1 ctx.board.goal = nil end
                    update(ctx)
                    expect(cleared).to.equal(0)
                    expect(ctx.board.goal == prior).to.beFalse()
                end
            end
        },
        {
            name = "Hardpoint crowding: actual goal arbitration preserves only active higher priorities",
            func = function()
                local actor = must(player.GetHumans()[1])
                local api, goals = must(PW.Bot), must(PW.BotGoal)
                local target = objective(160)
                target.pos = actor:GetPos() + Vector(600, 0, 0)
                must(target.zone).pos = target.pos
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = realContext(actor, order, actor:GetPos())
                stub(goals, "BoardOf").with(function(ply) return ply == actor and ctx.board or nil end)
                stub(must(PW.BotNav), "RequestPath").with(function()
                    return { status = "queued", partial = false, cached = false, iterations = 0,
                        slices = 0, done = false, from = 1, to = 2 }
                end)
                stub(must(PW.BotNav), "Cancel").with(function() end)
                local ok, err = pcall(function()
                    for _, entry in ipairs({ { "tactical", "moving", true }, { "critical", "moving", true },
                        { "tactical", "arrived", false }, { "critical", "failed", false },
                        { "hunt", "moving", false }, { "guard", "moving", false } }) do
                        api.ClearGoal(actor)
                        ctx.state = {}
                        ---@type PW.BotGoal
                        local old = { point = target.pos + Vector(1000, 0, 0), radius = 16,
                            projected = target.pos + Vector(1000, 0, 0), priority = entry[1], status = entry[2],
                            since = 100 }
                        ctx.board.goal = old
                        update(ctx)
                        expect(ctx.board.goal == old).to.equal(entry[3])
                    end
                end)
                api.ClearGoal(actor)
                goals._Drop(actor)
                assert(ok, tostring(err))
            end
        },
        {
            name = "Hardpoint crowding: blacklisted candidate cannot retain a lower priority moving goal",
            func = function()
                local actor = must(player.GetHumans()[1])
                local api, goals = must(PW.Bot), must(PW.BotGoal)
                local target = objective(160)
                target.pos = actor:GetPos() + Vector(600, 0, 0)
                must(target.zone).pos = target.pos
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = realContext(actor, order, actor:GetPos())
                stub(goals, "BoardOf").with(function(ply) return ply == actor and ctx.board or nil end)
                local requests = 0
                stub(must(PW.BotNav), "RequestPath").with(function(_, _, callback)
                    requests = requests + 1
                    local result = { status = "queued", partial = false, cached = false, iterations = 0,
                        slices = 0, done = false, from = 1, to = 2 }
                    if requests == 1 then
                        result.status, result.done = "unreachable", true
                        if callback ~= nil then callback(result) end
                    end
                    return result
                end)
                stub(must(PW.BotNav), "Cancel").with(function() end)
                local ok, err = pcall(function()
                    update(ctx)
                    expect(must(ctx.board.goal).status).to.equal("moving")
                    local firstRequests = requests
                    api.ClearGoal(actor)
                    api.SetGoal(actor, actor:GetPos() + Vector(-600, 0, 0), 16, "hunt")
                    ctx.state = {}
                    update(ctx)
                    expect(must(ctx.board.goal).priority).to.equal("objective")
                    expect(requests > firstRequests).to.beTrue()
                end)
                api.ClearGoal(actor)
                goals._Drop(actor)
                assert(ok, tostring(err))
            end
        },
        {
            name = "Hardpoint crowding: reprojection rejects blocked actual hull and uses a clear fallback",
            func = function(test)
                local target = objective(160)
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(-500, 0, 0))
                local blocked = Vector(0, 0, 0)
                local attempts, clears = 0, 0
                test.traceHull = function(data)
                    local trace = data --[[@as { start: Vector }]]
                    return { StartSolid = trace.start:Distance2D(blocked) < 1, AllSolid = false }
                end
                ctx.SetGoal = function(_, point, radius, priority)
                    attempts = attempts + 1
                    local projected = attempts == 1 and blocked or point
                    ctx.board.goal = { point = point, projected = projected, radius = radius, priority = priority,
                        status = "moving", since = 100 }
                    return true, "moving"
                end
                ctx.ClearGoal = function() clears = clears + 1 ctx.board.goal = nil end
                update(ctx)
                expect(attempts).to.equal(2)
                expect(clears).to.equal(1)
                expect(must(must(ctx.board.goal).projected):Distance2D(blocked) >= 1).to.beTrue()
                expect(must(PW.BotCommander).ArrivalFits(target, must(must(ctx.board.goal).projected),
                    must(ctx.board.goal).radius)).to.beTrue()
            end
        },
        {
            name = "Hardpoint crowding: reprojection avoids a teammate if an unoccupied alternative exists",
            func = function()
                local target = objective(160)
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(-500, 0, 0))
                local occupied = Vector(0, 0, 0)
                must(ctx.facts).mates = { occupied }
                local attempts = 0
                ctx.SetGoal = function(_, point, radius, priority)
                    attempts = attempts + 1
                    ctx.board.goal = { point = point, projected = attempts == 1 and occupied or point,
                        radius = radius, priority = priority, status = "moving", since = 100 }
                    return true, "moving"
                end
                update(ctx)
                ctx.now, ctx.factsAt = 101.1, 101.1
                update(ctx)
                expect(attempts >= 2).to.beTrue()
                expect(must(must(ctx.board.goal).projected):Distance2D(occupied) >= 32).to.beTrue()
            end
        },
        {
            name = "Hardpoint crowding: occupied reprojection retains candidate offset on the next drift",
            func = function(test)
                local target = objective(160)
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = context(1, order, Vector(-500, 0, 0))
                local occupied = Vector(0, 0, 0)
                must(ctx.facts).mates = { occupied }
                local second = Vector(100.8 / math.sqrt(2), 100.8 / math.sqrt(2), 0)
                local following = Vector(0, 100.8, 0)
                local acceptedFallback, drifting = false, false
                test.traceHull = function(data)
                    local point = (data --[[@as { start: Vector }]]).start
                    local allowed = point:Distance2D(second) < 1 or (drifting and point:Distance2D(following) < 1)
                        or point:Distance2D(occupied) < 1
                    return { StartSolid = not allowed, AllSolid = false }
                end
                ctx.SetGoal = function(_, point, radius, priority)
                    local projected = point:Distance2D(second) < 1 and occupied or point
                    if projected == occupied and acceptedFallback then projected = point end
                    if projected == occupied then acceptedFallback = true end
                    ctx.board.goal = { point = point, projected = projected, radius = radius, priority = priority,
                        status = "moving", since = 100 }
                    return true, "moving"
                end
                for index = 0, 10 do
                    ctx.now, ctx.factsAt = 100 + index / 10, 100 + index / 10
                    update(ctx)
                    if ctx.board.goal ~= nil then break end
                end
                local first = must(ctx.board.goal)
                expect(first.point:Distance2D(second) < 1).to.beTrue()
                expect(must(PW.BotCommander).ArrivalFits(target, must(first.projected), first.radius)).to.beTrue()
                first.status = "arrived"
                must(ctx.facts).pos = must(first.projected)
                ctx.now, ctx.factsAt = 102, 102
                update(ctx)
                ctx.now, ctx.factsAt, drifting = 108.1, 108.1, true
                update(ctx)
                local drift = must(ctx.board.goal)
                expect(drift == first).to.beFalse()
                expect(drift.point:Distance2D(following) < 1).to.beTrue()
                expect(must(PW.BotCommander).ArrivalFits(target, must(drift.projected), drift.radius)).to.beTrue()
            end
        },
        {
            name = "Hardpoint crowding: same cached foreign objective is not adopted or cleared",
            func = function()
                local actor = must(player.GetHumans()[1])
                local api, goals = must(PW.Bot), must(PW.BotGoal)
                local target = objective(12)
                target.pos = actor:GetPos() + Vector(600, 0, 0)
                must(target.zone).pos = target.pos
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = realContext(actor, order, actor:GetPos())
                must(ctx.facts).mates = { target.pos }
                stub(goals, "BoardOf").with(function(ply) return ply == actor and ctx.board or nil end)
                local requests = 0
                stub(must(PW.BotNav), "RequestPath").with(function()
                    requests = requests + 1
                    return { status = "queued", partial = false, cached = false, iterations = 0,
                        slices = 0, done = false, from = 1, to = 2 }
                end)
                stub(must(PW.BotNav), "Cancel").with(function() end)
                local ok, err = pcall(function()
                    local accepted = api.SetGoal(actor, target.pos, 1.5, "objective")
                    expect(accepted).to.beTrue()
                    local foreign = must(ctx.board.goal)
                    expect(foreign.status).to.equal("moving")
                    update(ctx)
                    expect(ctx.board.goal).to.equal(foreign)
                    expect(requests).to.equal(1)
                    must(PW.BotObjectives).EndAction(ctx)
                    expect(ctx.board.goal).to.equal(foreign)
                end)
                api.ClearGoal(actor)
                goals._Drop(actor)
                assert(ok, tostring(err))
            end
        },
        {
            name = "Hardpoint crowding: same-cache foreign goal skips to another contained candidate",
            func = function()
                local actor = must(player.GetHumans()[1])
                local api, goals = must(PW.Bot), must(PW.BotGoal)
                local target = objective(160)
                target.pos = actor:GetPos() + Vector(600, 0, 0)
                must(target.zone).pos = target.pos
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = realContext(actor, order, actor:GetPos())
                stub(goals, "BoardOf").with(function(ply) return ply == actor and ctx.board or nil end)
                local requests, clears = 0, 0
                stub(must(PW.BotNav), "RequestPath").with(function()
                    requests = requests + 1
                    return { status = "queued", partial = false, cached = false, iterations = 0,
                        slices = 0, done = false, from = 1, to = 2 }
                end)
                stub(must(PW.BotNav), "Cancel").with(function() end)
                ctx.ClearGoal = function() clears = clears + 1 api.ClearGoal(actor) end
                local ok, err = pcall(function()
                    local first = target.pos + Vector(100.8, 0, 0)
                    expect(api.SetGoal(actor, first + Vector(28, 0, 0), 16, "objective")).to.beTrue()
                    local foreign = must(ctx.board.goal)
                    expect(goals.Arbitrate(foreign, first, 16, "objective")).to.equal("same")
                    update(ctx)
                    local chosen = must(ctx.board.goal)
                    expect(chosen == foreign).to.beFalse()
                    expect(clears).to.equal(0)
                    expect(requests).to.equal(2)
                    expect(chosen.status).to.equal("moving")
                    expect(must(PW.BotCommander).ArrivalFits(target, must(chosen.projected), chosen.radius)).to.beTrue()
                end)
                api.ClearGoal(actor)
                goals._Drop(actor)
                assert(ok, tostring(err))
            end
        },
        {
            name = "Hardpoint crowding: blacklisted candidate preserves foreign goal and tries another",
            func = function()
                local actor = must(player.GetHumans()[1])
                local api, goals = must(PW.Bot), must(PW.BotGoal)
                local target = objective(160)
                local origin = actor:GetPos()
                target.pos = Vector(math.floor(origin.x / 64) * 64 + 640,
                    math.floor(origin.y / 64) * 64 + 32, origin.z)
                must(target.zone).pos = target.pos
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = realContext(actor, order, actor:GetPos())
                stub(goals, "BoardOf").with(function(ply) return ply == actor and ctx.board or nil end)
                local requests, clears = 0, 0
                ---@type (fun(handle: PW.NavHandle))?
                local callback
                stub(must(PW.BotNav), "RequestPath").with(function(_, _, onResult)
                    requests = requests + 1
                    callback = onResult
                    return { status = "queued", partial = false, cached = false, iterations = 0,
                        slices = 0, done = false, from = 1, to = 2 }
                end)
                stub(must(PW.BotNav), "Cancel").with(function() end)
                ctx.ClearGoal = function() clears = clears + 1 api.ClearGoal(actor) end
                local ok, err = pcall(function()
                    local first = target.pos + Vector(100.8, 0, 0)
                    api.SetGoal(actor, first, 16, "objective")
                    must(callback)({ status = "unreachable", partial = false, cached = false, iterations = 0,
                        slices = 0, done = true, from = 1, to = 2 })
                    api.SetGoal(actor, target.pos + Vector(-300, 0, 0), 16, "objective")
                    local foreign = must(ctx.board.goal)
                    expect(foreign.status).to.equal("moving")
                    local accepted, status = api.SetGoal(actor, first, 16, "objective")
                    expect(accepted).to.beFalse()
                    expect(status).to.equal("unreachable")
                    expect(ctx.board.goal).to.equal(foreign)
                    update(ctx)
                    local chosen = must(ctx.board.goal)
                    expect(chosen == foreign).to.beFalse()
                    expect(clears).to.equal(0)
                    expect(requests).to.equal(3)
                    expect(chosen.status).to.equal("moving")
                    expect(must(PW.BotCommander).ArrivalFits(target, must(chosen.projected), chosen.radius)).to.beTrue()
                end)
                api.ClearGoal(actor)
                goals._Drop(actor)
                assert(ok, tostring(err))
            end
        },
        {
            name = "Hardpoint crowding: stale asynchronous result cannot replace the fallback goal",
            func = function()
                local actor = must(player.GetHumans()[1])
                local api, goals = must(PW.Bot), must(PW.BotGoal)
                local target = objective(160)
                target.pos = actor:GetPos() + Vector(600, 0, 0)
                must(target.zone).pos = target.pos
                local order = { id = target.id, type = "hold", since = 100, priority = 1, objective = target }
                local ctx = realContext(actor, order, actor:GetPos())
                stub(goals, "BoardOf").with(function(ply) return ply == actor and ctx.board or nil end)
                ---@type (fun(handle: PW.NavHandle))[]
                local callbacks = {}
                stub(must(PW.BotNav), "RequestPath").with(function(_, _, callback)
                    callbacks[#callbacks + 1] = must(callback)
                    return { status = "queued", partial = false, cached = false, iterations = 0,
                        slices = 0, done = false, from = 1, to = 2 }
                end)
                stub(must(PW.BotNav), "Cancel").with(function() end)
                local ok, err = pcall(function()
                    update(ctx)
                    local first = must(ctx.board.goal)
                    local result = { status = "unreachable", partial = false, cached = false, iterations = 0,
                        slices = 0, done = true, from = 1, to = 2 } --[[@as PW.NavHandle]]
                    must(callbacks[1])(result)
                    ctx.now, ctx.factsAt = 101, 101
                    update(ctx)
                    local fallback = must(ctx.board.goal)
                    expect(fallback == first).to.beFalse()
                    expect(fallback.status).to.equal("moving")
                    expect(#callbacks).to.equal(2)
                    must(callbacks[1])(result)
                    expect(ctx.board.goal).to.equal(fallback)
                    expect(fallback.status).to.equal("moving")
                end)
                api.ClearGoal(actor)
                goals._Drop(actor)
                assert(ok, tostring(err))
            end
        },
        {
            name = "Hardpoint crowding: rotation releases old goal and assigns a fresh contained goal",
            func = function()
                local first = objective(160)
                local order = { id = first.id, type = "hold", since = 100, priority = 1, objective = first }
                local ctx = context(1, order, Vector(-500, 0, 0))
                update(ctx)
                local old = must(ctx.board.goal)
                local second = objective(160, 2)
                second.pos = Vector(500, 0, 0)
                must(second.zone).pos = second.pos
                must(ctx.facts).objectives = { second }
                assign({ ctx }, second)
                update(ctx)
                expect(ctx.board.goal == old).to.beFalse()
                expect(must(PW.BotCommander).ArrivalFits(second, must(must(ctx.board.goal).projected),
                    must(ctx.board.goal).radius)).to.beTrue()
                expect(must(ctx.state).revision).to.equal(2)
            end
        },
        {
            name = "Hardpoint crowding: synchronous case cleanup restores all stubbed functions",
            func = function() expect(cleanupIntact).to.beTrue() end
        }
    }
}
