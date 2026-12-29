-- Deterministic transit fixture: the same steering rule as the scheduled follower, with a swept
-- lane and a hard 32-unit player separation. Neither actor can pass through the other.
local passage = include("privatewar/modules/bots_goal/sv_yield.lua") --[[@as PW.TransitFollower]]
local forward, origin = Vector(1, 0, 0), Vector()

local function peer(id, goal, pos)
    return { id = id, goal = goal, pos = pos or Vector(-32, 0, 0), dir = forward }
end

local function narrow(dir)
    return dir.x > 0 and 48 or 0
end

local function step(state, t, other, room)
    return passage.Step(state, t, 2, origin, -forward, other, room or narrow)
end

return {
    groupName = "PW bots transit right of way",
    cases = {
        {
            name = "Only distant transit: leave combat, the objective approach and S&D use alone",
            func = function()
                local point = Vector(512, 0, 0)
                local board = { goal = { status = "moving", priority = "objective", point = point, radius = 48 },
                    path = { points = { point }, index = 1 }, intent = { buttons = 0 } }
                expect(assert(passage.Transit(board, origin)).x).to.equal(1)
                expect(passage.Transit(board, Vector(400, 0, 0))).to.beNil()
                board.intent.buttons = IN_USE
                expect(passage.Transit(board, origin)).to.beNil()
                board.intent.buttons = 0
                board.target = {}
                expect(passage.Transit(board, origin)).to.beNil()
            end,
        },
        {
            name = "One lane: the higher id backs to a pocket, lets the other through and resumes its route",
            func = function()
                for _ = 1, 3 do
                    local a, b = Vector(-32, 0, 0), Vector()
                    local first, second, goalA, goalB = {}, {}, {}, {}
                    local function room(dir)
                        if dir.x > 0.9 then return 48 end
                        return b.x >= 72 and 48 or 0
                    end
                    for tick = 1, 32 do
                        local t = tick / 10
                        local other = { id = 2, goal = goalB, pos = b, dir = -forward }
                        expect(passage.Step(first, t, 1, a, forward, other, narrow)).to.beNil()
                        local delta = passage.Step(second, t, 2, b, -forward, peer(1, goalA, a), room)
                        local waypoint = math.abs(b.y) > 0 and Vector(72, 0, 0) or Vector(-256, 0, 0)
                        local move = delta or (waypoint - b)
                        local nextB = b + move:GetNormalized() * math.min(12, move:Length())
                        if math.abs(nextB.y) >= 32 or math.abs(nextB.x - a.x) >= 32 then b = nextB end
                        if math.abs(b.y) >= 32 or math.abs(a.x + 12 - b.x) >= 32 then a = a + forward * 12 end
                        if b.x < 72 then expect(math.abs(b.y) < 16).to.beTrue() end
                    end
                    expect(a.x > 160 and b.x < -32).to.beTrue()
                end
            end,
        },
        {
            name = "Wide lane or same direction: keep the original move",
            func = function()
                local other = peer(1, {})
                expect(step({}, 0, other, function() return 24 end)).to.beNil()
                other.dir = -forward
                expect(step({}, 0, other)).to.beNil()
            end,
        },
        {
            name = "Release on a new blocker, loss of contact or a replaced destination",
            func = function()
                for _, replacement in ipairs({ peer(3, {}), false, peer(1, {}) }) do
                    local state = {}
                    expect(assert(step(state, 0, peer(1, {}))).x > 0).to.beTrue()
                    expect(step(state, 0.1, replacement or nil)).to.beNil()
                end
            end,
        },
        {
            name = "A sealed exit or a stationary blocker cannot renew yielding indefinitely",
            func = function()
                local other, state = peer(1, {}), {}
                expect(step({}, 0, other, function() return 0 end)).to.beNil()
                expect(assert(step(state, 0, other)).x > 0).to.beTrue()
                for tick = 1, 40 do
                    local move = step(state, tick / 10, other)
                    if tick >= 25 then expect(move).to.beNil() end
                end
            end,
        },
        {
            name = "Crowded tick: at most three clearance probes per contender and none without contact",
            func = function()
                local count = 0
                local function probe(dir)
                    count = count + 1
                    return narrow(dir)
                end
                for _ = 1, 24 do step({}, 0, nil, probe) end
                expect(count).to.equal(0)
                for _ = 1, 24 do step({}, 0, peer(1, {}), probe) end
                expect(count > 0 and count <= 72).to.beTrue()
            end,
        },
    },
}
