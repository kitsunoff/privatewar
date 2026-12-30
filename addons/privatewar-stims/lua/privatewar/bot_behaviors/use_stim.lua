BEHAVIOR.Interval = 0.5
BEHAVIOR.MinRun = 0.3
BEHAVIOR.Cooldown = 6

---@param ctx PW.BotBrainCtx
---@return PW.BotRank
function BEHAVIOR:Rank(_, ctx)
    local tactics, stims = PW.BotTactics, PW.Stims
    if tactics == nil or stims == nil then return false end
    return stims._StimWanted(tactics.FactsOf(ctx), tactics.Visible(ctx) ~= nil) and "survival" or false
end

---@return number
function BEHAVIOR:Weight()
    return 1
end

---@param ctx PW.BotBrainCtx
---@return PW.BotTransition
function BEHAVIOR:Update(_, ctx)
    local tactics, stims = PW.BotTactics, PW.Stims
    if tactics ~= nil and stims ~= nil then
        local _, pick = stims._StimWanted(tactics.FactsOf(ctx), tactics.Visible(ctx) ~= nil)
        if pick ~= nil and tactics.UseEquipment(ctx, "tactical", pick) then return PW.BotBrain.Done("stim used") end
    end
    return PW.BotBrain.Done("no stim")
end
