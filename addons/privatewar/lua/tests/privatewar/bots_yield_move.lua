-- Drive the scheduled follower's Move entry point. Only the engine queries are replaced.
local passage = include("privatewar/modules/bots_goal/sv_yield.lua") --[[@as PW.TransitFollower]]

local function yes() return true end

---@param id integer
---@param pos Vector
---@param goalX number
local function actor(id, pos, goalX)
    local point = Vector(goalX, pos.y, 0)
    local board = { goal = { status = "moving", point = point, priority = "objective", radius = 48 },
        path = { points = { point }, index = 1 }, intent = { buttons = 0 } }
    return { pos = pos, board = board, IsValid = yes, IsPlayer = yes, IsBot = yes, Alive = yes, OnGround = yes,
        UserID = function() return id end, GetPos = function(self) return self.pos end,
        WorldSpaceCenter = function(self) return self.pos + Vector(0, 0, 36) end,
        GetMoveType = function() return MOVETYPE_WALK end, GetVelocity = function() return Vector() end,
        GetHull = function() return Vector(-16, -16, 0), Vector(16, 16, 72) end }
end

-- Axis-aligned corridor. A forward sweep hits the opposite player only if their Y intervals
-- overlap; a centre ray has zero width. A recess opens on the negative Y side at X = 72.
---@param stubber fun(tbl: table, key: string): any
local function lane(stubber, offset)
    local a = actor(1, Vector(0, -offset, 0), 512)
    local b = actor(2, Vector(32, offset, 0), -512)
    local world = { half = 28, traces = 0, enemy = false, wall = false, occluded = false, blocker = a }
    stubber(PW, "IsEnemy").with(function() return world.enemy end)
    stubber(assert(PW.BotGoal), "BoardOf").with(function(bot) return bot.board end)
    stubber(util, "TraceHull").with(function(data)
        local trace = data --[[@as {start: Vector, endpos: Vector, mins: Vector, maxs: Vector, filter: table}]]
        world.traces = world.traces + 1
        local start, delta = trace.start, trace.endpos - trace.start
        local peer = trace.filter == b and world.blocker or b
        if math.abs(delta.y) > math.abs(delta.x) then
            local room = delta.y > 0 and world.half - trace.maxs.y - start.y
                or world.half + trace.mins.y + start.y
            if start.x >= 72 and delta.y < 0 then room = 37 + start.y end
            return { Fraction = math.min(1, room / math.abs(delta.y)) }
        end
        if world.wall then return { Fraction = 0.1, HitWorld = true } end
        local ahead = (peer.pos.x - start.x) * (delta.x > 0 and 1 or -1)
        if ahead > 0 and ahead <= math.abs(delta.x) + 32
            and start.y + trace.maxs.y > peer.pos.y - 16 and start.y + trace.mins.y < peer.pos.y + 16 then
            return { Entity = peer, Fraction = math.max(0, (ahead - 32) / math.abs(delta.x)) }
        end
        return { Fraction = 1 }
    end)
    stubber(util, "TraceLine").with(function(trace)
        world.traces = world.traces + 1
        if trace.endpos.z < 0 then return { Hit = true, HitNormal = Vector(0, 0, 1) } end
        if world.wall or world.occluded then return { HitWorld = true } end
        local peer = trace.filter == b and world.blocker or b
        if math.abs(trace.endpos.y - peer.pos.y) < 16 then return { Entity = peer } end
        return {}
    end)
    return world, a, b
end

local function move(bot, t)
    return passage.Move(bot, bot.board, bot.pos, t, 0)
end

return {
    groupName = "PW bots transit contact and clearance",
    cases = {
        {
            name = "56-wide corridor: offset hulls overlap by 12; only the higher id yields within seven traces",
            func = function()
                local world, a, b = lane(stub, 10)
                expect(move(a, 0)).to.beNil()
                world.traces = 0
                expect(assert(move(b, 0)).x > 0).to.beTrue()
                expect(world.traces <= 7).to.beTrue()
                world.traces = 0
                expect(assert(move(b, 0.1)).x > 0).to.beTrue()
                expect(world.traces <= 6).to.beTrue()
            end,
        },
        {
            name = "Wide lane and disjoint tracks keep following; one sweep per slow tick without contact",
            func = function()
                local world, a, b = lane(stub, 10)
                world.half = 64
                expect(move(b, 0)).to.beNil()
                a.pos.y, a.board.path.points[1].y = -30, -30
                world.traces = 0
                for i = 1, 24 do expect(move(b, i / 10)).to.beNil() end
                expect(world.traces).to.equal(24)
            end,
        },
        {
            name = "First obstacle, occluded player and enemy never start a retreat",
            func = function()
                local world, _, b = lane(stub, 10)
                world.wall = true
                expect(move(b, 0)).to.beNil()
                world.wall, world.occluded = false, true
                expect(move(b, 0.1)).to.beNil()
                world.occluded, world.enemy = false, true
                expect(move(b, 0.2)).to.beNil()
                world.enemy = false
                expect(assert(move(b, 0.3)).x > 0).to.beTrue()
            end,
        },
        {
            name = "36-unit pocket: keep moving at 31, wait clear, then give control back to the original path",
            func = function()
                local _, a, b = lane(stub, 0)
                local path = b.board.path
                expect(assert(move(b, 0)).x > 0).to.beTrue()
                b.pos.x, a.pos.x = 72, 40
                expect(math.abs(assert(move(b, 0.2)).y + 36) < 0.01).to.beTrue()
                b.pos.y = -31
                expect(assert(move(b, 0.3)).y < 0).to.beTrue()
                -- Even a 33-unit displacement is not clearance if the approaching lane shifts by two.
                b.pos.y, a.pos.y, a.board.path.points[1].y = -33, -2, -2
                expect(assert(move(b, 0.4)).y < 0).to.beTrue()
                b.pos.y = -36
                expect(assert(move(b, 0.5)):IsZero()).to.beTrue()
                a.pos.x = 106
                expect(move(b, 0.8)).to.beNil()
                expect(b.board.path == path and path.index == 1).to.beTrue()
                expect(assert(passage.Transit(b.board, b.pos)).x < 0).to.beTrue()
            end,
        },
        {
            name = "A pocket too close to the oncoming lane is not a safe waiting spot",
            func = function()
                local _, a, b = lane(stub, 0)
                expect(assert(move(b, 0)).x > 0).to.beTrue()
                b.pos.x, a.pos.x = 72, 40
                expect(assert(move(b, 0.2)).y < 0).to.beTrue()
                a.pos.y, a.board.path.points[1].y = -10, -10
                expect(assert(move(b, 0.3)).x > 0).to.beTrue()
            end,
        },
        {
            name = "A changed blocker or goal, lost sight and timeout end the retreat with a cooldown",
            func = function()
                local world, a, b = lane(stub, 0)
                expect(assert(move(b, 0)).x > 0).to.beTrue()
                world.blocker = actor(3, a.pos, 512)
                expect(move(b, 0.1)).to.beNil()
                world.blocker = a
                expect(move(b, 0.2)).to.beNil()
                expect(assert(move(b, 4)).x > 0).to.beTrue()
                a.board.goal = actor(1, a.pos, 640).board.goal
                expect(move(b, 4.1)).to.beNil()
                expect(assert(move(b, 8)).x > 0).to.beTrue()
                world.occluded = true
                expect(move(b, 8.1)).to.beNil()
                world.occluded = false
                expect(assert(move(b, 12)).x > 0).to.beTrue()
                expect(move(b, 14)).to.beNil()
                expect(move(b, 14.1)).to.beNil()
            end,
        },
        {
            name = "Plant and defuse use take precedence on either side, including during a retreat",
            func = function()
                local world, a, b = lane(stub, 0)
                b.board.intent.buttons = IN_USE
                expect(move(b, 0)).to.beNil()
                expect(world.traces).to.equal(0)
                b.board.intent.buttons, a.board.intent.buttons = 0, IN_USE
                expect(move(b, 0.1)).to.beNil()
                a.board.intent.buttons = 0
                expect(assert(move(b, 0.2)).x > 0).to.beTrue()
                b.board.intent.buttons = IN_USE
                expect(move(b, 0.3)).to.beNil()
                expect(b.board.intent.buttons).to.equal(IN_USE)
            end,
        },
    },
}
