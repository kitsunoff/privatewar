-- An ordinary held-use input; the mode alone validates progress and decides the outcome.
-- A plant approach may first walk a via-point lane (PW.BotObjectives.LaneStep; changes/planned/snd-bot-behaviour.md
-- step 3d): the lane is drawn once per visit from the route seed of the round, and its goal lies outside the site
-- zone, so the zone check of the goal applies only to the direct leg.

---The via point of this visit's lane while its leg runs (plant only), else nil.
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
        local goalLib, nav = PW.BotGoal, PW.BotNav
        local project = goalLib ~= nil and goalLib.Project or nil
        local via = nil
        if project ~= nil and nav ~= nil and IsValid(ctx.bot) then
            via = lib.PickVia(lib.ViaCandidates(pos, target.pos, project), nav.RoundSeed(), ctx.bot:UserID())
        end
        lane = { via = via, last = via, deadline = ctx.now + (lib.LaneConfig.timeout or 40) }
        st.lane = lane
    end
    local goal = ctx.board.goal
    local status = (goal ~= nil and lane.via ~= nil and goal.point:Distance(lane.via) <= 32) and goal.status or nil
    return lib.LaneStep(lane, pos, status, ctx.now)
end

---@param _ Player
---@param ctx PW.BotBrainCtx
---@param target PW.BotObjective
---@param st table?
---@return PW.BotTransition
function OBJECTIVEACTION:Update(_, ctx, target, st)
    local lib, brain, commander = assert(PW.BotObjectives), assert(PW.BotBrain), PW.BotCommander
    local intent = ctx:Intent()
    intent.buttons = bit.band(intent.buttons or 0, bit.bnot(IN_USE))
    if commander == nil or not IsValid(ctx.bot) or not ctx.bot:Alive() then
        return brain.Done("interaction unavailable")
    end
    local pos = lib.Facts(ctx).pos
    local via = (st ~= nil and not commander.Inside(target, pos)) and viaLeg(ctx, target, st, pos) or nil
    if via ~= nil then
        ctx:SetGoal(via, 64, "objective")
        return brain.Continue()
    end
    local goal = ctx.board.goal
    local lane = st ~= nil and st.lane --[[@as PW.BotLane?]] or nil
    local last = lane ~= nil and lane.last or nil
    if goal ~= nil and last ~= nil and goal.point:Distance(last) <= 32 then goal = nil end -- the finished via leg
    if goal ~= nil and not lib.ValidateGoal(ctx, target) then
        return brain.Done("projected outside interaction zone")
    end
    if not commander.Inside(target, pos) then
        ctx:SetGoal(target.pos, math.min(target.radius * 0.25, 16), "objective")
        lib.ValidateGoal(ctx, target)
        return brain.Continue()
    end
    ctx:ClearGoal()
    lib.LookAt(ctx, target.pos + Vector(0, 0, 16))
    intent.sprint, intent.drive = false, nil
    intent.buttons = bit.bor(intent.buttons or 0, IN_USE)
    return brain.Continue()
end
