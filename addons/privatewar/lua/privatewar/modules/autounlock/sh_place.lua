-- Stat-based unlock levels, pure part 2 (progression rebalance step 3; 06-progression.md d.2 revision and d.4,
-- 2026-11-28): the option levels of one weapon and the core and tail placement (rule 6 of sh_rules.lua). Loaded by
-- shared.lua after sh_rules.lua; _Compute calls these at run time.

local lib = PW.AutoUnlock --[[@as PW.AutoUnlockLib]]

function lib._WeaponOptionLevels(item, w, cap, report)
    local res = lib._WeaponOptions(item, w, cap)
    report.options = report.options + #res.order
    report.noStats = report.noStats + res.noStats
    if #res.order == 0 then return nil, 0 end
    return res.levels, #res.order
end

---One category as simulation content: every weapon ranked weakest first (starters included, ties by class), with its
---non-cosmetic option count per slot.
---@param list PW.AutoUnlockWeapon[]
---@param w PW.AutoUnlockWeights
---@return PW.SimWeapon[]
local function rankedContent(list, w)
    ---@type PW.AutoUnlockFeatures
    local features = {}
    ---@type table<string, PW.AutoUnlockWeapon>
    local byClass = {}
    for _, item in ipairs(list) do
        features[item.class] = lib._WeaponFeatures(item.stats, w)
        byClass[item.class] = item
    end
    ---@type PW.SimWeapon[]
    local out = {}
    for i, class in ipairs(lib._Rank(lib._ScoreCategory(features, w))) do
        local item = byClass[class]
        ---@type integer[]
        local slots = {}
        for s, slot in ipairs(item.slots or {}) do slots[s] = #(slot.options or {}) end
        out[i] = { id = class, starter = item.starter == true, slots = slots }
    end
    return out
end

function lib._Placed(list, w, plan)
    local progression = PW.Progression --[[@as PW.ProgressionLib]]
    local model = plan.model
    ---@type table<string, PW.AutoUnlockWeapon[]>
    local byCategory = {}
    ---@type PW.AutoUnlockResult
    local result = { weapons = {}, attachments = {}, caps = {},
        report = { weapons = 0, categories = 0, options = 0, noStats = 0 } }
    local capOf = function(count) return progression._SimWeaponCap(count, model) end
    for _, item in ipairs(list) do
        local group = byCategory[item.category]
        if group == nil then
            group = {}
            byCategory[item.category] = group
            result.report.categories = result.report.categories + 1
        end
        group[#group + 1] = item
        result.report.weapons = result.report.weapons + 1
        local levels, count = lib._WeaponOptionLevels(item, w, capOf, result.report)
        result.attachments[item.class] = levels
        result.caps[item.class] = capOf(count)
    end
    ---@type PW.SimContent
    local content = { categories = {}, extras = plan.extras or {} }
    for category, group in pairs(byCategory) do content.categories[category] = rankedContent(group, w) end
    local placement = progression.SimulatePlan(model, content)
    result.weapons = placement.weapons
    result.coreLevels = placement.coreLevels
    result.content = content
    return result
end
