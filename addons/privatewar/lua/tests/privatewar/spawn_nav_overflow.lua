-- Capacity in a synthetic 5/6 layout; native map capacity is verified separately.

---@generic T
---@param value T?
---@return T
local function must(value)
    return assert(value)
end

---@param side integer
---@return Player
local function actor(side)
    return { IsValid = function() return true end, Team = function() return side end } --[[@as Player]]
end

---@param n integer
---@param x number
---@return PW.MapSpawn[]
local function bank(n, x)
    ---@type PW.MapSpawn[]
    local points = {}
    for i = 1, n do points[i] = { pos = Vector(x, (i - 1) * 64, 1), yaw = 0 } end
    return points
end

return {
    groupName = "PW spawn nav overflow",
    beforeEach = function(state)
        state.rules, state.spawns, state.mode = PW._MatchRules, PW._Spawns, PW.ActiveMode
        PW._MatchRules, PW._Spawns = must(PW.MatchRules)._NewStore(), must(PW.Spawns)._NewStore()
        PW.ActiveMode = { ClassName = "test_nav_overflow", Teams = 2 } --[[@as PW.Entity]]
    end,
    afterEach = function(state)
        PW._MatchRules, PW._Spawns, PW.ActiveMode = state.rules, state.spawns, state.mode
    end,
    cases = {
        {
            name = "Five reserved West slots: sixth takes own reciprocal nav; seventh fails closed without rebuilding",
            func = function()
                local spawns, map = must(PW.Spawns), must(PW.Map)
                local west, east = bank(5, 0), bank(6, 160)
                local enemy, tie = Vector(128, 0, 1), Vector(80, 0, 1)
                local oneWay, safe = Vector(32, 0, 1), Vector(64, 0, 1)
                local at = function(_, pos) return pos end
                local area = { IsValid = function() return true end, GetClosestPointOnArea = at,
                    IsConnected = function() return false end }
                local isolated = { IsValid = function() return true end, GetClosestPointOnArea = at,
                    IsConnected = function() return true end }
                stub(map, "GetSpawns").returns({ [1] = west, [2] = east })
                local load = stub(map, "GetNavSamples").returns({ { pos = enemy, yaw = 0 }, { pos = tie, yaw = 0 },
                    { pos = oneWay, yaw = 0 }, { pos = safe, yaw = 0 } })
                stub(navmesh, "GetNearestNavArea").with(function(pos) return pos == oneWay and isolated or area end)
                stub(spawns, "_SafePoint").with(function(pos, _, occupied)
                    if not spawns._Occupied(pos, occupied) then return pos end
                end)
                for _, point in ipairs(west) do
                    PW._MatchRules.points[actor(1)] = { pos = point.pos, yaw = point.yaw }
                end
                local sixth = actor(1)
                local opts = { safe = true, enemies = {}, mates = {} } --[[@as PW.SpawnPickOpts]]
                local pick = must(spawns.Pick)
                local result = must(pick(sixth, opts))
                expect(result.pos).to.equal(safe)
                PW._MatchRules.points[sixth] = result
                expect(pick(actor(1), opts)).to.beNil()
                expect(load.callCount).to.equal(1)
            end
        },
        {
            name = "A unique bank anchor is eligible at exactly 256 HU; a cross-bank tie is not",
            func = function()
                local spawns, map = must(PW.Spawns), must(PW.Map)
                local west, east = bank(1, 0), bank(1, 512)
                local tie, outside, endpoint = Vector(256, 0, 1), Vector(0, 257, 1), Vector(0, 256, 1)
                local area = { IsValid = function() return true end, GetClosestPointOnArea = function(_, pos)
                    return pos
                end }
                stub(map, "GetSpawns").returns({ [1] = west, [2] = east })
                stub(map, "GetNavSamples").returns({ { pos = tie, yaw = 0 }, { pos = outside, yaw = 0 },
                    { pos = endpoint, yaw = 0 } })
                stub(navmesh, "GetNearestNavArea").returns(area)
                stub(spawns, "_SafePoint").with(function(pos) if pos ~= west[1].pos then return pos end end)
                local result = must(spawns.Pick)(actor(1), { safe = true, enemies = {}, mates = {} })
                expect(must(result).pos).to.equal(endpoint)
            end
        },
        {
            name = "An explicit S&D side pool never loads nav overflow; the ordinary no-nav pool fails safely",
            func = function()
                local spawns, map = must(PW.Spawns), must(PW.Map)
                local authored = { [1] = bank(1, 0), [2] = bank(1, 160) }
                stub(map, "GetSpawns").returns(authored)
                local load = stub(map, "GetNavSamples").returns({})
                stub(spawns, "_SafePoint").returns(nil)
                local pick = must(spawns.Pick)
                expect(pick(actor(1), { safe = true, sideOnly = true,
                    spawns = authored, enemies = {}, mates = {} })).to.beNil()
                expect(load.callCount).to.equal(0)
                expect(pick(actor(1), { safe = true, enemies = {}, mates = {} })).to.beNil()
                expect(load.callCount).to.equal(1)
            end
        }
    }
}
