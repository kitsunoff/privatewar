local lib = assert(PW.Passes)
lib.MaxXP = 2 ^ 24 - 1
lib.MaxPassId = 32
lib.MaxTiers = 64

function lib._ValidId(id)
    return type(id) == "string" and #id <= lib.MaxPassId and id:match("^[%l%d_]+$") ~= nil
end

function lib._RewardXPFits(xp)
    local progression = PW.Progression
    return xp == nil or progression == nil or xp <= math.floor(progression.MaxDeltaXP / progression.MaxXPScale)
end

function lib._ChallengeRewardsFit(ch, template)
    for _, tier in ipairs(template.tiers) do
        if not lib._RewardXPFits(ch._ResolveChallengeReward(template, tier).xp) then return false end
    end
    return true
end

---@param value any
---@param maximum integer
---@return integer?
local function count(value, maximum)
    if type(value) ~= "number" or not (value >= 0 and value <= maximum) or value % 1 ~= 0 then return nil end
    return value
end

---@param id string
---@param value any
---@param knownKind fun(kind: string): boolean
---@return PW.PassTier?, string?
local function tier(id, value, knownKind)
    if type(value) ~= "table" then return nil end
    local raw = value --[[@as table<string, any>]]
    local key, xp, reward = raw.id, count(raw.xp, lib.MaxXP), raw.reward --[[@as PW.ChallengeReward]]
    if type(key) ~= "string" or #key + #id + 6 > 64 or key:match("^[%l%d_%-]+$") == nil
        or xp == nil or xp == 0 or type(reward) ~= "table" then return nil end
    local challenges = PW.Challenges
    if challenges == nil or not challenges._ValidWireReward(reward)
        or (reward.duplicateCurrency ~= nil and count(reward.duplicateCurrency, 2 ^ 20 - 1) == nil) then return nil end
    if not lib._RewardXPFits(reward.xp) then return nil, "tier reward XP exceeds the progression delta budget" end
    for _, item in ipairs(reward.items or {}) do
        if item.kind == "passes" then return nil, "another pass cannot be a tier reward" end
        if not knownKind(item.kind) then return nil end
    end
    ---@type PW.PassMilestoneModel?
    local model
    local candidate = raw.milestoneModel
    if candidate ~= nil then
        if type(candidate) ~= "table" then return nil, "invalid milestone model" end
        local fields = candidate --[[@as table<string, any>]]
        local modelId, name = fields.id, fields.name
        if type(modelId) ~= "string" or not lib._ValidId(modelId) or not knownKind("models")
            or type(name) ~= "string" or name == "" or #name > 64 or name:find("%c") then
            return nil, "invalid milestone model"
        end
        model = { id = modelId, name = name }
    end
    return { id = key, xp = xp, reward = reward, milestoneModel = model }
end

---@param raw any
---@return table<string, boolean>?
local function challengeIds(raw)
    if raw == nil then return {} end
    local challenges = assert(PW.Challenges)
    local size = challenges._ArrayLength(raw)
    if size == nil or size > 256 then return nil end
    ---@type table<string, boolean>
    local ids = {}
    for _, id in ipairs(raw --[[@as any[] ]]) do
        if not challenges._ValidInstanceId(id) or ids[id] then return nil end
        ids[id] = true
    end
    return ids
end

function lib._Compile(id, raw, knownKind)
    if not lib._ValidId(id) or type(raw) ~= "table" then return nil, "invalid id or definition" end
    local def = raw --[[@as table<string, any>]]
    local name, description, icon, order = def.Name, def.Description, def.Icon, def.Order or 0
    if type(name) ~= "string" or name == "" or type(description) ~= "string" or description == ""
        or (icon ~= nil and type(icon) ~= "string") or type(order) ~= "number"
        or order ~= order or math.abs(order) == math.huge then
        return nil, "invalid presentation"
    end
    local price = count(def.Price, 2 ^ 31 - 1)
    local challenges = PW.Challenges
    if challenges == nil or price == nil then return nil, "invalid price or missing challenge rules" end
    local size = challenges._ArrayLength(def.Tiers)
    if size == nil or size < 1 or size > lib.MaxTiers then return nil, "invalid tier count" end
    ---@type PW.PassTier[]
    local tiers = {}
    ---@type table<string, boolean>, table<string, boolean>
    local seen, models = {}, {}
    ---@type integer
    local total = 0
    for _, config in ipairs(def.Tiers --[[@as any[] ]]) do
        local entry, tierError = tier(id, config, knownKind)
        if entry == nil then return nil, tierError or "invalid tier" end
        if seen[entry.id] or total + entry.xp > lib.MaxXP then return nil, "invalid tier" end
        local model = entry.milestoneModel
        if model ~= nil then
            if models[model.id] then return nil, "duplicate milestone model" end
            models[model.id] = true
        end
        total = total + entry.xp
        seen[entry.id] = true
        tiers[#tiers + 1] = entry
    end
    local pool, perWeek = challengeIds(def.Challenges), count(def.ChallengesPerWeek or 4, 12)
    if pool == nil or perWeek == nil or perWeek < 1 then return nil, "invalid challenge pool" end
    ---@type PW.Pass
    local compiled = {
        id = id, name = name, description = description, icon = icon --[[@as string?]],
        order = order, price = price, tiers = tiers, challenges = pool, count = perWeek,
        hasMilestoneModels = next(models) ~= nil, total = total --[[@as integer]]
    }
    return compiled
end

function lib._ChallengeXP(pass, current, bonus)
    return math.max(current, math.min(pass.total, current + bonus))
end

function lib._TierRows(pass, xp, claimed)
    ---@type PW.PassTierView[]
    local rows = {}
    local before = 0
    for i, entry in ipairs(pass.tiers) do
        rows[i] = { tier = entry, into = math.Clamp(xp - before, 0, entry.xp),
            claimed = claimed("pass:" .. pass.id .. ":" .. entry.id) }
        before = before + entry.xp
    end
    return rows
end

function lib._ActivePass(defs, xp, choice, owned)
    ---@type PW.Pass?, integer?
    local first, slot
    for i, pass in ipairs(defs) do
        if (xp[pass.id] or 0) >= pass.total or not owned(pass.id) then continue end
        if pass.id == choice then return pass, i end
        if first == nil then first, slot = pass, i end
    end
    return first, slot
end

function lib._NextActivePass(defs, xp, slot, updated, owned)
    for advance = 1, #defs - 1 do
        local index = (slot + advance - 1) % #defs + 1
        local pass = defs[index]
        local current = (updated ~= nil and updated[pass.id]) or xp[pass.id] or 0
        if current < pass.total and owned(pass.id) then return pass, index end
    end
    return nil, nil
end

function lib._RouteXP(defs, xp, amount, choice, owned)
    ---@type table<string, integer>
    local result = {}
    if not (amount >= 1 and amount < math.huge) then return result, choice end
    local pass, slot = lib._ActivePass(defs, xp, choice, owned)
    local left = math.floor(amount)
    while pass ~= nil and slot ~= nil and left > 0 do
        local current = xp[pass.id] or 0
        local added = math.min(left, pass.total - current)
        left, result[pass.id] = left - added, current + added
        if current + added < pass.total then break end
        -- Exact completion still chooses a successor even with no XP left to book.
        pass, slot = lib._NextActivePass(defs, xp, slot, result, owned)
        choice = pass ~= nil and pass.id or nil
    end
    return result, choice
end
