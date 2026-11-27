-- TFA integration, pure build rules (T-3.7; changes/planned/tfa-integration.md sections 5.4 and 5.6; notes/33
-- section 3.1). Shared, plain data in and out: the static validation of a build at save time, the option stats of
-- the stat-based unlock levels (T-11.7 analogue), the attachment set key and the unlock-key check of option ids.
-- Split from sh_rules.lua to keep both files inside the size limit.

local lib = PW.Tfa

---@param value any
---@return number?
local function positive(value)
    if isnumber(value) and value > 0 and value < math.huge then return value --[[@as number]] end
    return nil
end

---@param list any
---@param id string
---@return boolean
local function listHas(list, id)
    if not istable(list) then return false end
    for _, other in ipairs(list --[[@as any[] ]]) do
        if other == id then return true end
    end
    return false
end

---Exclusions are symmetric, as TFA makes them on first use (notes/33 section 3.1).
---@param excl table<string, string[]>?
---@param a string
---@param b string
---@return boolean
local function excludes(excl, a, b)
    if excl == nil then return false end
    return listHas(excl[a], b) or listHas(excl[b], a)
end

---Whether a dependency of id holds in the set of selected ids: a string, an OR table (the default) or an AND table.
---@param need any
---@param chosen table<string, boolean>
---@return boolean
local function dependencyHolds(need, chosen)
    if need == nil then return true end
    if isstring(need) then return chosen[need --[[@as string]]] == true end
    if not istable(need) then return true end
    local all = string.upper(tostring(need.type or "OR")) == "AND"
    local any = false
    for _, other in ipairs(need --[[@as any[] ]]) do
        local has = chosen[other] == true
        if all and not has then return false end
        any = any or has
    end
    return all or any
end

---The class defaults Apply keeps: hidden categories and offered slots the build does not name.
---@param slots PW.TfaSlot[]
---@param build PW.Build
---@return table<string, boolean>
local function keptDefaults(slots, build)
    ---@type table<string, boolean>
    local kept = {}
    for _, slot in ipairs(slots) do
        local named = not slot.hidden and build[slot.id] ~= nil
        local default = slot.default --[[@as string?]]
        if default ~= nil and not named then kept[default] = true end
    end
    return kept
end

---First pass of _ValidateBuild: unknown slots and options; returns the candidates in ascending category order.
---@param slots PW.TfaSlot[]
---@param build PW.Build
---@param clean PW.Build
---@param rejected table<PW.SlotId, string>
---@return PW.TfaSlot[] candidates
local function knownOptions(slots, build, clean, rejected)
    ---@type table<string, PW.TfaSlot>
    local byId = {}
    for _, slot in ipairs(slots) do
        if not slot.hidden then byId[slot.id] = slot end
    end
    ---@type PW.TfaSlot[]
    local candidates = {}
    for id, option in pairs(build) do
        local slot = byId[id]
        if slot == nil then
            rejected[id] = "unknown_slot"
        elseif option == false then
            clean[id] = false
        elseif not isstring(option) or not listHas(slot.options, option --[[@as string]]) then
            rejected[id] = "unknown_option"
        else
            candidates[#candidates + 1] = slot
        end
    end
    table.sort(candidates, function(a, b) return a.cat < b.cat end)
    return candidates
end

function lib._ValidateBuild(slots, build, deps, excl)
    ---@type PW.Build
    local clean = {}
    ---@type table<PW.SlotId, string>
    local rejected = {}
    local candidates = knownOptions(slots, build, clean, rejected)
    local accepted = keptDefaults(slots, build)
    ---@type string[]
    local passed = {}
    for _, slot in ipairs(candidates) do
        local option = build[slot.id] --[[@as string]]
        local clash = false
        for other in pairs(accepted) do clash = clash or excludes(excl, option, other) end
        if clash then
            rejected[slot.id] = "excluded"
        else
            accepted[option] = true
            passed[#passed + 1] = slot.id
        end
    end
    for _, id in ipairs(passed) do
        local option = build[id] --[[@as string]]
        if dependencyHolds(deps ~= nil and deps[option] or nil, accepted) then
            clean[id] = option
        else
            rejected[id] = "missing_dependency"
        end
    end
    return clean, rejected
end

---The value at a dotted path ("Primary.KickUp") in a SWEP-shaped table, nil when any step is missing.
---@param tbl any
---@param path string
---@return any
local function leaf(tbl, path)
    ---@type any
    local node = tbl
    for part in string.gmatch(path, "[^%.]+") do
        if not istable(node) then return nil end
        node = (node --[[@as table<string, any>]])[part] --[[@as any]]
    end
    return node
end

---The new value of a stat under an option: a number, or a function evaluated against the base value (protected).
---@param value any
---@param stub table
---@param old number
---@return number?
local function newValue(value, stub, old)
    if isfunction(value) then
        local ok, result = pcall(value, stub, old)
        if not ok then return nil end
        return positive(result)
    end
    return positive(value)
end

---@param att table<string, any>
---@param base table<string, any>
---@param override table<string, any>?
---@param stub table
---@param path string
---@return number? ratio
local function statRatio(att, base, override, stub, path)
    local old = positive(leaf(base, path))
    local value = leaf(override, path)
    if value == nil then value = leaf(att.WeaponTable, path) end
    if value == nil or old == nil then return nil end
    local new = newValue(value, stub, old)
    return new ~= nil and new / old or nil
end

---@param att table<string, any>
---@param base table<string, any>
---@param override table<string, any>?
---@param stub table
---@return number?
local function magazineAdd(att, base, override, stub)
    local old = positive(leaf(base, "Primary.ClipSize"))
    local value = leaf(override, "Primary.ClipSize")
    if value == nil then value = leaf(att.WeaponTable, "Primary.ClipSize") end
    if value == nil or old == nil then return nil end
    local new = newValue(value, stub, old)
    if new == nil or math.floor(new) == math.floor(old) then return nil end
    return math.floor(new) - math.floor(old)
end

function lib._OptionStats(att, base, override)
    if not istable(att) or not istable(base) then return nil end
    local primary = istable(base.Primary) and base.Primary or {}
    ---@type table<string, any>
    local copy = {}
    for key, value in pairs(primary --[[@as table<string, any>]]) do copy[key] = value end
    local stub = setmetatable({ Primary_TFA = copy }, { __index = base })
    ---@type table<string, number>
    local result = {}
    for field, parts in pairs(lib.OptionStatKeys) do
        local product, touched = 1, false
        for _, part in ipairs(parts) do
            local ratio = statRatio(att, base, override, stub, part[1])
            if ratio ~= nil then
                product = product * ratio ^ part[2]
                touched = true
            end
        end
        if touched and math.abs(product - 1) > 1e-9 then result[field] = product end
    end
    local added = magazineAdd(att, base, override, stub)
    if added ~= nil then result.magazineAdd = added end
    if next(result) == nil then return nil end
    return result --[[@as PW.OptionStats]]
end

function lib._OptionSetKey(atts)
    ---@type string[]
    local ids = {}
    for id in pairs(atts or {}) do ids[#ids + 1] = tostring(id) end
    table.sort(ids)
    return #ids .. ":" .. util.CRC(table.concat(ids, "\n"))
end

function lib._CountUnkeyable(ids)
    local count = 0
    for _, id in ipairs(ids) do
        if not string.match(id, "^[%w_%-%.:]+$") then count = count + 1 end
    end
    return count
end
