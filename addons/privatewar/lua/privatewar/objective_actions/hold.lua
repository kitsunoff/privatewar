-- Hardpoint uses the scoring cylinder; other hold users keep the inherited movement action.
OBJECTIVEACTION.Base = "capture"

local slots, perTick, retryDelay, mateSpace, driftDelay = 8, 4, 4, 32, 6
local mins, maxs, lift = Vector(-16, -16, 0), Vector(16, 16, 72), Vector(0, 0, 2)
local terminal = { failed = true, unreachable = true }

---@class PW.HardpointHoldState
---@field offset? integer
---@field key? string
---@field tried? table<string, boolean>
---@field next? number
---@field driftAt? number
---@field goal? PW.BotGoal
---@field cursor? integer
---@field occupied? { point: Vector, offset: integer }[]
---@field occupiedCursor? integer
---@field screen? integer
---@field screenGoal? PW.BotGoal
---@field screenTry? integer
---@field watch? Vector

---@param target PW.BotObjective
---@param botId integer
---@return integer
local function slotOf(target, botId)
    ---@type integer[]
    local ids = {}
    for id, allowed in pairs(target.eligible or {}) do
        if allowed then ids[#ids + 1] = id end
    end
    table.sort(ids)
    for index, id in ipairs(ids) do if id == botId then return index - 1 end end
    return 0
end

---@param players Player[]
---@param point Vector
---@return boolean
local function clearHull(players, point)
    local trace = util.TraceHull({ start = point + lift, endpos = point + lift, mins = mins, maxs = maxs,
        mask = MASK_PLAYERSOLID, filter = players })
    return not trace.StartSolid and not trace.AllSolid
end

---@param point Vector
---@param mates Vector[]
---@return boolean
local function nearMate(point, mates)
    for _, mate in ipairs(mates) do
        if math.abs(point.z - mate.z) <= 72 and point:Distance2D(mate) < mateSpace then return true end
    end
    return false
end

---@param target PW.BotObjective
---@param start integer
---@param offset integer
---@param radius number
---@return Vector
local function candidatePoint(target, start, offset, radius)
    local zone = assert(target.zone)
    if offset == slots * 2 then return zone.pos end
    local ring = math.max(0, (zone.radius - radius) * 0.7)
    local distance = offset >= slots and ring * 0.5 or ring
    local angle = ((start + offset) % slots) * math.pi * 2 / slots
    return zone.pos + Vector(math.cos(angle) * distance, math.sin(angle) * distance, 0)
end

---@param ctx PW.BotBrainCtx
---@param target PW.BotObjective
---@param st PW.HardpointHoldState
---@param point Vector
---@param radius number
---@param offset integer
---@param players Player[]
---@param mates Vector[]
---@param allowOccupied boolean
---@return string?, boolean
local function attempt(ctx, target, st, point, radius, offset, players, mates, allowOccupied)
    local goalApi, commander = assert(PW.BotGoal), assert(PW.BotCommander)
    local key = goalApi.PointKey(point)
    if assert(st.tried)[key] then return nil, false end
    local prior = ctx.board.goal
    if prior ~= nil and prior ~= st.goal and goalApi.Arbitrate(prior, point, radius, "objective") == "same" then
        assert(st.tried)[key] = true
        return nil, false
    end
    local accepted, status = ctx:SetGoal(point, radius, "objective")
    local actual = ctx.board.goal
    if actual == prior and actual ~= nil and actual ~= st.goal then
        if status == "unreachable" then
            assert(st.tried)[key] = true
            return nil, false
        end
        return nil, true
    end
    local projected = actual ~= nil and actual.projected or nil
    local safe = accepted and not terminal[status or ""] and projected ~= nil
        and commander.ArrivalFits(target, projected, assert(actual).radius) and clearHull(players, projected)
    local occupied = safe and nearMate(assert(projected), mates)
    if safe and (allowOccupied or not occupied) then return goalApi.PointKey(assert(projected)), false end
    if safe and occupied and not allowOccupied then
        local alternatives = assert(st.occupied)
        alternatives[#alternatives + 1] = { point = point, offset = offset }
    else
        assert(st.tried)[key] = true
    end
    if actual ~= nil and actual ~= prior then ctx:ClearGoal() end
    return nil, false
end

---@param ctx PW.BotBrainCtx
---@param st PW.HardpointHoldState
---@param point Vector
---@param offset integer
---@param key string
local function usePoint(ctx, st, point, offset, key)
    st.offset, st.key, st.next = (st.offset or 0) + offset, key, nil
    st.goal, st.cursor, st.occupied, st.occupiedCursor = ctx.board.goal, nil, nil, nil
    local tactics = PW.BotTactics
    if tactics ~= nil then tactics.Travel(ctx, point) end
end

---@param ctx PW.BotBrainCtx
---@param target PW.BotObjective
---@param st PW.HardpointHoldState
---@param point Vector
---@param radius number
---@param offset integer
---@param players Player[]
---@param mates Vector[]
---@param allowOccupied boolean
---@return boolean
local function tryPoint(ctx, target, st, point, radius, offset, players, mates, allowOccupied)
    local key, refused = attempt(ctx, target, st, point, radius, offset, players, mates, allowOccupied)
    if refused then st.next = ctx.now + retryDelay return true end
    if key ~= nil then usePoint(ctx, st, point, offset, key) return true end
    return false
end

---@param ctx PW.BotBrainCtx
---@param target PW.BotObjective
---@param st PW.HardpointHoldState
---@param point Vector?
---@param radius number
---@param offset integer
---@param players Player[]
---@param mates Vector[]
---@return string
local function consider(ctx, target, st, point, radius, offset, players, mates)
    local goalApi, commander = assert(PW.BotGoal), assert(PW.BotCommander)
    if point == nil or not commander.ArrivalFits(target, point, radius)
        or assert(st.tried)[goalApi.PointKey(point)] or not clearHull(players, point) then return "skip" end
    if nearMate(point, mates) then
        local occupied = assert(st.occupied)
        occupied[#occupied + 1] = { point = point, offset = offset }
        return "skip"
    end
    if tryPoint(ctx, target, st, point, radius, offset, players, mates, false) then return "done" end
    return "attempt"
end

---@param ctx PW.BotBrainCtx
---@param target PW.BotObjective
---@param st PW.HardpointHoldState
local function seek(ctx, target, st)
    local zone, goalApi = target.zone, PW.BotGoal
    if zone == nil or goalApi == nil or PW.BotCommander == nil then return end
    local radius = math.min(16, zone.radius * 0.125)
    local id = IsValid(ctx.bot) and ctx.bot:UserID() or 0
    local start = slotOf(target, id) + (st.offset or 0)
    local players, mates = player.GetAll(), assert(PW.BotObjectives).Facts(ctx).mates
    st.tried, st.occupied = st.tried or {}, st.occupied or {}
    local attempts = 0
    for _ = 1, perTick do
        local offset = st.cursor or 0
        if offset > slots * 2 then break end
        st.cursor = offset + 1
        local point = goalApi.Project(candidatePoint(target, start, offset, radius))
        local result = consider(ctx, target, st, point, radius, offset, players, mates)
        if result == "done" then return end
        if result == "attempt" then attempts = attempts + 1 end
        if attempts >= 2 then st.next = ctx.now + 1 return end
    end
    if (st.cursor or 0) <= slots * 2 then return end
    local index = st.occupiedCursor or 1
    local candidate = st.occupied[index]
    if candidate ~= nil and attempts == 0 then
        st.occupiedCursor = index + 1
        if tryPoint(ctx, target, st, candidate.point, radius, candidate.offset, players, mates, true) then return end
        return
    end
    if candidate ~= nil then return end
    st.tried, st.cursor, st.occupied, st.occupiedCursor, st.next = {}, nil, nil, nil, ctx.now + retryDelay
end

---@param ctx PW.BotBrainCtx
---@param st PW.HardpointHoldState
---@return PW.BotGoal?, boolean
local function ownedGoal(ctx, st)
    local goal = ctx.board.goal
    if goal == nil then return nil, false end
    if goal.priority == "objective" then return goal == st.goal and goal or nil, false end
    local rank = assert(PW.BotGoal).PriorityValue(goal.priority) or 0
    if goal.status ~= "moving" then return nil, false end
    if rank > assert(PW.BotGoal).Priorities.objective then return nil, true end
    if rank < assert(PW.BotGoal).Priorities.objective then
        ctx:ClearGoal()
        local tactics = PW.BotTactics
        if tactics ~= nil then tactics.Run(ctx, false) end
    end
    return nil, false
end

---@param ctx PW.BotBrainCtx
---@param target PW.BotObjective
---@param st PW.HardpointHoldState
---@return PW.BotTransition
local function updateHardpoint(ctx, target, st)
    ctx.lastObjective = target.id
    local goal, blocked = ownedGoal(ctx, st)
    if blocked then return assert(PW.BotBrain).Continue() end
    local commander = assert(PW.BotCommander)
    if goal ~= nil and not assert(PW.BotObjectives).ValidateGoal(ctx, target) then goal = nil end
    if goal ~= nil and goal.status == "arrived" and commander.Inside(target,
        assert(PW.BotObjectives).Facts(ctx).pos) then
        local tactics = PW.BotTactics
        if tactics ~= nil then tactics.Run(ctx, false) end
        st.driftAt = st.driftAt or ctx.now + driftDelay
        if ctx.now >= st.driftAt then
            st.offset, st.driftAt = (st.offset or 0) + 1, nil
            ctx:ClearGoal()
            goal = nil
        end
    else
        st.driftAt = nil
    end
    if goal ~= nil and terminal[goal.status] then
        local key, tried = st.key, st.tried
        if key ~= nil and tried ~= nil then tried[key] = true end
        ctx:ClearGoal()
        st.offset, goal = (st.offset or 0) + 1, nil
    elseif goal ~= nil and goal.status == "arrived" and not commander.Inside(target,
        assert(PW.BotObjectives).Facts(ctx).pos) and (st.next == nil or ctx.now >= st.next) then
        local key, tried = st.key, st.tried
        if key ~= nil and tried ~= nil then tried[key] = true end
        st.offset = (st.offset or 0) + 1
        ctx:ClearGoal()
        st.next, goal = nil, nil
    end
    if goal == nil and (st.next == nil or ctx.now >= st.next) then
        seek(ctx, target, st)
        local result = ctx.board.goal
        if result ~= nil and result == st.goal and result.status == "arrived" and not commander.Inside(target,
            assert(PW.BotObjectives).Facts(ctx).pos) then st.next = ctx.now + retryDelay end
    end
    return assert(PW.BotBrain).Continue()
end

---Look along the clearest of three outward bearings once per arrival. Never replace a recognized target.
---@param ctx PW.BotBrainCtx
---@param target PW.BotObjective
---@param st PW.HardpointHoldState
local function watch(ctx, target, st)
    if ctx.board.target ~= nil and not isvector(ctx.board.target) then return end
    if not st.watch then
        local eye = ctx.bot:EyePos() --[[@as Vector]]
        local yaw = (eye - target.pos):Angle().y --[[@as number]]
        local best = 96
        st.watch = eye
        for _, offset in ipairs({ 0, 65, -65 }) do
            local point = eye + Angle(0, yaw + offset, 0):Forward() * 600 --[[@as Vector]]
            local trace = util.TraceLine({ start = eye, endpos = point, mask = MASK_SOLID_BRUSHONLY })
            local distance = trace.Fraction * 600
            if distance > best then best, st.watch = distance, point end
        end
    end
    if st.watch:DistToSqr(ctx.bot:EyePos()) > 96 * 96 then assert(PW.BotObjectives).LookAt(ctx, st.watch) end
end

---@param ctx PW.BotBrainCtx
---@param target PW.BotObjective
---@param slot integer
---@param attemptIndex integer
---@return Vector?
local function outer(ctx, target, slot, attemptIndex)
    local zone, api = assert(target.zone), assert(PW.BotGoal)
    local angle = (slot * 3 + attemptIndex) * math.pi / 4
    local point = api.Project(zone.pos + Vector(math.cos(angle), math.sin(angle), 0) * (zone.radius + 96))
    if not point or math.abs(point.z - zone.pos.z) > 48 then return nil end
    local distance = point:Distance2D(zone.pos)
    if distance < zone.radius + 40 or distance > zone.radius + 144 then return nil end
    if nearMate(point, assert(PW.BotObjectives).Facts(ctx).mates) or not clearHull(player.GetAll(), point) then
        return nil
    end
    local height = Vector(0, 0, 48)
    local ray = util.TraceLine({ start = point + height, endpos = zone.pos + height, mask = MASK_SOLID_BRUSHONLY })
    if not ray.Hit then return point end
end

---@param ctx PW.BotBrainCtx
---@param st PW.HardpointHoldState
local function releaseWatch(ctx, st)
    if st.watch and rawequal(ctx.board.target, st.watch) then ctx:SetTarget(nil) end
    st.watch = nil
end

---@param ctx PW.BotBrainCtx
---@param target PW.BotObjective
---@param st PW.HardpointHoldState
---@param slot integer?
---@return boolean
local function screen(ctx, target, st, slot)
    -- Long trips share the same approach. Don't replace a useful path every time a distant teammate
    -- steps across the boundary, or a roster change renumbers the existing support slots.
    if slot and not st.screen and assert(PW.BotObjectives).Facts(ctx).pos:DistToSqr(target.pos) > 480 * 480 then
        return false
    end
    if slot and st.screen then slot = st.screen end
    if slot ~= st.screen then
        if ctx.board.goal and (ctx.board.goal == st.screenGoal or ctx.board.goal == st.goal) then ctx:ClearGoal() end
        releaseWatch(ctx, st)
        st.screen, st.screenTry, st.screenGoal = slot, 0, nil
        st.goal, st.next, st.driftAt = nil, nil, nil
    end
    if not slot then return false end
    local goal = ctx.board.goal
    if goal and goal == st.screenGoal then
        if goal.status == "moving" then return true end
        if goal.status == "arrived" and ctx.bot:GetPos():Distance(goal.point) < 64 then
            if PW.BotTactics then PW.BotTactics.Run(ctx, false) end
            watch(ctx, target, st)
            return true
        end
        ctx:ClearGoal()
        releaseWatch(ctx, st)
        st.screenGoal = nil
    elseif goal and goal.priority ~= "objective" and goal.status == "moving" then
        return false
    end
    local index = st.screenTry or 0
    if index >= 3 then return false end
    st.screenTry = index + 1
    local point = outer(ctx, target, slot, index)
    if point and ctx:SetGoal(point, 20, "objective") then
        local actual = ctx.board.goal
        if actual and actual.projected and actual.projected:Distance(point) <= 16 then
            st.screenGoal = actual
            if PW.BotTactics then PW.BotTactics.Travel(ctx, point) end
        else
            ctx:ClearGoal()
        end
    end
    return true
end

---@param bot Player
---@param ctx PW.BotBrainCtx
---@param target PW.BotObjective
---@param st table<string, any>
---@return PW.BotTransition
function OBJECTIVEACTION:Update(bot, ctx, target, st)
    local mode = PW.ActiveMode
    if mode ~= nil and mode.ClassName == "hardpoint" and target.zone ~= nil then
        if PW.Hardpoint and IsValid(bot) and screen(ctx, target, st, PW.Hardpoint.ScreenSlot(
            mode --[[@as PW.HardpointMode]], bot:UserID())) then return assert(PW.BotBrain).Continue() end
        return updateHardpoint(ctx, target, st --[[@as PW.HardpointHoldState]])
    end
    if self.ClassName == "hold" and mode and target.zone and target.urgency
        and PW.BotTactics and PW.BotTactics.IsSnd(mode.ClassName) then
        local result = updateHardpoint(ctx, target, st --[[@as PW.HardpointHoldState]])
        if st.goal and st.goal.status == "arrived" then watch(ctx, target, st) else releaseWatch(ctx, st) end
        return result
    end
    local base = self --[[@as PW.ObjectiveAction?]]
    while base ~= nil and base.ClassName ~= "capture" do
        base = base.BaseClass --[[@as PW.ObjectiveAction?]]
    end
    return assert(base).Update(self, bot, ctx, target, st)
end
