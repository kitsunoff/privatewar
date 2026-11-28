-- Stat-based unlock levels, pure part (T-11.7; 06-progression.md d.2 revision 2026-11-07). Plain data in, plain data
-- out: the weapon power score, the ranking, the level spreading, the attachment stat gain, the cache key and the merge
-- with existing curation. Loaded by shared.lua.
--
-- Formula (the weights are lib.Weights, pending confirmation in the local checklist section 7):
--   1. Weapon features, higher is better: -TTK near, -TTK at the mid range (continuous shots to kill times the shot
--      interval), rate of fire, -recoil, -spread, -ADS time, -sprint-to-fire time, move speed.
--   2. Each feature is normalised within the category to 0..1 (min-max; a missing value or a category where all are
--      equal gives 0.5). The power score is the weighted sum.
--   3. Weapons are ranked weakest first (ties by class). The first 1 or 2 (openTwoFrom) open at level 1; the rest
--      are spread evenly over 2..maxLevel-1: level = 1 + round((cap - 1) * i / (rest + 1)).
--   4. An option's stat gain is the weighted sum of the logarithms of its multipliers, signed so that a better stat
--      is positive (magazineAdd as the ratio to the weapon's magazine).
--   5. Cross-slot spread (revision 2026-11-28, record changes/planned/progression-rebalance.md Q14, Q15, Q17, Q18):
--      each slot orders its options weakest first, the options without numeric stats spread evenly between them.
--      Round r takes the r-th option of every slot, ranked together by gain (ties by slot, then id), the options
--      without stats spread between the ranked ones; when a round would start with the slot that ended the previous
--      one, the first option of another slot moves to the front. An option in several slots keeps its first (lowest)
--      place. The ordered options open one per weapon level from optionStart (the starter) to optionDense, the rest
--      evenly up to the cap; more options than levels share levels evenly (at most ceil(n / levels) per level).
--      PW.Progression.SimulateOptions (the rebalance model) uses the same _OptionOrder and _OptionLevels.
--   6. Core and tail (step 3 of the record; 06 d.2 revision and d.4, 2026-11-28): with a placement plan, a weapon's
--      level cap is its option count bounded by the model (10..weaponlevelcap) and its options spread over 1..cap; the
--      weapons of a category, ranked weakest first with the starters, are placed by PW.Progression.SimulatePlan (the
--      simulation's rebalance placement: K = 5 per category in the core, starters counting toward K, the rest in the
--      tail, 1-2 per category open at the start, at most one placed unlock per core level). Without a plan (no
--      progression module, and the T-11.7 cases) the 2026-11-07 spread over 1..maxLevel and 1..maxWeaponLevel applies.

local lib = PW.AutoUnlock --[[@as PW.AutoUnlockLib]]

lib.Weights = {
    weapon = { ttkNear = 0.30, ttkMid = 0.25, rpm = 0.05, recoil = 0.15, spread = 0.05, adsTime = 0.10,
        sprintToFire = 0.05, moveSpeed = 0.05 },
    option = { damage = 1.0, range = 0.4, rpm = 0.6, recoil = 0.8, spread = 0.5, adsTime = 0.6, sprintToFire = 0.4,
        moveSpeed = 0.5, reloadTime = 0.3, magazine = 0.3 },
    health = 100,
    midRange = 20,
    defaultRpm = 600,
    defaultMagazine = 30,
    openTwoFrom = 4,
    optionStart = 2,
    optionDense = 10
}

-- Direction of each option stat: +1 when a larger value is better.
local optionSign = { damage = 1, range = 1, rpm = 1, recoil = -1, spread = -1, adsTime = -1, sprintToFire = -1,
    moveSpeed = 1, reloadTime = -1 }

---@param value any
---@return number?
local function positive(value)
    if isnumber(value) and value > 0 and value == value and value < math.huge then return value --[[@as number]] end
    return nil
end

---@param x number
---@return integer
local function round(x)
    return math.floor(x + 0.5)
end

---Damage at the mid range: interpolated between the near and far values when the ranges are known.
---@param s PW.Stats
---@param w PW.AutoUnlockWeights
---@return number?
local function midDamage(s, w)
    local near, far = positive(s.damageNear), positive(s.damageFar)
    if near == nil then return far end
    if far == nil then return near end
    local from, to = positive(s.rangeNear), positive(s.rangeFar)
    if from == nil or to == nil or to <= from then return (near + far) / 2 end
    local t = math.Clamp((w.midRange - from) / (to - from), 0, 1)
    return near + (far - near) * t
end

---Time to kill in seconds with continuous shots to kill (so that more damage always helps).
---@param damage number?
---@param rpm number?
---@param w PW.AutoUnlockWeights
---@return number?
local function ttk(damage, rpm, w)
    if damage == nil then return nil end
    local shots = math.max(1, w.health / damage)
    return (shots - 1) * 60 / (rpm or w.defaultRpm)
end

---@param value number?
---@return number?
local function negated(value)
    if value == nil then return nil end
    return -value
end

function lib._WeaponFeatures(stats, w)
    local s = istable(stats) and stats or {}
    local rpm = positive(s.rpm)
    return {
        ttkNear = negated(ttk(positive(s.damageNear) or positive(s.damageFar), rpm, w)),
        ttkMid = negated(ttk(midDamage(s, w), rpm, w)),
        rpm = rpm,
        recoil = negated(positive(s.recoil)),
        spread = negated(positive(s.spread)),
        adsTime = negated(positive(s.adsTime)),
        sprintToFire = negated(positive(s.sprintToFire)),
        moveSpeed = positive(s.moveMult)
    }
end

---Min and max of one feature over a category; nil when no weapon has it.
---@param features PW.AutoUnlockFeatures
---@param name string
---@return number?, number?
local function rangeOf(features, name)
    local low, high = nil, nil
    for _, values in pairs(features) do
        local value = values[name]
        if value ~= nil then
            low = (low == nil or value < low) and value or low
            high = (high == nil or value > high) and value or high
        end
    end
    return low, high
end

function lib._ScoreCategory(features, w)
    ---@type table<string, number>
    local scores = {}
    for class in pairs(features) do scores[class] = 0 end
    for name, weight in pairs(w.weapon) do
        local low, high = rangeOf(features, name)
        for class, values in pairs(features) do
            local value = values[name]
            local norm = 0.5
            if value ~= nil and low ~= nil and high ~= nil and high > low then norm = (value - low) / (high - low) end
            scores[class] = scores[class] + weight * norm
        end
    end
    return scores
end

function lib._Rank(scores)
    ---@type string[]
    local ids = table.GetKeys(scores) --[[@as string[] ]]
    table.sort(ids, function(a, b)
        if scores[a] ~= scores[b] then return scores[a] < scores[b] end
        return a < b
    end)
    return ids
end

function lib._Spread(n, open, cap)
    ---@type integer[]
    local levels = {}
    local first = math.min(n, math.max(0, open))
    local rest = n - first
    for i = 1, first do levels[i] = 1 end
    for i = 1, rest do
        levels[first + i] = math.Clamp(1 + round((cap - 1) * i / (rest + 1)), 1, math.max(1, cap))
    end
    return levels
end

function lib._OpenCount(n, w)
    if n >= w.openTwoFrom then return 2 end
    return 1
end

function lib._OptionGain(stats, base, w)
    local gain = 0
    for name, sign in pairs(optionSign) do
        local mult = positive(stats[name])
        local weight = w.option[name] or 0
        if mult ~= nil then gain = gain + weight * sign * math.log(mult) end
    end
    local add = stats.magazineAdd
    if isnumber(add) and add ~= 0 then
        local magazine = positive(base.magazine) or w.defaultMagazine
        local ratio = math.max(0.01, (magazine + add) / magazine)
        gain = gain + (w.option.magazine or 0) * math.log(ratio)
    end
    return gain
end

---Items of one sequence with the plain ones spread evenly between the others: plain k (of p) takes the position
---round(k * (m + 1) / (p + 1)) of m (distinct and within 1..m because m >= p).
---@param ranked PW.AutoUnlockOrderItem[]
---@param plain PW.AutoUnlockOrderItem[]
---@return PW.AutoUnlockOrderItem[]
local function interleave(ranked, plain)
    local m = #ranked + #plain
    ---@type table<integer, PW.AutoUnlockOrderItem>
    local at = {}
    for k, item in ipairs(plain) do at[round(k * (m + 1) / (#plain + 1))] = item end
    ---@type PW.AutoUnlockOrderItem[]
    local out = {}
    local cursor = 1
    for pos = 1, m do
        local item = at[pos]
        if item == nil then
            item = ranked[cursor]
            cursor = cursor + 1
        end
        out[pos] = item
    end
    return out
end

---@param gains table<PW.AutoUnlockOrderItem, number>
---@return fun(a: PW.AutoUnlockOrderItem, b: PW.AutoUnlockOrderItem): boolean
local function byGain(gains)
    return function(a, b)
        if gains[a] ~= gains[b] then return gains[a] < gains[b] end
        if a.slot ~= b.slot then return a.slot < b.slot end
        return a.id < b.id
    end
end

---@param a PW.AutoUnlockOrderItem
---@param b PW.AutoUnlockOrderItem
---@return boolean
local function byId(a, b)
    return a.id < b.id
end

---The options of one slot in their order: ranked weakest first, the plain ones spread between them.
---@param slot PW.AutoUnlockOrderSlot
---@param index integer
---@param gains table<PW.AutoUnlockOrderItem, number>
---@return PW.AutoUnlockOrderItem[]
local function slotSequence(slot, index, gains)
    ---@type PW.AutoUnlockOrderItem[], PW.AutoUnlockOrderItem[]
    local ranked, plain = {}, {}
    for _, option in ipairs(slot.ranked or {}) do
        local item = { id = option.id, slot = index, plain = false }
        gains[item] = option.gain
        ranked[#ranked + 1] = item
    end
    for _, id in ipairs(slot.plain or {}) do plain[#plain + 1] = { id = id, slot = index, plain = true } end
    table.sort(ranked, byGain(gains))
    table.sort(plain, byId)
    return interleave(ranked, plain)
end

---Appends one round to out: options not placed yet, starting with another slot than the last placed option.
---@param out PW.AutoUnlockOrderItem[]
---@param items PW.AutoUnlockOrderItem[]
---@param seen table<string, boolean>
local function appendRound(out, items, seen)
    ---@type PW.AutoUnlockOrderItem[]
    local fresh = {}
    for _, item in ipairs(items) do
        if not seen[item.id] then
            seen[item.id] = true
            fresh[#fresh + 1] = item
        end
    end
    local last = out[#out]
    if last ~= nil and fresh[1] ~= nil and fresh[1].slot == last.slot then
        for j = 2, #fresh do
            if fresh[j].slot ~= last.slot then
                table.insert(fresh, 1, table.remove(fresh, j))
                break
            end
        end
    end
    for _, item in ipairs(fresh) do out[#out + 1] = item end
end

function lib._OptionOrder(slots)
    ---@type table<PW.AutoUnlockOrderItem, number>
    local gains = {}
    ---@type PW.AutoUnlockOrderItem[][]
    local sequences = {}
    local rounds = 0
    for index, slot in ipairs(slots) do
        sequences[index] = slotSequence(slot, index, gains)
        rounds = math.max(rounds, #sequences[index])
    end
    ---@type PW.AutoUnlockOrderItem[]
    local out = {}
    ---@type table<string, boolean>
    local seen = {}
    for r = 1, rounds do
        ---@type PW.AutoUnlockOrderItem[], PW.AutoUnlockOrderItem[]
        local ranked, plain = {}, {}
        for _, sequence in ipairs(sequences) do
            local item = sequence[r]
            if item ~= nil and item.plain then plain[#plain + 1] = item end
            if item ~= nil and not item.plain then ranked[#ranked + 1] = item end
        end
        table.sort(ranked, byGain(gains))
        appendRound(out, interleave(ranked, plain), seen)
    end
    return out
end

function lib._OptionLevels(n, cap, start, dense)
    ---@type integer[]
    local levels = {}
    local top = math.max(1, cap)
    local first = math.Clamp(start, 1, top)
    local span = top - first + 1
    if n > span then
        for i = 1, n do levels[i] = first + math.floor((i - 1) * span / n) end
        return levels
    end
    local early = math.Clamp(math.min(n, dense - first + 1), 0, n)
    for i = 1, early do levels[i] = first + i - 1 end
    local rest, from = n - early, first + early
    for i = 1, rest do levels[early + i] = from + math.floor((i - 1) * (top - from + 1) / rest) end
    return levels
end

function lib._WeaponOrder(item, w)
    ---@type PW.AutoUnlockOrderSlot[]
    local slots = {}
    for index, slot in ipairs(item.slots or {}) do
        ---@type PW.AutoUnlockOrderSlot
        local entry = { ranked = {}, plain = {} }
        for _, option in ipairs(slot.options or {}) do
            if istable(option.stats) and next(option.stats) ~= nil then
                entry.ranked[#entry.ranked + 1] = { id = option.id,
                    gain = lib._OptionGain(option.stats --[[@as PW.OptionStats]], item.stats or {}, w) }
            else
                entry.plain[#entry.plain + 1] = option.id
            end
        end
        slots[index] = entry
    end
    return lib._OptionOrder(slots)
end

function lib._WeaponOptions(item, w, cap)
    local order = lib._WeaponOrder(item, w)
    if isfunction(cap) then cap = (cap --[[@as fun(count: integer): integer]])(#order) end
    local spread = lib._OptionLevels(#order, cap --[[@as integer]], w.optionStart, w.optionDense)
    ---@type PW.AutoUnlockOptionRes
    local res = { levels = {}, order = order, noStats = 0 }
    for i, option in ipairs(order) do
        res.levels[option.id] = spread[i]
        if option.plain then res.noStats = res.noStats + 1 end
    end
    return res
end

-- Legacy per-slot spread of 2026-11-07, replaced by the cross-slot spread (_WeaponOptions) and no longer used by Run.
-- Kept only because the T-11.7 mandatory cases still name it; remove together with those cases once their wording
-- is updated for the 2026-11-28 revision.
function lib._SlotLevels(slot, base, w, cap)
    ---@type table<string, number>
    local gains = {}
    ---@type string[]
    local plain = {}
    for _, option in ipairs(slot.options or {}) do
        if istable(option.stats) and next(option.stats) ~= nil then
            gains[option.id] = lib._OptionGain(option.stats, base, w)
        else
            plain[#plain + 1] = option.id
        end
    end
    ---@type table<string, integer>
    local levels = {}
    local ranked = lib._Rank(gains)
    local spread = lib._Spread(#ranked, 0, cap)
    for i, id in ipairs(ranked) do levels[id] = spread[i] end
    local middle = round((1 + cap) / 2)
    if #ranked > 0 then middle = round((spread[1] + spread[#ranked]) / 2) end
    for _, id in ipairs(plain) do levels[id] = middle end
    return { levels = levels, noStats = #plain }
end

---Weapon levels of one category into result.weapons.
---@param list PW.AutoUnlockWeapon[]
---@param w PW.AutoUnlockWeights
---@param cap integer
---@param out table<string, integer>
local function categoryLevels(list, w, cap, out)
    ---@type PW.AutoUnlockFeatures
    local features = {}
    local starters = 0
    for _, item in ipairs(list) do features[item.class] = lib._WeaponFeatures(item.stats, w) end
    -- Starters (weapons of the preset classes) open at level 1, are scored with the category but not ranked, and
    -- count toward the 1-2 weapons open at once.
    local scores = lib._ScoreCategory(features, w)
    for _, item in ipairs(list) do
        if item.starter then
            out[item.class] = 1
            scores[item.class] = nil
            starters = starters + 1
        end
    end
    local ranked = lib._Rank(scores)
    local levels = lib._Spread(#ranked, math.max(0, lib._OpenCount(#list, w) - starters), cap)
    for i, class in ipairs(ranked) do out[class] = levels[i] end
end

function lib._Compute(list, w, caps, plan)
    if plan ~= nil then return lib._Placed(list, w, plan) end
    ---@type table<string, PW.AutoUnlockWeapon[]>
    local byCategory = {}
    ---@type PW.AutoUnlockResult
    local result = { weapons = {}, attachments = {},
        report = { weapons = 0, categories = 0, options = 0, noStats = 0 } }
    for _, item in ipairs(list) do
        local group = byCategory[item.category]
        if group == nil then
            group = {}
            byCategory[item.category] = group
            result.report.categories = result.report.categories + 1
        end
        group[#group + 1] = item
        result.report.weapons = result.report.weapons + 1
        result.attachments[item.class] = lib._WeaponOptionLevels(item, w, caps.maxWeaponLevel, result.report)
    end
    for _, group in pairs(byCategory) do categoryLevels(group, w, caps.maxLevel, result.weapons) end
    return result
end

function lib._Canonical(value)
    if not istable(value) then
        if isnumber(value) then return string.format("%.6g", value) end
        return string.format("%q", tostring(value))
    end
    local tbl = value --[[@as table<any, any>]]
    ---@type { text: string, key: any }[]
    local keys = {}
    for key in pairs(tbl) do keys[#keys + 1] = { text = tostring(key), key = key } end
    table.sort(keys, function(a, b) return a.text < b.text end)
    ---@type string[]
    local parts = {}
    for _, entry in ipairs(keys) do
        parts[#parts + 1] = string.format("%q", entry.text) .. "=" .. lib._Canonical(tbl[entry.key])
    end
    return "{" .. table.concat(parts, ",") .. "}"
end

function lib._CacheKey(parts, hash)
    return hash(lib._Canonical(parts))
end

function lib._EntryFor(existing, level, options)
    local current = existing or {}
    if isnumber(current.Price) then return nil end
    ---@type table<string, any>
    local entry = {}
    if level ~= nil and current.Unlock == nil then entry.Unlock = level end
    if options ~= nil then
        ---@type table<string, table<string, integer>>
        local atts = {}
        for id, optionLevel in pairs(options) do atts[id] = { Unlock = optionLevel } end
        entry.Attachments = atts
    end
    if next(entry) == nil then return nil end
    return entry
end
