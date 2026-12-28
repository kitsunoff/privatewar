-- Local transit steering only. No reservations on the other bot, searches or changes to its goal.
---@class PW.TransitState
---@field peer? integer
---@field actor? Player
---@field goal? table
---@field axis? Vector
---@field pocket? Vector
---@field retry? number
---@field untilTime? number

---@class PW.TransitFollower
local passage = {}
---@type table<PW.BotPath, PW.TransitState>
local states = setmetatable({}, { __mode = "k" })
local reach, width = 48, 32

---@param state PW.TransitState
---@param now number
local function release(state, now)
    state.peer, state.goal, state.pocket = nil, nil, nil
    state.retry = now + 3
end

-- Project both axis-aligned player hulls onto the normal to the oncoming lane.
-- A diagonal approach needs more separation than an axis-aligned one.
---@param pos Vector
---@param other { pos: Vector, dir: Vector }
local function clearsLane(pos, other)
    local dir, offset = other.dir, pos - other.pos
    local across = math.abs(offset.x * dir.y - offset.y * dir.x)
    return across >= width * (math.abs(dir.x) + math.abs(dir.y))
end

-- Return a displacement (zero means wait in the pocket), or nil for ordinary following.
-- Keep the original passage axis even when a waypoint changes as we back out.
---@param state PW.TransitState
---@param now number
---@param id integer
---@param pos Vector
---@param dir Vector
---@param other? { id: integer, goal: table, pos: Vector, dir: Vector }
---@param room fun(dir: Vector): number
---@return Vector?
function passage.Step(state, now, id, pos, dir, other, room)
    if state.peer and state.axis and state.untilTime then
        if not other or other.id ~= state.peer or other.goal ~= state.goal or now >= state.untilTime
            or other.dir:Dot(state.axis) > -0.5 or (other.pos - pos):Dot(state.axis) < -width then
            release(state, now)
            return nil
        end
        if state.pocket then
            local delta = state.pocket - pos
            delta.z = 0
            if delta:Length() < 6 and clearsLane(pos, other) then return Vector() end
            if clearsLane(state.pocket, other) then return delta end
            -- The peer's lane shifted. Find another exit rather than wait in its way.
            state.pocket = nil
        end
    elseif not other or now < (state.retry or 0) or id <= other.id or dir:Dot(other.dir) > -0.5
        or (other.pos - pos):Dot(dir) <= 0 then
        return nil
    end

    local axis = state.peer and state.axis or dir
    local side = Vector(-axis.y, axis.x, 0)
    local left, right = room(side), room(-side)
    if not state.peer then
        -- The two centre offsets together need one player width for a second lane.
        if left + right >= width then return nil end
        state.peer, state.goal, state.axis, state.untilTime = other.id, other.goal, dir, now + 2
    else
        if left < width + 4 or not clearsLane(pos + side * left, other) then left = 0 end
        if right < width + 4 or not clearsLane(pos - side * right, other) then right = 0 end
        if left > 0 or right > 0 then
            local offset = side * (left >= right and left or -right)
            state.pocket = pos + offset
            return offset
        end
    end
    local back = room(-axis)
    if back < 12 then
        release(state, now)
        return nil
    end
    return -axis * back
end

---@param board PW.BotBoard
---@param pos Vector
---@return Vector?
function passage.Transit(board, pos)
    local goal = board.goal
    if not goal or goal.status ~= "moving" or not board.path or board.target
        or goal.priority == "tactical" or goal.priority == "critical"
        or (board.behavior and board.behavior.id == "fight") then return nil end
    local intent = board.intent
    if intent and (intent.target or bit.band(intent.buttons or 0, IN_USE) ~= 0) then return nil end
    if (goal.projected or goal.point):DistToSqr(pos) <= (goal.radius + 96) ^ 2 then return nil end
    local point = board.path.points[board.path.index]
    if not point then return nil end
    local dir = point - pos
    dir.z = 0
    dir:Normalize()
    return dir
end

---@param bot Player
---@param pos Vector
---@param delta Vector
local function sweep(bot, pos, delta)
    local mins, maxs = bot:GetHull()
    local start = pos + Vector(0, 0, 2)
    return util.TraceHull({ start = start, endpos = start + delta, mins = mins, maxs = maxs,
        filter = bot, mask = MASK_PLAYERSOLID })
end

-- Acquire only the first obstacle in the swept lane. Confirm sight to that player,
-- then track by sight alone while we back away or wait off the original line.
---@param bot Player
---@param state PW.TransitState?
---@param pos Vector
---@param dir Vector
local function contact(bot, state, pos, dir)
    ---@type Entity?
    local ent
    if state and state.peer then
        ent = state.actor
    else
        ent = sweep(bot, pos, dir * 72).Entity
    end
    if not ent or not IsValid(ent) or not ent:IsPlayer() then return nil end
    local mate = ent --[[@as Player]]
    if not mate:IsBot() or bot:UserID() <= mate:UserID() or not mate:Alive() or not mate:OnGround()
        or not PW.IsEnemy or PW.IsEnemy(bot, mate) then
        return nil
    end
    local start, dest = pos + Vector(0, 0, 36), mate:WorldSpaceCenter()
    if dest:DistToSqr(start) > 128 * 128 then return nil end
    local sight = util.TraceLine({ start = start, endpos = dest, mask = MASK_PLAYERSOLID, filter = bot })
    if sight.Entity ~= mate then return nil end
    local board = assert(assert(PW.BotGoal).BoardOf)(mate)
    if not board or not board.goal then return nil end
    local at = mate:GetPos()
    local heading = passage.Transit(board, at)
    if not heading then return nil end
    return { id = mate:UserID(), goal = board.goal, pos = at, dir = heading, actor = mate }
end

---@param bot Player
---@param pos Vector
---@param dir Vector
local function clearance(bot, pos, dir)
    local hull = sweep(bot, pos, dir * reach)
    if hull.StartSolid or hull.AllSolid then return 0 end
    return math.max(0, reach * hull.Fraction - 1)
end

---@param bot Player
---@param pos Vector
---@param delta Vector
local function supported(bot, pos, delta)
    for i = 1, 2 do
        local p = pos + delta * (i / 2)
        local floor = util.TraceLine({ start = p + Vector(0, 0, 18), endpos = p - Vector(0, 0, 18),
            mask = MASK_PLAYERSOLID, filter = bot })
        if not floor.Hit or floor.StartSolid or floor.HitNormal.z < 0.7 then return false end
    end
    return true
end

-- Key by the current path: replacement, clear, death and repath all retire the manoeuvre.
---@param bot Player
---@param board PW.BotBoard
---@param pos Vector
---@param now number
---@param level integer
---@return Vector?
function passage.Move(bot, board, pos, now, level)
    local path = assert(board.path)
    local state = states[path]
    if level >= 3 or not bot:OnGround() or bot:GetMoveType() == MOVETYPE_LADDER then
        states[path] = nil
        return nil
    end
    if (not state or not state.peer)
        and (level > 0 or bot:GetVelocity():Length2D() > 60 or (state and now < (state.retry or 0))) then return nil end
    local dir = passage.Transit(board, pos)
    if not dir then
        states[path] = nil
        return nil
    end
    local other = contact(bot, state, pos, dir)
    if not other and not state then return nil end
    state = state or {}
    local delta = passage.Step(state, now, bot:UserID(), pos, dir, other, function(axis)
        return clearance(bot, pos, axis)
    end)
    if state.peer and other and delta then
        state.actor = other.actor
        if not delta:IsZero() and (delta:Length() > reach or not supported(bot, pos, delta)) then
            release(state, now)
            delta = nil
        end
    end
    if not state.peer then state.actor = nil end
    if state.peer or state.retry then states[path] = state end
    return delta
end

return passage
