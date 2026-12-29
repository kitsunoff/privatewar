local ai = assert(assert(PW.Streaks)._AI)

function ai.Ground(trace)
    return trace.Hit == true and trace.HitWorld == true and not trace.HitSky
        and not trace.StartSolid and not trace.AllSolid and trace.HitNormal.z >= 0.99
end

-- Sweep the entire turret footprint through the space ahead, then check each foot for a ledge.
function ai.Sentry(owner)
    local yaw = Angle(0, owner:EyeAngles().y, 0)
    local start = owner:GetPos() + Vector(0, 0, 32)
    local drop = start + yaw:Forward() * 86
    local floor = util.TraceLine({ start = drop, endpos = drop - Vector(0, 0, 70), mask = MASK_SOLID })
    if not ai.Ground(floor) or bit.band(util.PointContents(floor.HitPos + Vector(0, 0, 1)), MASK_WATER) ~= 0 then
        return nil
    end
    local pos = floor.HitPos + Vector(0, 0, 1)
    local hull = util.TraceHull({ start = Vector(start.x, start.y, pos.z), endpos = pos,
        mins = Vector(-30, -30, 0), maxs = Vector(30, 30, 84), mask = MASK_SOLID, filter = owner })
    if hull.Hit or hull.StartSolid or hull.AllSolid then return nil end
    for _, offset in ipairs({ Vector(-15, -15, 0), Vector(-15, 15, 0), Vector(15, -15, 0), Vector(15, 15, 0) }) do
        local foot = pos + offset
        if not ai.Ground(util.TraceLine({ start = foot, endpos = foot - Vector(0, 0, 5), mask = MASK_SOLID })) then
            return nil
        end
    end
    return { start = pos, station = pos, facing = yaw, team = owner:Team() }
end

-- Straight flight, launch dip and pitched rotor. The NPC's collision box alone is only +/-38.
local mins, maxs = Vector(-416, -416, -256), Vector(416, 416, 336)

function ai.Corridor(start, finish, prop)
    local tr = util.TraceHull({ start = start, endpos = finish, mins = mins, maxs = maxs,
        mask = MASK_SOLID, filter = prop })
    return not tr.Hit and not tr.StartSolid and not tr.AllSolid
end

-- The sensor and physics bone followers are owned by (but not all parented to) the NPC.
function ai.Ahead(npc, position, velocity)
    local tr = util.TraceHull({ start = position, endpos = position + velocity * 0.3,
        mins = Vector(-104, -104, -96), maxs = Vector(104, 104, 80), mask = MASK_SOLID,
        filter = function(ent) return ent ~= npc and ent:GetOwner() ~= npc end })
    return not tr.Hit and not tr.StartSolid and not tr.AllSolid
end

-- The stock NPC banks back after crossing the node. At 950/500 the measured center drifted
-- 375/195 laterally and the rotor reached +358/+298 above station. Add its 310-unit sweep
-- to the lateral drift and protect both the approach to the node and the full stopping run.
---@param station Vector
---@param direction Vector
---@param fast boolean
local function braking(station, direction, fast)
    local radius = fast and 736 or 544
    local tr = util.TraceHull({ start = station - direction * (fast and 800 or 400),
        endpos = station + direction * (fast and 1200 or 400),
        mins = Vector(-radius, -radius, fast and -320 or -256),
        maxs = Vector(radius, radius, fast and 400 or 336), mask = MASK_SOLID })
    return not tr.Hit and not tr.StartSolid and not tr.AllSolid
end

-- Trace outward with the same swept hull as the inbound path. Only sky is a map edge.
---@param start Vector
---@param direction Vector
---@return Vector?
local function boundary(start, direction)
    local tr = util.TraceHull({ start = start, endpos = start + direction * 32768, mins = mins, maxs = maxs,
        mask = MASK_SOLID })
    if tr.StartSolid or tr.AllSolid or not tr.HitSky or tr.HitPos:DistToSqr(start) < 1300 * 1300 then return nil end
    local edge = tr.HitPos - direction * 96
    if util.IsInWorld(edge) and braking(start, -direction, false) then return edge end
    return nil
end

function ai.Edge(station, probe)
    local best, distance = nil, 1200 * 1200
    for index = 0, 7 do
        local point = probe(station, Angle(0, index * 45, 0):Forward())
        if point ~= nil and point:DistToSqr(station) > distance then
            best, distance = point, point:DistToSqr(station)
        end
    end
    return best
end

local compactSpeed = 112

function ai.Arrived(position, station, speed)
    local radius = speed == compactSpeed and 64 or 240
    return position:DistToSqr(station) <= radius * radius
end

---@param point Vector
---@param owner? Player ignore only the caller when checking upward from the aim point
---@return number?
local function sky(point, owner)
    local tr = util.TraceLine({ start = point, endpos = point + Vector(0, 0, 32768),
        mask = MASK_SOLID, filter = owner })
    if tr.HitSky and not tr.StartSolid and not tr.AllSolid then return tr.HitPos.z end
    return nil
end

---Planning line to the aim point, not the line of fire. The caller can stand on the aim point.
---@param owner Player
---@param target Vector
---@param station Vector
local function visible(owner, target, station)
    local tr = util.TraceLine({ start = station - Vector(0, 0, 60), endpos = target, mask = MASK_SHOT, filter = owner })
    return not tr.Hit and not tr.StartSolid and not tr.AllSolid
end

---@param owner Player
---@param station Vector
---@return PW.AIPlan?
local function approach(owner, station)
    if not util.IsInWorld(station) then return nil end
    local edge = ai.Edge(station, boundary)
    if edge == nil then return nil end
    -- Native flight can overshoot by about 1000 units at patrol speed before returning to the node.
    local direction = (station - edge):GetNormalized()
    local speed = braking(station, direction, true) and 950 or 500
    if edge:Distance(station) > speed * 23 or not ai.Corridor(edge, station) then return nil end
    return { start = edge, station = station, facing = direction:Angle(), team = owner:Team(), speed = speed }
end

-- Three overlapping strips circumscribe a disc (sqrt(3)/2 rounded up). Unlike a single
-- box this does not reserve empty corners at the level of the rotor, tail or fuselage.
---@param start Vector
---@param finish Vector
---@param radius number
---@param bottom number
---@return boolean, Vector?
local function disc(start, finish, radius, bottom)
    for _, scale in ipairs({ { 1, 0.5 }, { 0.87, 0.87 }, { 0.5, 1 } }) do
        local x, y = radius * scale[1], radius * scale[2]
        local tr = util.TraceHull({ start = start, endpos = finish, mins = Vector(-x, -y, bottom),
            maxs = Vector(x, y, 200), mask = MASK_SOLID })
        if tr.StartSolid or tr.AllSolid then return false end
        if tr.Hit then return false, tr.HitPos end
    end
    return true
end

-- At low patrol speed the native takeoff still dips ~90 units, nose down. Reserve the extra
-- depth under the gun, tail and leading blade before committing. Cardinal bearings only:
-- reversing/swapping the two corners below stays axis aligned.
local launch = {
    { -160, 210, 128, -186 }, { 0, 210, 130, -240 }, { -270, 0, 96, -138 },
    { 40, 315, 200, -176 }, { 0, 271, 264, -132 }
}

---@param start Vector
---@param direction Vector
local function takeoff(start, direction)
    local side = Vector(-direction.y, direction.x, 0)
    for _, box in ipairs(launch) do
        local a, b = direction * box[1] - side * box[3], direction * box[2] + side * box[3]
        local tr = util.TraceHull({ start = start, endpos = start + direction * 128,
            mins = Vector(math.min(a.x, b.x), math.min(a.y, b.y), box[4]),
            maxs = Vector(math.max(a.x, b.x), math.max(a.y, b.y), 200), mask = MASK_SOLID })
        if tr.Hit or tr.StartSolid or tr.AllSolid then return false end
    end
    return true
end

local bearings = { Vector(1, 0, 0), Vector(-1, 0, 0), Vector(0, 1, 0), Vector(0, -1, 0) }

---@param station Vector
---@param direction Vector
---@return Vector?
local function compactEdge(station, direction)
    local edge = util.TraceLine({ start = station, endpos = station - direction * 32768, mask = MASK_SOLID })
    if not edge.HitSky or edge.StartSolid or edge.AllSolid then return nil end
    local start = edge.HitPos + direction * 432
    local length = (station - start):Dot(direction)
    if length < 320 or length > 1200 or not util.IsInWorld(start) then return nil end
    if not sky(start) then return nil end
    return start
end

---@param owner Player
---@param start Vector
---@param station Vector
---@param direction Vector
---@param target Vector
---@return Vector?
local function compactClear(owner, start, station, direction, target)
    -- Measured stock rotor radius 286, hub 21 forward, tail 252, gun 204.
    -- Even at 132 the NPC crossed the node by 69 units before reversing. Slow further and keep the reserve.
    local stop = station + direction * 80
    local clear, contact = disc(station, stop, 310, -90)
    if not clear then
        if not contact then return nil end
        stop = contact - direction * 8
        station = stop - direction * 80
        if (station - start):Dot(direction) < 320 or (station - target):Length2D() > 416
            or not visible(owner, target, station) or not sky(station)
            or not disc(station, stop, 310, -90) then return nil end
    end
    if disc(start, station, 310, -50) and disc(start, stop, 256, -96)
        and disc(start, stop, 210, -140) and takeoff(start, direction) then return station end
    return nil
end

---@param owner Player
---@param target Vector
---@param z number
---@return PW.AIPlan?
local function compact(owner, target, z)
    local center = Vector(target.x, target.y, z)
    local attempts = 0
    ---@param station Vector
    ---@param direction Vector
    ---@return PW.AIPlan?
    local function try(station, direction)
        if attempts >= 4 then return nil end
        local start = compactEdge(station, direction)
        if not start then return nil end
        attempts = attempts + 1
        local finish = compactClear(owner, start, station, direction, target)
        if not finish then return nil end
        return { start = start, station = finish, facing = direction:Angle(),
            team = owner:Team(), speed = compactSpeed }
    end
    if util.IsInWorld(center) then
        for _, axis in ipairs(bearings) do
            local plan = try(center, axis)
            if plan then return plan end
        end
    end
    for _, offset in ipairs({ Vector(384, 0), Vector(384, 128), Vector(384, -128) }) do
        for _, axis in ipairs(bearings) do
            local station = center + axis * offset.x + Vector(-axis.y, axis.x, 0) * offset.y
            local plan = util.IsInWorld(station) and visible(owner, target, station) and sky(station)
                and (try(station, axis) or try(station, -axis))
            if plan then return plan end
            if attempts >= 4 then return nil end
        end
    end
    return nil
end

function ai.Flight(owner)
    local eye = owner:EyePos()
    local aim = util.TraceLine({ start = eye, endpos = eye + owner:GetAimVector() * 32768,
        filter = owner, mask = MASK_SHOT })
    if not aim.Hit or aim.HitSky or aim.StartSolid or aim.AllSolid then return nil end
    local target = aim.HitPos + aim.HitNormal * 4
    local ceiling = sky(target, owner)
    if not ceiling or ceiling - target.z < 528 then return nil end
    local z = math.min(target.z + 640, ceiling - 344)
    if z >= target.z + 280 then
        local plan = approach(owner, Vector(target.x, target.y, z))
        if plan then return plan end
    end
    if ceiling - target.z >= 1448 then
        local plan = approach(owner, target + Vector(0, 0, 1104))
        if plan then return plan end
    end
    return compact(owner, target, math.min(target.z + 640, ceiling - 208))
end
