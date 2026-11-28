-- Progression, pure part 1 (T-4.9; 06-progression.md d.4 rewritten 2026-11-28; record
-- changes/planned/progression-rebalance.md step 3): the level curves and the settings that tune them. Plain numbers in,
-- plain numbers out; the live settings and the content-driven core are read by thin wrappers. Loaded by shared.lua.
--
-- Account levels (one counter 1..maxLevel, default 500): a content-driven core whose matches per level m(L) rise
-- smoothly from 0.5 to 2 and always sum to about 120 matches, then a flat tail of 1.5 matches per level. Weapon
-- levels: a per-weapon cap (the option count bounded 10..maxWeaponLevel) and a front-loaded track of about 20 matches.
-- Costs are match-equivalents times matchXp (account) or weaponMatchXp (weapon). The math is the simulation's rebalance
-- model (sh_simulate.lua: _SimAccountSteps, _SimWeaponSteps, _SimXpCosts, _SimLevelOfCosts), so the runtime and the
-- simulation cannot drift. The core length and the weapon caps come from the autounlock placement (_SetCore).
--
-- The pre-rebalance curve (floor(base * L ^ exponent), caps 55 and 30) stays as the legacy curve: a save written before
-- the rebalance (no floor field) keeps the levels it had under it as a floor (sh_storage.lua), so no level is lost.
-- Both layers start at level 1 with 0 XP; at the maximum level the bar is full and the XP keeps counting.

local lib = PW.Progression --[[@as PW.ProgressionLib]]

lib.Defaults = {
    maxLevel = 500, maxWeaponLevel = 40, matchXp = 9900, weaponMatchXp = 1800, xpScale = 1, unlockAll = false,
    xpBase = 1000, xpExp = 1.2, weaponBase = 500, weaponExp = 1.1, coreLevels = 96, caps = {}
}

-- The curve in force before the 2026-11-28 rebalance; only the floor of migrated saves reads it.
lib.LegacyCurve = { maxLevel = 55, xpBase = 1000, xpExp = 1.2, maxWeaponLevel = 30, weaponBase = 500, weaponExp = 1.1 }

---@param value any
---@param fallback number
---@return number
local function number(value, fallback)
    if isnumber(value) and value == value and math.abs(value --[[@as number]]) ~= math.huge then
        return value --[[@as number]]
    end
    return fallback
end

---@param x number
---@return integer
local function round(x)
    return math.floor(x + 0.5)
end

function lib._CoreState()
    local core = rawget(lib, "_Core") --[[@as PW.ProgressionCore?]]
    if core ~= nil then return core end
    return { coreLevels = lib.SimModels.rebalance.minCoreLevels --[[@as integer]], caps = {} }
end

function lib._SetCore(core)
    if core == nil then
        rawset(lib, "_Core", nil)
        return
    end
    ---@type table<string, integer>
    local caps = {}
    for class, cap in pairs(istable(core.caps) and core.caps or {}) do
        if isstring(class) and isnumber(cap) and cap >= 1 then caps[class] = math.floor(cap) end
    end
    local levels = math.floor(number(core.coreLevels, lib.SimModels.rebalance.minCoreLevels --[[@as integer]]))
    rawset(lib, "_Core", { coreLevels = math.max(1, levels), caps = caps })
end

function lib._Params(read, core)
    local d = lib.Defaults
    local state = core or lib._CoreState()
    ---@type PW.ProgressionParams
    local params = {
        maxLevel = math.max(1, math.floor(number(read("progression.maxlevel"), d.maxLevel))),
        maxWeaponLevel = math.max(1, math.floor(number(read("progression.maxweaponlevel"), d.maxWeaponLevel))),
        matchXp = math.max(1, number(read("progression.matchxp"), d.matchXp)),
        weaponMatchXp = math.max(1, number(read("progression.weaponmatchxp"), d.weaponMatchXp)),
        xpBase = number(read("progression.xpbase"), d.xpBase),
        xpExp = number(read("progression.xpexp"), d.xpExp),
        weaponBase = number(read("progression.weaponxpbase"), d.weaponBase),
        weaponExp = number(read("progression.weaponxpexp"), d.weaponExp),
        xpScale = math.max(0, number(read("progression.xpscale"), d.xpScale)),
        unlockAll = read("progression.unlockall") == true,
        coreLevels = math.max(1, math.floor(number(state.coreLevels, 96))),
        caps = state.caps or {}
    }
    return params
end

function lib._RuntimeModel(params)
    ---@type PW.SimModel
    local model = table.Copy(lib.SimModels.rebalance)
    model.maxLevel = params.maxLevel
    model.weaponMax = params.maxWeaponLevel
    model.weaponMin = math.min(model.weaponMin --[[@as integer]], params.maxWeaponLevel)
    return model
end

-- Cost lists by curve key; the bisection of the core shape runs once per key.
---@type table<string, integer[]>
local costCache, cached = {}, 0

---@param key string
---@param build fun(): integer[]
---@return integer[]
local function costsFor(key, build)
    local costs = costCache[key]
    if costs ~= nil then return costs end
    if cached >= 64 then costCache, cached = {}, 0 end
    costs = build()
    costCache[key] = costs
    cached = cached + 1
    return costs
end

function lib._AccountCosts(params)
    local key = string.format("a|%d|%d|%.6g", params.coreLevels, params.maxLevel, params.matchXp)
    return costsFor(key, function()
        local steps = lib._SimAccountSteps(params.coreLevels, lib._RuntimeModel(params))
        local costs = lib._SimXpCosts(steps, params.matchXp)
        for level = #costs, params.maxLevel, -1 do costs[level] = nil end
        return costs
    end)
end

function lib._WeaponCap(params, weaponClass)
    local model = lib._RuntimeModel(params)
    local cap = weaponClass ~= nil and params.caps[weaponClass] or nil
    if cap == nil then return model.weaponMin --[[@as integer]] end
    return math.Clamp(cap, 1, params.maxWeaponLevel)
end

function lib._WeaponCosts(params, cap)
    local key = string.format("w|%d|%d|%.6g", cap, params.maxWeaponLevel, params.weaponMatchXp)
    return costsFor(key, function()
        return lib._SimXpCosts(lib._SimWeaponSteps(cap, lib._RuntimeModel(params)), params.weaponMatchXp)
    end)
end

function lib._LevelOfCosts(xp, costs, floor)
    local level = lib._SimLevelOfCosts(xp, costs)
    if floor ~= nil and floor > level then level = math.min(math.floor(floor), #costs + 1) end
    if level > #costs then return level, 0, 0 end
    local spent = 0
    for step = 1, level - 1 do spent = spent + costs[step] end
    return level, math.max(0, xp - spent), costs[level]
end

function lib._PlayerLevel(params, xp, floor)
    return lib._LevelOfCosts(xp, lib._AccountCosts(params), floor)
end

function lib._WeaponLevel(params, xp, weaponClass, floor)
    return lib._LevelOfCosts(xp, lib._WeaponCosts(params, lib._WeaponCap(params, weaponClass)), floor)
end

function lib._XpToNextLevel(params, level)
    return lib._AccountCosts(params)[level] or 0
end

function lib._CoreLevelOf(fraction, coreLevels)
    local core = coreLevels or lib._CoreState().coreLevels
    local share = math.Clamp(number(fraction, 1), 0, 1)
    return math.Clamp(round(share * core), 1, math.max(1, core))
end

function lib.GetCoreLevels()
    return lib._CoreState().coreLevels
end

function lib.GetWeaponCap(weaponClass)
    return lib._WeaponCap(lib._Params(function(id) return PW.Setting(id) end), weaponClass)
end

-- Legacy curve (saves before the rebalance) ------------------------------------------------------------------------

function lib._XpToNext(level, base, exponent)
    return math.floor(base * level ^ exponent)
end

function lib._XpForLevel(level, base, exponent)
    local total = 0
    for step = 1, level - 1 do total = total + lib._XpToNext(step, base, exponent) end
    return total
end

function lib._LevelOf(xp, base, exponent, maxLevel)
    local level, spent = 1, 0
    while level < maxLevel do
        local step = lib._XpToNext(level, base, exponent)
        if xp < spent + step then return level, xp - spent, step end
        spent = spent + step
        level = level + 1
    end
    return level, 0, 0
end

function lib._LegacyParams(read)
    local legacy, d = lib.LegacyCurve, lib.Defaults
    return {
        maxLevel = legacy.maxLevel, maxWeaponLevel = legacy.maxWeaponLevel,
        xpBase = math.max(1, number(read("progression.xpbase"), d.xpBase)),
        xpExp = number(read("progression.xpexp"), d.xpExp),
        weaponBase = math.max(1, number(read("progression.weaponxpbase"), d.weaponBase)),
        weaponExp = number(read("progression.weaponxpexp"), d.weaponExp)
    }
end

function lib._LegacyFloors(xp, weapons, legacy)
    local curve = legacy or lib.LegacyCurve
    local level = lib._LevelOf(xp, curve.xpBase, curve.xpExp, curve.maxLevel)
    ---@type PW.ProgressionFloor
    local floor = { level = level, weapons = {} }
    for class, total in pairs(weapons) do
        local weaponLevel = lib._LevelOf(total, curve.weaponBase, curve.weaponExp, curve.maxWeaponLevel)
        if weaponLevel > 1 then floor.weapons[class] = weaponLevel end
    end
    return floor
end

function lib._Fraction(into, need)
    if need <= 0 then return 1 end
    return math.Clamp(into / need, 0, 1)
end
