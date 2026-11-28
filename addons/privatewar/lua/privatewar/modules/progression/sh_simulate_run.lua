-- Progression, pure pacing simulation part 3: PW.Progression.Simulate, the content description built from plain
-- registry data and the text table of the dev command (sv_pacing.lua). Loaded by shared.lua after
-- sh_simulate_plan.lua.

local lib = PW.Progression --[[@as PW.ProgressionLib]]

---@param content PW.SimContent
---@param id string?
---@return PW.SimWeapon?
local function findWeapon(content, id)
    if id == nil then return nil end
    for _, list in pairs(content.categories) do
        for _, weapon in ipairs(list) do
            if weapon.id == id then return weapon end
        end
    end
    return nil
end

---@param plan PW.SimPlan
---@param level integer
---@param result PW.SimResult
local function countOpen(plan, level, result)
    for id, at in pairs(plan.weapons) do
        result.weapons.total = result.weapons.total + 1
        if at <= level then
            result.weapons.open = result.weapons.open + 1
            result.openWeapons[#result.openWeapons + 1] = id
        end
    end
    table.sort(result.openWeapons)
    for kind, levels in pairs(plan.extras) do
        local count = { open = 0, total = #levels }
        for _, at in ipairs(levels) do
            if at <= level then count.open = count.open + 1 end
        end
        result.extras[kind] = count
    end
end

---@param options PW.SimOptionPlan?
---@param weaponLevel integer
---@param result PW.SimResult
local function countOptions(options, weaponLevel, result)
    if options == nil then return end
    result.weaponCap = options.cap
    for i, at in ipairs(options.levels) do
        local slot = options.slots[i] or 1
        result.options.total = result.options.total + 1
        result.slotsOpen[slot] = result.slotsOpen[slot] or 0
        if at <= weaponLevel then
            result.options.open = result.options.open + 1
            result.slotsOpen[slot] = result.slotsOpen[slot] + 1
        end
    end
end

function lib.Simulate(model, opts)
    local defaults = lib.SimDefaults
    local matches = math.max(0, opts.matches or 0)
    local xpPerMatch = opts.xpPerMatch or defaults.xpPerMatch
    local plan = lib.SimulatePlan(model, opts.content)
    local weapon = findWeapon(opts.content, opts.weapon)
    local options = weapon ~= nil and lib.SimulateOptions(model, weapon) or nil
    local level, weaponLevel = 1, 1
    if model.kind == "rebalance" then
        level = lib._SimLevelOfCosts(matches * xpPerMatch, lib._SimXpCosts(plan.steps, xpPerMatch))
        if options ~= nil then weaponLevel = lib._SimLevelOfCosts(matches, options.steps) end
    else
        local account, weaponCosts = lib._SimCurrentCosts(model)
        level = lib._SimLevelOfCosts(matches * xpPerMatch, account)
        if options ~= nil then
            weaponLevel = lib._SimLevelOfCosts(matches * (opts.weaponXpPerMatch or defaults.weaponXpPerMatch),
                weaponCosts)
        end
    end
    ---@type PW.SimResult
    local result = {
        kind = model.kind, matches = matches, level = level, maxLevel = model.maxLevel, coreLevels = plan.coreLevels,
        weaponLevel = weaponLevel, weaponCap = 1, weapons = { open = 0, total = 0 }, openWeapons = {}, extras = {},
        options = { open = 0, total = 0 }, slotsOpen = {}
    }
    countOpen(plan, level, result)
    countOptions(options, weaponLevel, result)
    return result
end

local skipKinds = { melee = true, throwable = true, other = true }

---@param entity table<string, any>
---@return integer|false
local function levelOf(entity)
    return PW.Unlocks._Spec(entity.Unlock).level
end

---@param class string
---@param level integer
---@param slots integer[][] current weapon levels of the options, per slot
---@param starter boolean
---@return PW.SimWeapon
local function simWeapon(class, level, slots, starter)
    ---@type integer[], integer[]
    local counts, optionLevels = {}, {}
    for slot, levels in ipairs(slots) do
        counts[slot] = #levels
        for _, value in ipairs(levels) do optionLevels[#optionLevels + 1] = value end
    end
    return { id = class, starter = starter, level = level, slots = counts, optionLevels = optionLevels }
end

function lib._SimContentOf(weapons, extras, slotsOf, starters)
    ---@type PW.SimContent
    local content = { categories = {}, extras = extras }
    for _, entity in ipairs(weapons) do
        local category, kind, level = entity.Category, entity.Kind, levelOf(entity)
        if isstring(category) and not skipKinds[kind or ""] and level ~= false then
            local list = content.categories[category] or {}
            content.categories[category] = list
            local class = entity.ClassName
            list[#list + 1] = simWeapon(class, level --[[@as integer]], slotsOf(class), starters[class] == true)
        end
    end
    for _, list in pairs(content.categories) do
        table.sort(list, function(a, b)
            if a.level ~= b.level then return (a.level or 0) < (b.level or 0) end
            return a.id < b.id
        end)
    end
    return content
end

---@param count PW.SimCount?
---@return string
local function pair(count)
    if count == nil then return "-" end
    return string.format("%d/%d", count.open, count.total)
end

---@param r PW.SimResult
---@return string
local function row(r)
    return string.format("%5d  %-9s  %4d  %3d/%-3d  %-9s  %-7s  %-7s  %-7s  %-7s", r.matches, r.kind, r.level,
        r.weaponLevel, r.weaponCap, pair(r.weapons), pair(r.extras.perks), pair(r.extras.streaks),
        pair(r.extras.equipment), pair(r.options))
end

function lib._SimTable(content, opts)
    local current, rebalance = lib.SimModels.current, lib.SimModels.rebalance
    local plan = lib.SimulatePlan(rebalance, content)
    ---@type string[]
    local lines = {
        string.format("simulation: %d XP/match, %d weapon XP/match (current), weapon %s, rebalance core %d levels",
            opts.xpPerMatch, opts.weaponXpPerMatch, opts.weapon or "-", plan.coreLevels or 0),
        "    N  model      lvl  wpn lvl  weapons    perks    streaks  equip    options"
    }
    for _, matches in ipairs(opts.points) do
        for _, model in ipairs({ current, rebalance }) do
            lines[#lines + 1] = row(lib.Simulate(model, { matches = matches, xpPerMatch = opts.xpPerMatch,
                weaponXpPerMatch = opts.weaponXpPerMatch, content = content, weapon = opts.weapon }))
        end
    end
    return lines
end
