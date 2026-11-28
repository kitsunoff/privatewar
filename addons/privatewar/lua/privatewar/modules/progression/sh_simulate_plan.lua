-- Progression, pure pacing simulation part 2: the placement of unlocks in both models and PW.Progression.Simulate
-- (sh_simulate.lua holds the curves). Loaded by shared.lua after sh_simulate.lua.
--
-- Rebalance placement (06-progression.md d.2 revision and d.4, 2026-11-28):
--   1. Per category (weakest first): K = perCategory weapons form the core. The starters count toward K; the other
--      places go evenly across the ranking of the remaining weapons (the weakest, the strongest, the rest evenly
--      between); a category with K or fewer weapons is all core. Starters open at level 1, then the weakest core
--      weapons until 1-2 per category are open.
--   2. Extras (perks, streaks, equipment) are always core; an item open now (level <= 1) stays open.
--   3. The placed core items are interleaved round-robin over the groups (categories by name, then the extra kinds by
--      name) and spread evenly over levels 2..core with at most perLevel per level; the core length is
--      max(minCoreLevels, 1 + ceil(placed / perLevel)). Tail weapons are interleaved the same way over
--      core+1..maxLevel; no level exceeds maxLevel. The runtime placement of autounlock is this function (step 3).
--   4. Options: the autounlock cross-slot spread itself (PW.AutoUnlock._OptionOrder and _OptionLevels, so the
--      simulation and the runtime cannot drift): round-robin across slots (option 1 of every slot, then option 2,
--      ...), one per level from the starter level (2) to fastUntil, then evenly up to the cap; weapon cap = option
--      count bounded 10..40; more options than levels 2..cap share levels evenly.

local lib = PW.Progression --[[@as PW.ProgressionLib]]

function lib._SimPickEven(n, k)
    ---@type integer[]
    local picks = {}
    if n <= k then
        for i = 1, n do picks[i] = i end
        return picks
    end
    if k <= 1 then return { n } end
    for j = 1, k do picks[j] = lib._SimRound(1 + (n - 1) * (j - 1) / (k - 1)) end
    return picks
end

function lib._SimSpreadEven(count, first, last)
    ---@type integer[]
    local levels = {}
    local span = math.max(1, last - first + 1)
    for i = 1, count do levels[i] = first + math.floor((i - 1) * span / count) end
    return levels
end

---@param groups table<string, any[]>
---@return any[]
local function interleave(groups)
    ---@type string[]
    local names = {}
    for name in pairs(groups) do names[#names + 1] = name end
    table.sort(names)
    ---@type any[]
    local out = {}
    local index, added = 1, true
    while added do
        added = false
        for _, name in ipairs(names) do
            local item = groups[name][index]
            if item ~= nil then
                out[#out + 1] = item
                added = true
            end
        end
        index = index + 1
    end
    return out
end

function lib._SimCoreSet(list, k)
    ---@type table<integer, boolean>
    local core = {}
    ---@type integer[]
    local rest = {}
    local starters = 0
    for i, weapon in ipairs(list) do
        if weapon.starter then
            core[i] = true
            starters = starters + 1
        else
            rest[#rest + 1] = i
        end
    end
    if k - starters > 0 then
        for _, j in ipairs(lib._SimPickEven(#rest, k - starters)) do core[rest[j]] = true end
    end
    return core
end

---Core, start-open and tail weapons of one category (rebalance rule 1).
---@param list PW.SimWeapon[]
---@param model PW.SimModel
---@param plan PW.SimPlan
---@return PW.SimWeapon[] placed, PW.SimWeapon[] tail
local function splitCategory(list, model, plan)
    local core = lib._SimCoreSet(list, model.perCategory or 5)
    local open = lib._SimOpenCount(#list, model)
    for i, weapon in ipairs(list) do
        if weapon.starter then
            core[i] = true
            plan.weapons[weapon.id] = 1
            open = open - 1
        end
    end
    ---@type PW.SimWeapon[], PW.SimWeapon[]
    local placed, tail = {}, {}
    for i, weapon in ipairs(list) do
        plan.inCore[weapon.id] = core[i] == true
        if core[i] and not weapon.starter then
            if open > 0 then
                plan.weapons[weapon.id] = 1
                open = open - 1
            else
                placed[#placed + 1] = weapon
            end
        elseif not core[i] then
            tail[#tail + 1] = weapon
        end
    end
    return placed, tail
end

---@param model PW.SimModel
---@param content PW.SimContent
---@return PW.SimPlan
local function rebalancePlan(model, content)
    ---@type PW.SimPlan
    local plan = { steps = {}, weapons = {}, inCore = {}, extras = {} }
    ---@type table<string, any[]>, table<string, any[]>
    local coreGroups, tailGroups = {}, {}
    for category, list in pairs(content.categories) do
        coreGroups["w:" .. category], tailGroups[category] = splitCategory(list, model, plan)
    end
    for kind, levels in pairs(content.extras) do
        ---@type { kind: string, index: integer }[]
        local group = {}
        plan.extras[kind] = {}
        for i, level in ipairs(levels) do
            if level <= 1 then plan.extras[kind][i] = 1 else group[#group + 1] = { kind = kind, index = i } end
        end
        coreGroups["x:" .. kind] = group
    end
    local placed, tail = interleave(coreGroups), interleave(tailGroups)
    local perLevel = math.max(1, model.perLevel or 1)
    local coreLevels = math.max(model.minCoreLevels or 96, 1 + math.ceil(#placed / perLevel))
    local top = math.max(1, model.maxLevel)
    for i, spread in ipairs(lib._SimSpreadEven(#placed, 2, coreLevels)) do
        local item, level = placed[i], math.min(spread, top)
        if item.kind ~= nil then plan.extras[item.kind][item.index] = level else plan.weapons[item.id] = level end
    end
    for i, level in ipairs(lib._SimSpreadEven(#tail, coreLevels + 1, math.max(top, coreLevels + 1))) do
        plan.weapons[tail[i].id] = math.min(level, top)
    end
    plan.coreLevels = coreLevels
    plan.steps = lib._SimAccountSteps(coreLevels, model)
    return plan
end

function lib._SimCurrentCosts(model)
    ---@type number[], number[]
    local account, weapon = {}, {}
    for level = 1, model.maxLevel - 1 do account[level] = lib._XpToNext(level, model.xpBase, model.xpExp) end
    for level = 1, (model.maxWeaponLevel or 30) - 1 do
        weapon[level] = lib._XpToNext(level, model.weaponBase, model.weaponExp)
    end
    return account, weapon
end

---@param model PW.SimModel
---@param content PW.SimContent
---@return PW.SimPlan
local function currentPlan(model, content)
    ---@type PW.SimPlan
    local plan = { steps = {}, weapons = {}, inCore = {}, extras = {} }
    for _, list in pairs(content.categories) do
        ---@type PW.SimWeapon[]
        local ranked = {}
        local starters = 0
        for _, weapon in ipairs(list) do
            if weapon.level ~= nil then
                plan.weapons[weapon.id] = math.max(1, weapon.level)
            elseif weapon.starter then
                plan.weapons[weapon.id] = 1
                starters = starters + 1
            else
                ranked[#ranked + 1] = weapon
            end
        end
        local open = math.max(0, lib._SimOpenCount(#list, model) - starters)
        for i, level in ipairs(lib._SimSpreadOld(#ranked, open, model.maxLevel)) do
            plan.weapons[ranked[i].id] = level
        end
    end
    for kind, levels in pairs(content.extras) do
        plan.extras[kind] = {}
        for i, level in ipairs(levels) do plan.extras[kind][i] = math.max(1, level) end
    end
    return plan
end

function lib.SimulatePlan(model, content)
    if model.kind == "rebalance" then return rebalancePlan(model, content) end
    return currentPlan(model, content)
end

---The options of a simulated weapon as autounlock order input: slot by slot, option i with gain i (the simulation
---knows counts, not stats).
---@param weapon PW.SimWeapon
---@return PW.AutoUnlockOrderSlot[]
local function orderSlots(weapon)
    ---@type PW.AutoUnlockOrderSlot[]
    local slots = {}
    for slot, count in ipairs(weapon.slots or {}) do
        ---@type { id: string, gain: number }[]
        local ranked = {}
        for i = 1, count do ranked[i] = { id = string.format("%d_%03d", slot, i), gain = i } end
        slots[slot] = { ranked = ranked, plain = {} }
    end
    return slots
end

---@param model PW.SimModel
---@param weapon PW.SimWeapon
---@return PW.SimOptionPlan
local function currentOptions(model, weapon)
    local cap = model.maxWeaponLevel or 30
    ---@type PW.SimOptionPlan
    local out = { cap = cap, steps = {}, levels = {}, slots = {} }
    for slot, count in ipairs(weapon.slots or {}) do
        for _, level in ipairs(lib._SimSpreadOld(count, 0, cap)) do
            out.levels[#out.levels + 1] = level
            out.slots[#out.slots + 1] = slot
        end
    end
    if weapon.optionLevels ~= nil then
        for i, level in ipairs(weapon.optionLevels) do out.levels[i] = math.max(1, level) end
    end
    return out
end

function lib.SimulateOptions(model, weapon)
    if model.kind ~= "rebalance" then return currentOptions(model, weapon) end
    local autounlock = PW.AutoUnlock --[[@as PW.AutoUnlockLib]]
    local order = autounlock._OptionOrder(orderSlots(weapon))
    ---@type integer[]
    local slots = {}
    for i, item in ipairs(order) do slots[i] = item.slot end
    local cap = lib._SimWeaponCap(#order, model)
    local levels = autounlock._OptionLevels(#order, cap, model.starterLevel or 2, model.fastUntil or 10)
    return { cap = cap, steps = lib._SimWeaponSteps(cap, model), levels = levels, slots = slots }
end
