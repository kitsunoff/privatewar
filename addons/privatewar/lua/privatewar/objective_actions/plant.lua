-- An ordinary held-use input; the mode alone validates progress and decides the outcome.
-- A plant approach may first walk a via-point lane (PW.BotObjectives.LaneStep; changes/planned/snd-bot-behaviour.md
-- step 3d): the lane is drawn once per bot, round and objective from the route seed of the round (PW.BotObjectives
-- .RememberLane: an interrupted visit resumes the same lane, a finished lane stays finished), and its goal lies
-- outside the site zone, so the zone check of the goal applies only to the direct leg.

---A new lane from pos: a via point by the route seed and the bot id, or the direct path.
---@param ctx PW.BotBrainCtx
---@param target PW.BotObjective
---@param pos Vector
---@param seed integer?
---@return PW.BotLane
local function drawLane(ctx, target, pos, seed)
    local lib = assert(PW.BotObjectives)
    local goalLib = PW.BotGoal
    local project = goalLib ~= nil and goalLib.Project or nil
    local via = nil
    if project ~= nil and seed ~= nil and IsValid(ctx.bot) then
        via = lib.PickVia(lib.ViaCandidates(pos, target.pos, project), seed, ctx.bot:UserID())
    end
    return { via = via, last = via, deadline = ctx.now + (lib.LaneConfig.timeout or 40) }
end

---The via point of this round's lane while its leg runs (plant only), else nil.
---@param ctx PW.BotBrainCtx
---@param target PW.BotObjective
---@param st table
---@param pos Vector
---@return Vector?
local function viaLeg(ctx, target, st, pos)
    local lib = assert(PW.BotObjectives)
    if target.action ~= "plant" then return nil end
    local lane = st.lane --[[@as PW.BotLane?]]
    if lane == nil then
        local nav = PW.BotNav
        local seed = nav ~= nil and nav.RoundSeed() or nil
        if seed ~= nil and IsValid(ctx.bot) then
            lane = lib.RememberLane(lib._Lanes, ctx.bot:UserID(), lib.LaneKey(seed, target),
                function() return drawLane(ctx, target, pos, seed) end)
        else
            lane = drawLane(ctx, target, pos, nil)
        end
        st.lane = lane
    end
    local goal = ctx.board.goal
    local status = (goal ~= nil and lane.via ~= nil and goal.point:Distance(lane.via) <= 32) and goal.status or nil
    return lib.LaneStep(lane, pos, status, ctx.now)
end

---One direct leg and at most four short offsets per visit. Never redraw a moving goal.
---@param ctx PW.BotBrainCtx
---@param target PW.BotObjective
---@param st table<string, any>
---@return PW.BotTransition
local function approach(ctx, target, st)
    local lib, brain = assert(PW.BotObjectives), assert(PW.BotBrain)
    local goal = ctx.board.goal
    if goal and goal == st.approach then
        if goal.status == "moving" then return brain.Continue() end
        ctx:ClearGoal()
    end
    local index = tonumber(st.attempt) or 0
    if index > 4 then
        st.exhausted = st.exhausted or ctx.now
        if ctx.now - st.exhausted >= 3 then return brain.Done("interaction approaches exhausted") end
        return brain.Continue()
    end
    local point, radius = target.pos, math.min(target.radius * 0.25, 16)
    if index > 0 then
        local angle = ((ctx.bot --[[@as Player]]):UserID() + index) * math.pi * 0.5
        local distance = math.min(64, (target.zone and target.zone.radius or target.radius) * 0.6)
        point = point + Vector(math.cos(angle), math.sin(angle), 0) * distance
        radius = math.min(radius, distance * 0.4)
    end
    st.attempt = index + 1
    local accepted = ctx:SetGoal(point, radius, "objective")
    if accepted and lib.ValidateGoal(ctx, target) then st.approach = ctx.board.goal end
    return brain.Continue()
end

---@param _ Player
---@param ctx PW.BotBrainCtx
---@param target PW.BotObjective
---@param st table<string, any>?
---@return PW.BotTransition
function OBJECTIVEACTION:Update(_, ctx, target, st)
    local lib, brain, commander = assert(PW.BotObjectives), assert(PW.BotBrain), PW.BotCommander
    local intent = ctx:Intent()
    intent.buttons = bit.band(intent.buttons or 0, bit.bnot(IN_USE))
    if commander == nil or not IsValid(ctx.bot) or not ctx.bot:Alive() then
        return brain.Done("interaction unavailable")
    end
    local pos = lib.Facts(ctx).pos
    local inside = commander.Inside(target, pos)
    local snd = PW.SND
    local ready = inside
    if target.zone and snd and snd.CanApproachUse and (inside or target.action == "defuse") then
        ready = snd.CanApproachUse(ctx.bot, target)
    end
    local via = (st ~= nil and not inside and not st.attempt) and viaLeg(ctx, target, st, pos) or nil
    if via ~= nil then
        ctx:SetGoal(via, 64, "objective")
        return brain.Continue()
    end
    local goal = ctx.board.goal
    local last = st and st.lane and st.lane.last
    if goal and not (last and goal.point:Distance(last) <= 32) and not lib.ValidateGoal(ctx, target) then
        return brain.Done("projected outside interaction zone")
    end
    if not ready then return approach(ctx, target, st or {}) end
    if st then st.attempt, st.approach, st.exhausted = nil, nil, nil end
    ctx:ClearGoal()
    lib.LookAt(ctx, target.pos + Vector(0, 0, 16))
    intent.sprint, intent.drive = false, nil
    intent.buttons = bit.bor(intent.buttons or 0, IN_USE)
    return brain.Continue()
end
