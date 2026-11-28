-- Route variety (changes/planned/snd-bot-behaviour.md step 3; maintainer decisions 4 and 6, 2026-11-28): the seeded
-- hash, the per-round noise cost layer `round_noise`, portal offsets per bot and the via-point lanes of S&D attackers.
-- Pure cases on synthetic graphs and plain data; one measurement case runs A* on the real navmesh of the test map
-- with and without the noise layer and checks the decision-4 budget (mean iterations +30 % at most, no new partials).

---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.BotNavLib
local function nav() return must(PW.BotNav) end

---@return PW.BotGoalLib
local function goal() return must(PW.BotGoal) end

---@return PW.BotObjectivesLib
local function objectives() return must(PW.BotObjectives) end

---Two equal corridors from S to G: S-L1-L2-G and S-R1-R2-G; every node has span 10.
---@return PW.NavGraph
local function corridors()
    ---@type table<string, Vector>
    local pos = { S = Vector(0, 0, 0), L1 = Vector(10, 10, 0), L2 = Vector(20, 10, 0), G = Vector(30, 0, 0),
        R1 = Vector(10, -10, 0), R2 = Vector(20, -10, 0) }
    ---@type table<string, string[]>
    local adjacent = { S = { "L1", "R1" }, L1 = { "S", "L2" }, L2 = { "L1", "G" }, R1 = { "S", "R2" },
        R2 = { "R1", "G" }, G = { "L2", "R2" } }
    return {
        Neighbours = function(node) return adjacent[node] end,
        Cost = function(a, b) return pos[a]:Distance(pos[b]) end,
        Heuristic = function(a, b) return pos[a]:Distance(pos[b]) end,
        Nodes = function() return { "G", "L1", "L2", "R1", "R2", "S" } end,
        Position = function(node) return pos[node] end,
        Span = function() return 10 end
    }
end

---The graph with the layer added to the step cost (what a baked service searches).
---@param g PW.NavGraph
---@param layer PW.NavCostLayer
---@return PW.NavGraph
local function withLayer(g, layer)
    ---@type table<any, number>
    local baked = {}
    for _, node in ipairs(must(g.Nodes)()) do baked[node] = math.max(layer(node, g), 0) end
    return { Neighbours = g.Neighbours, Heuristic = g.Heuristic, Position = g.Position, Nodes = g.Nodes,
        Cost = function(a, b) return g.Cost(a, b) + (baked[b] or 0) end }
end

---@param g PW.NavGraph
---@param from any
---@param to any
---@param cap? integer
---@return PW.NavSearch
local function search(g, from, to, cap)
    local s = nav().NewSearch(g, from, to, { iterationCap = cap })
    s.Step(100000)
    return s
end

---@param seed integer
---@param amplitude? number
---@return PW.NavCostLayer
local function noise(seed, amplitude)
    return nav().RoundNoiseLayer({ seed = function() return seed end, amplitude = amplitude })
end

---A projection that keeps every point (an open navmesh).
---@param p Vector
---@return Vector?
local function open(p) return p end

return {
    groupName = "PW bots route variety",
    cases = {
        {
            name = "Route: Hash01 is deterministic, in [0, 1), differs across seeds and is roughly uniform",
            func = function()
                local hash = nav().Hash01
                expect(hash(42, 1001)).to.equal(hash(42, 1001))
                expect(hash(42, "area")).to.equal(hash(42, "area"))
                local differ = 0
                ---@type integer[]
                local buckets = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
                for key = 1, 10000 do
                    local v = hash(20261128, key)
                    expect(v >= 0 and v < 1).to.beTrue()
                    buckets[math.floor(v * 10) + 1] = buckets[math.floor(v * 10) + 1] + 1
                    if hash(1, key) ~= hash(2, key) then differ = differ + 1 end
                end
                for _, n in ipairs(buckets) do expect(n > 900 and n < 1100).to.beTrue() end
                expect(differ > 9990).to.beTrue()
                expect(nav().SubSeed(5, 7)).to.equal(nav().SubSeed(5, 7))
                expect(nav().SubSeed(5, 7) ~= nav().SubSeed(5, 8)).to.beTrue()
            end
        },
        {
            name = "Route: round_noise picks the corridor per seed, the same seed the same corridor, never negative",
            func = function()
                ---@type table<string, boolean>
                local seen = {}
                for seed = 1, 40 do
                    local g = withLayer(corridors(), noise(seed))
                    local path = must(search(g, "S", "G").path)
                    seen[path[2]] = true
                    expect(search(withLayer(corridors(), noise(seed)), "S", "G").path).to.deepEqual(path)
                    for _, node in ipairs({ "S", "L1", "L2", "R1", "R2", "G" }) do
                        local extra = noise(seed)(node, corridors())
                        expect(extra >= 0 and extra <= nav().NoiseAmplitude * 10).to.beTrue()
                    end
                end
                expect(seen.L1 == true and seen.R1 == true).to.beTrue()
                expect(nav().NoiseAmplitude).to.equal(0.10)
                expect(noise(3)("L1", { Neighbours = function() return {} end, Cost = function() return 0 end,
                    Heuristic = function() return 0 end })).to.equal(0)
            end
        },
        {
            name = "Route: round_noise is registered on the default service and the seed follows rounds and matches",
            func = function()
                local before = nav().RoundSeed()
                local draws = { 111, 222 }
                local i = 0
                local function draw()
                    i = i + 1
                    return draws[i]
                end
                expect(nav().NewRoundSeed(draw)).to.equal(111)
                expect(nav().RoundSeed()).to.equal(111)
                expect(nav().NewRoundSeed(draw)).to.equal(222)
                nav().SetRoundSeed(before)
                local module = must(PW.Modules.Get("bots_nav")) --[[@as table<string, any>]]
                expect(isfunction(module.PW_RoundPrepared)).to.beTrue()
                expect(isfunction(module.PW_MatchStart)).to.beTrue()
                stub(nav(), "NewRoundSeed").returns(1)
                module:PW_RoundPrepared()
                module:PW_MatchStart()
                expect(nav().RoundSeed()).to.equal(before)
            end
        },
        {
            name = "Route: the A* iteration cap still bounds a search with round_noise",
            func = function()
                ---@type table<string, Vector>
                local pos = {}
                ---@type table<string, string[]>
                local adjacent = {}
                ---@type string[]
                local names = {}
                for x = 1, 30 do
                    for y = 1, 30 do
                        local name = x .. "," .. y
                        pos[name], adjacent[name], names[#names + 1] = Vector(x * 10, y * 10, 0), {}, name
                    end
                end
                for x = 1, 30 do
                    for y = 1, 30 do
                        local name = x .. "," .. y
                        if x < 30 then table.insert(adjacent[name], (x + 1) .. "," .. y) end
                        if x > 1 then table.insert(adjacent[name], (x - 1) .. "," .. y) end
                        if y < 30 then table.insert(adjacent[name], x .. "," .. (y + 1)) end
                        if y > 1 then table.insert(adjacent[name], x .. "," .. (y - 1)) end
                    end
                end
                ---@type PW.NavGraph
                local grid = { Neighbours = function(n) return adjacent[n] end,
                    Cost = function(a, b) return pos[a]:Distance(pos[b]) end,
                    Heuristic = function(a, b) return pos[a]:Distance(pos[b]) end,
                    Nodes = function() return names end, Position = function(n) return pos[n] end,
                    Span = function() return 10 end }
                local capped = search(withLayer(grid, noise(9)), "1,1", "30,30", 50)
                expect(capped.status).to.equal("partial")
                expect(capped.iterations).to.equal(50)
                local full = search(withLayer(grid, noise(9)), "1,1", "30,30")
                expect(full.status).to.equal("found")
                expect(full.iterations <= nav().IterationCap).to.beTrue()
            end
        },
        {
            name = "Route: SharedEdge returns the overlap of touching areas and nil otherwise",
            func = function()
                local a = { lo = Vector(0, 0, 0), hi = Vector(100, 100, 0) }
                local b = { lo = Vector(100, 40, 0), hi = Vector(200, 300, 0) }
                local edge = must(goal().SharedEdge(a, b))
                expect(edge.from).to.equal(Vector(100, 40, 0))
                expect(edge.to).to.equal(Vector(100, 100, 0))
                local below = must(goal().SharedEdge(a, { lo = Vector(20, -50, 0), hi = Vector(60, 0, 0) }))
                expect(below.from).to.equal(Vector(20, 0, 0))
                expect(below.to).to.equal(Vector(60, 0, 0))
                expect(goal().SharedEdge(a, { lo = Vector(150, 0, 0), hi = Vector(250, 100, 0) })).to.beNil()
                expect(goal().SharedEdge(a, { lo = Vector(100, 0, 64), hi = Vector(200, 100, 64) })).to.beNil()
            end
        },
        {
            name = "Route: PortalPoint stays inside the edge minus the margin; two bots get different points",
            func = function()
                local from, to = Vector(0, 0, 0), Vector(0, 200, 0)
                for t = 0, 1, 0.05 do
                    local p = goal().PortalPoint(from, to, t, 16)
                    expect(p.x).to.equal(0)
                    expect(p.y >= 16 - 1e-6 and p.y <= 184 + 1e-6).to.beTrue()
                end
                expect(goal().PortalPoint(from, Vector(0, 20, 0), 0.9, 16).y).to.equal(10)
                local differ = 0
                for area = 1, 50 do
                    local t1, t2 = goal().PortalT(77, 3, area), goal().PortalT(77, 4, area)
                    expect(t1 >= 0.2 and t1 <= 0.8).to.beTrue()
                    expect(goal().PortalT(77, 3, area)).to.equal(t1)
                    if math.abs(t1 - t2) > 1e-6 then differ = differ + 1 end
                end
                expect(differ > 45).to.beTrue()
            end
        },
        {
            name = "Route: Waypoints keeps the final point and the step count with portal entries",
            func = function()
                local final = Vector(500, 0, 0)
                ---@type PW.BotGoalStep[], PW.BotGoalStep[]
                local plain, offset = {}, {}
                for i = 1, 6 do
                    local center = Vector(i * 80, 0, 0)
                    plain[i] = { entry = Vector(i * 80 - 40, 0, 0), center = center }
                    local edge = { from = Vector(i * 80 - 40, -60, 0), to = Vector(i * 80 - 40, 60, 0) }
                    offset[i] = { entry = goal().PortalPoint(edge.from, edge.to, goal().PortalT(5, 9, i)),
                        center = center }
                end
                local a, b = goal().Waypoints(plain, final), goal().Waypoints(offset, final)
                expect(#a).to.equal(#b)
                expect(b[#b]).to.equal(final)
                expect(a[#a]).to.equal(final)
            end
        },
        {
            name = "Route: via lanes are bounded, on the navmesh, deterministic per seed and vary across seeds",
            func = function()
                local start, target = Vector(0, 0, 0), Vector(2000, 0, 0)
                local list = objectives().ViaCandidates(start, target, open)
                expect(#list).to.equal(3)
                for _, p in ipairs(list) do
                    expect(start:Distance2D(p) + p:Distance2D(target) <= 1.6 * 2000).to.beTrue()
                    expect(p.x).to.equal(1000)
                end
                expect(#objectives().ViaCandidates(start, Vector(500, 0, 0), open)).to.equal(0)
                expect(#objectives().ViaCandidates(start, target, function() return nil end)).to.equal(0)
                local far = objectives().ViaCandidates(start, target, function(p) return p + Vector(0, 400, 0) end)
                expect(#far).to.equal(0)
                ---@type table<string, boolean>
                local picks = {}
                for seed = 1, 60 do
                    local via = objectives().PickVia(list, seed, 12)
                    expect(objectives().PickVia(list, seed, 12)).to.equal(via)
                    picks[via ~= nil and tostring(via.y) or "direct"] = true
                end
                expect(table.Count(picks)).to.equal(4)
                expect(objectives().PickVia({}, 1, 1)).to.beNil()
            end
        },
        {
            name = "Route: a via lane walks two legs and joins the final goal; a failed leg falls back to direct",
            func = function()
                local via = Vector(1000, 700, 0)
                ---@type PW.BotLane
                local lane = { via = via, deadline = 40 }
                expect(objectives().LaneStep(lane, Vector(0, 0, 0), "moving", 1)).to.equal(via)
                expect(objectives().LaneStep(lane, Vector(950, 650, 0), "moving", 5)).to.beNil()
                expect(lane.via).to.beNil()
                expect(objectives().LaneStep(lane, Vector(0, 0, 0), nil, 6)).to.beNil()
                ---@type PW.BotLane
                local failed = { via = via, deadline = 40 }
                expect(objectives().LaneStep(failed, Vector(0, 0, 0), "unreachable", 1)).to.beNil()
                ---@type PW.BotLane
                local late = { via = via, deadline = 40 }
                expect(objectives().LaneStep(late, Vector(0, 0, 0), "moving", 41)).to.beNil()
                expect(objectives().LaneStep({ deadline = 40 }, Vector(0, 0, 0), nil, 1)).to.beNil()
            end
        },
        {
            name = "Route measurement: round_noise on the real navmesh keeps A* within +30 % and adds no partials",
            func = function()
                local areas = navmesh.GetAllNavAreas() --[[@as CNavArea[] ]]
                if game.GetMap() == "gm_construct" then expect(#areas > 0).to.beTrue() end
                if #areas < 20 then return end
                local g = must(nav().AreaGraph)(areas)
                ---@type integer[]
                local ids = {}
                for _, area in ipairs(areas) do ids[#ids + 1] = area:GetID() end
                table.sort(ids)
                local pairsCount, stride = 40, math.max(1, math.floor(#ids / 7))
                ---@param graph PW.NavGraph
                ---@return number mean, integer partial, integer found, number ms
                local function run(graph)
                    local total, partial, found, started = 0, 0, 0, SysTime()
                    for i = 1, pairsCount do
                        local from = ids[(i * 13) % #ids + 1]
                        local to = ids[(i * 13 + stride * (i % 5 + 1)) % #ids + 1]
                        local s = search(graph, from, to)
                        if s.status == "found" then total, found = total + s.iterations, found + 1 end
                        if s.status == "partial" then partial = partial + 1 end
                    end
                    return found > 0 and total / found or 0, partial, found, (SysTime() - started) * 1000
                end
                local baseMean, basePartial, baseFound, baseMs = run(g)
                ---@param amplitude number
                ---@return number mean, number worst, integer partial, number ms
                local function measure(amplitude)
                    local sum, worst, worstPartial, noiseMs = 0, 0, 0, 0
                    for seed = 1, 5 do
                        local mean, partial, _, ms = run(withLayer(g, noise(seed * 7919, amplitude)))
                        sum, worst, noiseMs = sum + mean, math.max(worst, mean), noiseMs + ms
                        worstPartial = math.max(worstPartial, partial)
                    end
                    print(string.format("[PW] route noise on %s amplitude %.2f: %d areas, %d pairs (%d found), mean "
                        .. "iterations %.1f -> %.1f (x%.2f, worst seed x%.2f), partial %d -> %d, %.2f -> %.2f ms",
                        game.GetMap(), amplitude, #areas, pairsCount, baseFound, baseMean, sum / 5,
                        sum / 5 / baseMean, worst / baseMean, basePartial, worstPartial, baseMs, noiseMs / 5))
                    return sum / 5, worst, worstPartial, noiseMs / 5
                end
                for _, amplitude in ipairs({ 0.15, 0.25 }) do measure(amplitude) end -- context only, not asserted
                local mean, _, partial = measure(nav().NoiseAmplitude)
                expect(baseFound > 0).to.beTrue()
                expect(mean <= baseMean * 1.3).to.beTrue()
                expect(partial <= basePartial).to.beTrue()
            end
        }
    }
}
