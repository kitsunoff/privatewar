---Receipt state chooses the initial preview; XP alone determines the progress bar.
---@param rows PW.PassTierView[]
---@param id? string
local function indices(rows, id)
    local selected, unclaimed, nextTier = nil --[[@as integer?]], nil --[[@as integer?]], nil --[[@as integer?]]
    for i, row in ipairs(rows) do
        if row.tier.id == id then selected = i end
        if not row.claimed then unclaimed = unclaimed or i end
        if row.into < row.tier.xp then nextTier = nextTier or i end
    end
    return selected or (nextTier and unclaimed) or (#rows > 0 and #rows or nil), nextTier
end

---@param reward PW.ChallengeReward
---@param resolve PW.UIPassResolve
---@param milestone? PW.PassMilestoneModel
local function rewardVisuals(reward, resolve, milestone)
    ---@type PW.UIPassVisual[], integer, integer
    local visuals, models, art = {}, 0, 0
    for _, item in ipairs(reward.items or {}) do
        local preview, name = resolve(item)
        local model = preview ~= nil and preview.type == "model"
        local kind = item.kind == "models" and "Operator" or (item.kind == "cards" and "Calling card" or item.kind)
        local visual = { name = name, kind = kind, preview = preview or {
            type = "material", path = "icon16/award_star_silver_1.png" } }
        table.insert(visuals, model and models + 1 or (preview and models + art + 1 or #visuals + 1), visual)
        if model then models = models + 1 elseif preview then art = art + 1 end
    end
    if #visuals == 0 then
        local xp = (reward.xp or 0) > 0
        visuals[1] = { name = xp and string.format("%d XP", reward.xp) or string.format("%d CR", reward.currency or 0),
            kind = xp and "Account XP" or "Currency", preview = { type = "material",
                path = xp and "icon16/star.png" or "icon16/coins.png" } }
    end
    if milestone ~= nil then
        local preview = resolve({ kind = "models", id = milestone.id })
        visuals[#visuals + 1] = { name = milestone.name, kind = "Operator",
            preview = preview or { type = "material", path = "icon16/user.png" } }
    end
    return visuals
end

---@param available boolean
---@param earned boolean
---@param reached boolean
---@param owned boolean
local function milestoneStatus(available, earned, reached, owned)
    if not available then return "UNAVAILABLE LOCALLY" end
    if earned then return "OWNED" end
    return reached and owned and "TIER REACHED · REQUIRES HOST CONTENT" or "LOCKED"
end

---@type fun(w: number, h: number, aspect: number): number, number
local fit = function(w, h, aspect)
    local width = math.max(0, math.min(w, h * aspect))
    return width, width / aspect
end

assert(PW.UI).PassTrack = { Indices = indices, Visuals = rewardVisuals, Fit = fit, MilestoneStatus = milestoneStatus }
