-- Progression, pure pacing simulation (06-progression.md d.4, d.2 revision 2026-11-28; record
-- changes/planned/progression-rebalance.md step 1). "After N matches the player has level X and these unlocks", for
-- two models over one plain content description:
--   current:   the pre-rebalance curves (the legacy curve of sh_curves.lua) and the 2026-11-07 autounlock spread
--              (per category over 1..55, per slot over weapon levels 1..30), or the levels the content carries;
--   rebalance: the approved model, in force since step 3 (sh_curves.lua and the autounlock placement call these
--              functions): a content-driven core of at least ~96 levels that always costs ~120 matches (m(L)
--              rises smoothly from 0.5 to 2), a flat tail of 1.5 matches per level up to 500, K = 5 weapons per
--              category in the core (starters count, evenly across the ranking), the rest in the tail, weapon
--              cap = option count bounded 10..40, ~20 matches per weapon (front-loaded), options opened by the
--              autounlock cross-slot spread (shared with the runtime since step 2), starter at weapon level 2.
-- Curves are in match-equivalents; XP per match only converts them. Loaded by shared.lua; sh_simulate_plan.lua holds
-- the placement of the rebalance model.

local lib = PW.Progression --[[@as PW.ProgressionLib]]

lib.SimModels = {
    current = {
        kind = "current", maxLevel = 55, xpBase = 1000, xpExp = 1.2, maxWeaponLevel = 30, weaponBase = 500,
        weaponExp = 1.1, openTwoFrom = 4
    },
    rebalance = {
        kind = "rebalance", coreMatches = 120, minCoreLevels = 96, mStart = 0.5, mCap = 2, tailMatches = 1.5,
        maxLevel = 500, perCategory = 5, perLevel = 1, openTwoFrom = 4, weaponMatches = 20, fastUntil = 10,
        slowFactor = 3, firstMatches = 1, weaponMin = 10, weaponMax = 40, starterLevel = 2
    }
}

lib.SimDefaults = { xpPerMatch = 9900, weaponXpPerMatch = 1800 }

---@param x number
---@param low number
---@param high number
---@return number
local function clamp(x, low, high)
    if x < low then return low end
    if x > high then return high end
    return x
end

---@param x number
---@return integer
local function round(x)
    return math.floor(x + 0.5)
end

---@param t number 0..1
---@return number
local function smooth(t)
    return t * t * (3 - 2 * t)
end

lib._SimClamp, lib._SimRound = clamp, round

---Matches per level step for a ramp from lo to hi with shape exponent p (s(t)^p; larger p rises later).
---@param steps integer
---@param lo number
---@param hi number
---@param p number
---@return number[]
local function ramp(steps, lo, hi, p)
    ---@type number[]
    local out = {}
    for level = 1, steps do
        local t = steps > 1 and (level - 1) / (steps - 1) or 0
        out[level] = lo + (hi - lo) * smooth(t) ^ p
    end
    return out
end

---@param list number[]
---@return number
local function sum(list)
    local total = 0
    for _, value in ipairs(list) do total = total + value end
    return total
end

lib._SimSum = sum

function lib._SimCoreSteps(coreLevels, model)
    local steps = math.max(1, coreLevels - 1)
    local target = model.coreMatches
    -- The sum falls monotonically with the exponent: bisect in log space for the exponent that gives the target.
    local lo, hi = model.mStart --[[@as number]], model.mCap --[[@as number]]
    ---@type number, number
    local lowP, highP = -10, 10
    if sum(ramp(steps, lo, hi, 2 ^ lowP)) <= target then return ramp(steps, lo, hi, 2 ^ lowP) end
    if sum(ramp(steps, lo, hi, 2 ^ highP)) >= target then return ramp(steps, lo, hi, 2 ^ highP) end
    for _ = 1, 60 do
        ---@type number
        local mid = (lowP + highP) / 2
        if sum(ramp(steps, lo, hi, 2 ^ mid)) > target then lowP = mid else highP = mid end
    end
    return ramp(steps, lo, hi, 2 ^ ((lowP + highP) / 2))
end

function lib._SimAccountSteps(coreLevels, model)
    local steps = lib._SimCoreSteps(coreLevels, model)
    for level = coreLevels, model.maxLevel - 1 do steps[level] = model.tailMatches end
    return steps
end

function lib._SimWeaponCap(options, model)
    return math.floor(clamp(options, model.weaponMin, model.weaponMax))
end

function lib._SimWeaponSteps(cap, model)
    ---@type number[]
    local raw = {}
    local fast = math.min(cap - 1, model.fastUntil - 1)
    local slow = cap - 1 - fast
    for level = 1, cap - 1 do
        if level <= fast then
            raw[level] = 1
        else
            raw[level] = 1 + (model.slowFactor - 1) * smooth((level - fast) / slow)
        end
    end
    local scale = model.weaponMatches / math.max(sum(raw), 1e-9)
    for level = 1, cap - 1 do raw[level] = raw[level] * scale end
    -- The starter (weapon level 2) arrives within the first match: the first step costs at most firstMatches and
    -- the other steps share the rest of the track.
    local first = model.firstMatches or 1
    if cap > 2 and raw[1] > first then
        local rest = (model.weaponMatches - first) / (sum(raw) - raw[1])
        for level = 2, cap - 1 do raw[level] = raw[level] * rest end
        raw[1] = first
    end
    return raw
end

---Level of a total under per-level costs (index L = cost from L to L + 1); maxLevel when all are paid.
---@param total number
---@param costs number[]
---@return integer
local function levelOfCosts(total, costs)
    local spent = 0
    for level, cost in ipairs(costs) do
        -- A small tolerance keeps float sums of match costs (20 matches over 39 steps) exact at the boundary.
        if total + 1e-9 < spent + cost then return level end
        spent = spent + cost
    end
    return #costs + 1
end

lib._SimLevelOfCosts = levelOfCosts

---Per-level XP costs from match costs: round(matches * xpPerMatch), at least 1.
---@param steps number[]
---@param xpPerMatch number
---@return integer[]
local function xpCosts(steps, xpPerMatch)
    ---@type integer[]
    local out = {}
    for level, matches in ipairs(steps) do out[level] = math.max(1, round(matches * xpPerMatch)) end
    return out
end

lib._SimXpCosts = xpCosts

---The autounlock spread of 2026-11-07 (autounlock sh_rules.lua _Spread): the first `open` at 1, the rest evenly
---over 2..cap - 1.
function lib._SimSpreadOld(n, open, cap)
    ---@type integer[]
    local levels = {}
    local first = math.min(n, math.max(0, open))
    local rest = n - first
    for i = 1, first do levels[i] = 1 end
    for i = 1, rest do
        levels[first + i] = math.floor(clamp(1 + round((cap - 1) * i / (rest + 1)), 1, math.max(1, cap)))
    end
    return levels
end

function lib._SimOpenCount(n, model)
    if n >= model.openTwoFrom then return 2 end
    return 1
end

---@param weapon PW.SimWeapon
---@return integer
local function optionCount(weapon)
    local total = 0
    for _, count in ipairs(weapon.slots or {}) do total = total + count end
    return total
end

lib._SimOptionCount = optionCount
