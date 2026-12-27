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
        mins = Vector(-30, -30, 0), maxs = Vector(30, 30, 65), mask = MASK_SOLID, filter = owner })
    if hull.Hit or hull.StartSolid or hull.AllSolid then return nil end
    for _, offset in ipairs({ Vector(-15, -15, 0), Vector(-15, 15, 0), Vector(15, -15, 0), Vector(15, 15, 0) }) do
        local foot = pos + offset
        if not ai.Ground(util.TraceLine({ start = foot, endpos = foot - Vector(0, 0, 5), mask = MASK_SOLID })) then
            return nil
        end
    end
    return { start = pos, station = pos, facing = yaw, team = owner:Team() }
end

-- Reserve room for the stock helicopter including its rotors while it turns at the station.
local mins, maxs = Vector(-416, -416, -104), Vector(416, 416, 192)

function ai.Corridor(start, finish, prop)
    local tr = util.TraceHull({ start = start, endpos = finish, mins = mins, maxs = maxs,
        mask = MASK_SOLID, filter = prop })
    return not tr.Hit and not tr.StartSolid and not tr.AllSolid
end

-- Trace out from the designated station to the world boundary. Back off from contact so the approach
-- starts inside the playable airspace. Reject routes ending against a prop rather than a world surface.
---@param start Vector
---@param direction Vector
---@return Vector?
local function boundary(start, direction)
    local tr = util.TraceHull({ start = start, endpos = start + direction * 32768, mins = mins, maxs = maxs,
        mask = MASK_SOLID })
    if tr.StartSolid or tr.AllSolid or not tr.HitWorld or tr.HitPos:DistToSqr(start) < 1300 * 1300 then return nil end
    local edge = tr.HitPos - direction * 32
    if util.IsInWorld(edge) and ai.Corridor(edge, start) then return edge end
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

function ai.Approach(start, station, fraction)
    if fraction >= 1 then return station, true end
    return start + (station - start) * math.max(0, fraction), false
end

function ai.Flight(owner)
    local eye = owner:EyePos()
    local aim = util.TraceLine({ start = eye, endpos = eye + owner:GetAimVector() * 32768,
        filter = owner, mask = MASK_SHOT })
    if not aim.Hit or aim.HitSky or aim.StartSolid or aim.AllSolid then return nil end
    local target = aim.HitPos + aim.HitNormal * 4
    local station = target + Vector(0, 0, 640)
    if not util.IsInWorld(station) then return nil end
    local vertical = util.TraceLine({ start = target, endpos = station, mask = MASK_SOLID_BRUSHONLY })
    if vertical.Hit or vertical.StartSolid then return nil end
    local edge = ai.Edge(station, boundary)
    if edge == nil then return nil end
    return { start = edge, station = station, facing = (station - edge):Angle(), team = owner:Team() }
end
