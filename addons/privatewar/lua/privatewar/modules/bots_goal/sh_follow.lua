-- Bots goal, the pure path follower rules (T-5.6; included by shared.lua): waypoint advance, look-ahead, the move
-- toward a point relative to the view, arrival, retry backoff, waypoints from the area steps of a path, ladder view.

local lib = PW.BotGoal --[[@as PW.BotGoalLib]]

local stepHeight = 64

function lib.Advance(points, index, pos, reach)
    while index <= #points do
        local point = points[index]
        local within = (point - pos):Length2D() <= reach and math.abs(point.z - pos.z) <= stepHeight
        local nextPoint = points[index + 1]
        -- A sideways recovery on the floor below a climb can be closer to the exit without passing the landing.
        local past = nextPoint ~= nil and point.z - pos.z <= stepHeight
            and pos:Distance(nextPoint) < point:Distance(nextPoint)
        if not within and not past then break end
        index = index + 1
    end
    return index
end

function lib.LookAhead(points, index, pos, distance)
    local remaining, from = distance, pos
    for i = index, #points do
        local segment = points[i] - from
        local length = segment:Length()
        if length >= remaining and length > 0 then return from + segment * (remaining / length) end
        remaining = remaining - length
        from = points[i]
    end
    return points[#points] or pos
end

function lib.Remaining(points, index, pos)
    local total, from = 0, pos
    for i = index, #points do
        total = total + from:Distance(points[i])
        from = points[i]
    end
    return total
end

function lib.MoveFor(pos, target, yaw, speed)
    local dir = target - pos
    if dir.x == 0 and dir.y == 0 then return 0, 0 end
    local relative = math.rad(math.deg(math.atan2(dir.y, dir.x)) - yaw)
    return math.cos(relative) * speed, -math.sin(relative) * speed
end

local minHeight = 72

function lib.Arrived(pos, point, radius)
    return (point - pos):Length2D() <= radius and math.abs(point.z - pos.z) <= math.max(radius, minHeight)
end

local delays = { 0, 0.5, 1, 2, 4 }

function lib.RetryDelay(attempt)
    return delays[math.Clamp(attempt, 1, #delays)]
end

local entryPull = 16

function lib.Waypoints(steps, final)
    ---@type Vector[]
    local points = {}
    for _, step in ipairs(steps) do
        local toCenter = step.center - step.entry
        local length = toCenter:Length()
        if length > 0 then
            points[#points + 1] = step.entry + toCenter * (math.min(entryPull, length) / length)
        else
            points[#points + 1] = step.entry
        end
    end
    points[#points + 1] = final
    return points
end

local ladderPitch = 70

---@param value number
---@param limit number
---@return number
local function clampStep(value, limit)
    return math.max(-limit, math.min(limit, value))
end

function lib.TurnToward(from, to, maxSpeed, dt)
    local step = math.max(maxSpeed, 0) * math.max(dt, 0)
    local pitch = from.p + clampStep(math.AngleDifference(to.p, from.p), step)
    local yaw = from.y + clampStep(math.AngleDifference(to.y, from.y), step)
    return Angle(math.NormalizeAngle(pitch), math.NormalizeAngle(yaw), 0)
end

function lib.LadderView(pos, target)
    local dir = target - pos
    local yaw = math.deg(math.atan2(dir.y, dir.x))
    return Angle(dir.z >= 0 and -ladderPitch or ladderPitch, yaw, 0)
end

-- Portal offsets (changes/planned/snd-bot-behaviour.md step 3b): a path enters each area at a point along the edge
-- it shares with the previous area, chosen per bot and per round, instead of the closest point to the previous centre.

local edgeTolerance, dropHeight = 8, 20

---The overlap of [a1, a2] and [b1, b2]; nil when it is empty.
---@param a1 number
---@param a2 number
---@param b1 number
---@param b2 number
---@return number?, number?
local function overlap(a1, a2, b1, b2)
    local lo, hi = math.max(a1, b1), math.min(a2, b2)
    if hi <= lo then return nil, nil end
    return lo, hi
end

---The coordinate of the touching sides of a and b along axis, nil when they do not touch there.
---@param a PW.BotAreaExtent
---@param b PW.BotAreaExtent
---@param axis "x"|"y"
---@return number?
local function touching(a, b, axis)
    if math.abs(a.hi[axis] - b.lo[axis]) <= edgeTolerance then return (a.hi[axis] + b.lo[axis]) / 2 end
    if math.abs(b.hi[axis] - a.lo[axis]) <= edgeTolerance then return (b.hi[axis] + a.lo[axis]) / 2 end
    return nil
end

function lib.SharedEdge(a, b)
    local gap = math.max(a.lo.z, b.lo.z) - math.min(a.hi.z, b.hi.z)
    if gap > dropHeight then return nil end
    local z = (a.lo.z + a.hi.z + b.lo.z + b.hi.z) / 4
    local atX = touching(a, b, "x")
    local lo, hi = overlap(a.lo.y, a.hi.y, b.lo.y, b.hi.y)
    if atX ~= nil and lo ~= nil and hi ~= nil then return { from = Vector(atX, lo, z), to = Vector(atX, hi, z) } end
    local atY = touching(a, b, "y")
    lo, hi = overlap(a.lo.x, a.hi.x, b.lo.x, b.hi.x)
    if atY ~= nil and lo ~= nil and hi ~= nil then return { from = Vector(lo, atY, z), to = Vector(hi, atY, z) } end
    return nil
end

function lib.PortalPoint(from, to, t, margin, mate)
    local edge = to - from
    local length = edge:Length()
    if length <= 0 then return Vector(from.x, from.y, from.z) end
    local m = math.min(margin or 16, length / 2)
    local along = math.Clamp(math.Clamp(t, 0, 1) * length, m, length - m)
    if mate and length >= 160 and math.abs(mate.z - from.z) <= 32 then
        local used = (mate - from):Dot(edge) / length
        local gap = along - used
        if math.abs(gap) < 96 then
            local safe = math.max(m, 24)
            local preferred = used + (gap < 0 and -96 or 96)
            along = math.Clamp(preferred, math.min(along, safe), math.max(along, length - safe))
        end
    end
    return from + edge * (along / length)
end

function lib.PortalT(seed, botId, areaId)
    local nav = PW.BotNav
    return 0.2 + 0.6 * nav.Hash01(nav.SubSeed(seed, botId), areaId)
end
