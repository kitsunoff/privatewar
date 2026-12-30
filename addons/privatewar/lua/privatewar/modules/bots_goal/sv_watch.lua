-- Bots goal, server glue of route variety and corner checks (changes/planned/snd-bot-behaviour.md steps 3b and 4b;
-- included by init.lua). Thin wrappers around the pure rules of sh_follow.lua and sh_watch.lua:
--   Waypoints: once per arrived path, each area is entered at a portal point along the shared edge (per bot and per
--     round through PW.BotNav.RoundSeed); an edge shorter than 48 units, a drop or a missing edge keeps the closest
--     point. Two extent reads per step, no per-tick cost.
--   Watch points: once per arrived path, neighbours from the cached nav graph adjacency (PW.BotNav.Neighbours) and the
--     first hiding spot of each path area; at most 24 points.
--   Walking view: per follower tick, PW.BotGoal.WalkView over plain data (at most 24 dot products, no traces).

local lib = PW.BotGoal --[[@as PW.BotGoalLib]]

local minEdge = 48

---@param area CNavArea
---@return PW.BotAreaExtent
local function extentOf(area)
    local info = area:GetExtentInfo() --[[@as { lo: Vector, hi: Vector }]]
    return { lo = info.lo, hi = info.hi }
end

---Where the path enters area from prev: a portal point for this bot, else the closest point to prev's centre.
---@param prev CNavArea
---@param area CNavArea
---@param seed integer
---@param botId integer
---@param mate Vector?
---@return Vector
local function entryOf(prev, area, seed, botId, mate)
    local edge = lib.SharedEdge(extentOf(prev), extentOf(area))
    if edge == nil or edge.from:Distance(edge.to) < minEdge then
        return area:GetClosestPointOnArea(prev:GetCenter())
    end
    local point = lib.PortalPoint(edge.from, edge.to, lib.PortalT(seed, botId, area:GetID()), 16, mate)
    return area:GetClosestPointOnArea(point) or point
end

---Match directed portals only. Oncoming traffic remains the yielding layer's responsibility.
---@param path PW.BotPath?
---@param from integer
---@param to integer
---@return Vector?
local function sharedLeg(path, from, to)
    if not path or not path.areas then return nil end
    for i = path.index, math.min(path.index + 5, #path.areas - 1) do
        if path.areas[i] == from and path.areas[i + 1] == to then return path.points[i] end
    end
end

function lib._PathWaypoints(handle, final, botId, mate)
    local ids = handle.path or {}
    local seed = PW.BotNav.RoundSeed()
    ---@type PW.BotGoalStep[]
    local steps = {}
    for i = 2, #ids do
        local prev, area = navmesh.GetNavAreaByID(ids[i - 1]), navmesh.GetNavAreaByID(ids[i])
        if prev ~= nil and area ~= nil then
            local used = mate and i <= 7 and sharedLeg(mate, ids[i - 1], ids[i]) or nil
            steps[#steps + 1] = { entry = entryOf(prev, area, seed, botId, used), center = area:GetCenter() }
        end
    end
    if handle.partial then
        local last = navmesh.GetNavAreaByID(ids[#ids] or -1)
        final = last ~= nil and last:GetCenter() or final
    end
    return lib.Waypoints(steps, final)
end

function lib._PathWatch(handle)
    local ids = handle.path or {}
    local nav = PW.BotNav
    ---@type integer[]
    local path = {}
    ---@type PW.BotAreaPoints
    local centres = {}
    ---@type PW.BotAreaSpots
    local spots = {}
    ---@param id integer
    ---@return integer[]
    local function neighbours(id)
        local list = nav.Neighbours ~= nil and nav.Neighbours(id) or {}
        for _, other in ipairs(list) do
            local area = centres[other] == nil and navmesh.GetNavAreaByID(other) or nil
            if area ~= nil then centres[other] = area:GetCenter() end
        end
        return list
    end
    for i = 2, #ids do
        local area = navmesh.GetNavAreaByID(ids[i])
        path[#path + 1] = ids[i]
        if area ~= nil then spots[ids[i]] = area:GetHidingSpots() --[[@as Vector[] ]] end
    end
    return lib.WatchPoints({ path = path, neighbours = neighbours, centres = centres, spots = spots })
end

---The difficulty's corner_check (0..1; the tier of bots.difficulty when the board has none).
---@param board PW.BotBoard
---@return number
local function cornerCheck(board)
    local tier = PW.Setting("bots.difficulty")
    local picked = PW.BotProfiles.Pick({ "corner_check" }, board.difficulty, isstring(tier) and tier or nil)
    return math.Clamp(tonumber(picked.corner_check) or 0.4, 0, 1)
end

function lib._WalkViewPoint(st, board, path, pos, look, now)
    local view = st.view
    if view == nil then
        view = lib.NewWatchState()
        st.view = view
    end
    local intent = board.intent
    local facing = st.bot:EyeAngles():Forward() --[[@as Vector]]
    facing.z = 0
    if facing:Length2D() > 0 then facing:Normalize() end
    local point = lib.WalkView({ points = path.points, index = path.index, pos = pos, look = look, facing = facing,
        watch = path.watch or {}, state = view, now = now, cornerCheck = cornerCheck(board),
        sprint = intent ~= nil and intent.sprint == true, hasTarget = board.target ~= nil, random = math.random })
    return point
end
