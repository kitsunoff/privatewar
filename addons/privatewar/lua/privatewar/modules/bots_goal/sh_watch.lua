-- Bots goal, corner checks (changes/planned/snd-bot-behaviour.md step 4; 07-bots.md d.6; docs/api/bots-blackboard.md
-- `corner_check`). Pure rules of the walking view, included by shared.lua:
--   WatchPoints: once per path, the centres of areas next to the path but not on it (side doorways) and a few hiding
--     spots, tagged with the waypoint index they belong to, capped.
--   CornerPreaim: a point past an upcoming turn sharper than 45 degrees within 250 units.
--   PickGlance: an unchecked watch point beside the path (30 to 120 degrees off the heading, 100 to 1200 units away).
--   WalkView: the order of one follower tick: sprint or a target keep the look-ahead; else a corner pre-aim (rolled
--     once per corner with probability corner_check), an active glance, a new glance at most every
--     8 - 6 x corner_check seconds, else the look-ahead point. Points inside the central view cone count as checked.

local lib = PW.BotGoal --[[@as PW.BotGoalLib]]

local cell, seenCone, seenRange = 32, math.cos(math.rad(45)), 1200
local glanceMin, glanceSpread = 0.4, 0.4

---@param pos Vector
---@return string
local function keyOf(pos)
    return string.format("%d:%d:%d", math.floor(pos.x / cell), math.floor(pos.y / cell), math.floor(pos.z / cell))
end

---@param out PW.BotWatchPoint[]
---@param seen table<string, boolean>
---@param pos Vector
---@param index integer
---@param max integer
local function add(out, seen, pos, index, max)
    if #out >= max then return end
    local key = keyOf(pos)
    if seen[key] then return end
    seen[key] = true
    out[#out + 1] = { pos = pos, index = index, key = key }
end

function lib.WatchPoints(w, opts)
    local max = opts ~= nil and opts.max or 24
    local perArea = opts ~= nil and opts.spotsPerArea or 1
    ---@type table<integer, boolean>
    local onPath = {}
    for _, id in ipairs(w.path) do onPath[id] = true end
    ---@type PW.BotWatchPoint[]
    local out = {}
    ---@type table<string, boolean>
    local seen = {}
    ---@type table<integer, boolean>
    local used = {}
    for index, id in ipairs(w.path) do
        for _, other in ipairs(w.neighbours(id)) do
            local centre = w.centres[other]
            if not onPath[other] and not used[other] and centre ~= nil then
                used[other] = true
                add(out, seen, centre, index, max)
            end
        end
        local spots = w.spots[id] or {}
        for i = 1, math.min(perArea, #spots) do add(out, seen, spots[i], index, max) end
    end
    return out
end

---The turn in degrees between two 2D directions (0 straight on, 180 back).
---@param a Vector
---@param b Vector
---@return number
local function turnOf(a, b)
    local la, lb = a:Length2D(), b:Length2D()
    if la <= 0 or lb <= 0 then return 0 end
    local cos = (a.x * b.x + a.y * b.y) / (la * lb)
    return math.deg(math.acos(math.Clamp(cos, -1, 1)))
end

function lib.CornerPreaim(points, index, pos, opts)
    local turn = opts ~= nil and opts.turn or 45
    local ahead = opts ~= nil and opts.ahead or 250
    local beyond = opts ~= nil and opts.beyond or 200
    local from, travelled = pos, 0
    for j = index, #points - 1 do
        local corner, after = points[j], points[j + 1]
        travelled = travelled + (corner - from):Length2D()
        if travelled > ahead then return nil, nil end
        local incoming, outgoing = corner - from, after - corner
        if incoming:Length2D() > 1 and turnOf(incoming, outgoing) > turn then
            local dir = Vector(outgoing.x, outgoing.y, 0)
            dir:Normalize()
            return corner + dir * beyond, j
        end
        from = corner
    end
    return nil, nil
end

---The angle in degrees between a 2D unit heading and the direction from pos to point; also the 2D distance.
---@param pos Vector
---@param heading Vector
---@param point Vector
---@return number angle, number dist
local function sideOf(pos, heading, point)
    local dx, dy = point.x - pos.x, point.y - pos.y
    local dist = math.sqrt(dx * dx + dy * dy)
    if dist <= 0 then return 0, 0 end
    local cos = (dx * heading.x + dy * heading.y) / dist
    return math.deg(math.acos(math.Clamp(cos, -1, 1))), dist
end

---@param checked PW.BotChecked
---@param key string
---@param now number
---@param memory number
---@return boolean
local function recent(checked, key, now, memory)
    local at = checked[key]
    return at ~= nil and now - at < memory
end

---The glance score of a watch point (higher is better), nil when it is not a candidate.
---@param g PW.BotGlanceInput
---@param o PW.BotGlanceOpts
---@param point PW.BotWatchPoint
---@return number?
local function glanceScore(g, o, point)
    if point.index < g.index - (o.behind or 1) or point.index > g.index + (o.window or 8) then return nil end
    if recent(g.checked, point.key, g.now, o.memory or 10) then return nil end
    local maxD = o.maxDist or 1200
    local angle, dist = sideOf(g.pos, g.heading, point.pos)
    if angle < (o.minAngle or 30) or angle > (o.maxAngle or 120) then return nil end
    if dist < (o.minDist or 100) or dist > maxD then return nil end
    return math.sin(math.rad(angle)) * (1 - 0.5 * dist / maxD)
end

function lib.PickGlance(g, opts)
    local o = opts or {}
    ---@type PW.BotWatchPoint[]
    local best = {}
    local bestScore = -math.huge
    for _, point in ipairs(g.watch) do
        local score = glanceScore(g, o, point)
        if score ~= nil and score > bestScore + 1e-9 then
            best, bestScore = { point }, score
        elseif score ~= nil and math.abs(score - bestScore) <= 1e-9 then
            best[#best + 1] = point
        end
    end
    if #best == 0 then return nil end
    return best[math.min(#best, math.floor(g.random() * #best) + 1)]
end

function lib.MarkSeen(watch, pos, facing, checked, now)
    for _, point in ipairs(watch) do
        local dx, dy = point.pos.x - pos.x, point.pos.y - pos.y
        local dist = math.sqrt(dx * dx + dy * dy)
        if dist > 0 and dist <= seenRange and (dx * facing.x + dy * facing.y) / dist >= seenCone then
            checked[point.key] = now
        end
    end
end

function lib.GlanceEvery(cornerCheck)
    if cornerCheck <= 0 then return nil end
    return 8 - 6 * math.min(cornerCheck, 1)
end

function lib.NewWatchState()
    return { checked = {}, corners = {}, nextGlance = 0 }
end

---The 2D unit direction from pos toward point (the facing when they coincide).
---@param pos Vector
---@param point Vector
---@param fallback Vector
---@return Vector
local function headingOf(pos, point, fallback)
    local dir = Vector(point.x - pos.x, point.y - pos.y, 0)
    if dir:Length2D() <= 0 then return fallback end
    dir:Normalize()
    return dir
end

---A new glance when one is due and a candidate exists.
---@param v PW.BotWalkViewInput
---@param every number
---@return Vector?
local function newGlance(v, every)
    local st = v.state
    if v.now < st.nextGlance then return nil end
    local pick = lib.PickGlance({ watch = v.watch, pos = v.pos, heading = headingOf(v.pos, v.look, v.facing),
        index = v.index, checked = st.checked, now = v.now, random = v.random })
    if pick == nil then return nil end
    st.glance = { pos = pick.pos, untilTime = v.now + glanceMin + glanceSpread * v.random() }
    st.nextGlance = v.now + every
    st.checked[pick.key] = v.now
    return pick.pos
end

function lib.WalkView(v)
    local st = v.state
    local every = lib.GlanceEvery(v.cornerCheck)
    if v.sprint or v.hasTarget or every == nil then
        st.glance = nil
        return v.look, "ahead"
    end
    lib.MarkSeen(v.watch, v.pos, v.facing, st.checked, v.now)
    local corner, at = lib.CornerPreaim(v.points, v.index, v.pos)
    if corner ~= nil and at ~= nil then
        local wanted = st.corners[at]
        if wanted == nil then
            wanted = v.random() < v.cornerCheck
            st.corners[at] = wanted
        end
        if wanted then return corner, "corner" end
    end
    local glance = st.glance
    if glance ~= nil and v.now < glance.untilTime then return glance.pos, "glance" end
    st.glance = nil
    local point = newGlance(v, every)
    if point ~= nil then return point, "glance" end
    return v.look, "ahead"
end
