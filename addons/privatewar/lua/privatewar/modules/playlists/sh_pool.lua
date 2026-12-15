-- Plain-data operations; adapter and registry calls belong to server admission.
local lib = assert(PW.Playlist)
local presetCount = 5

---@param value any
---@return boolean
local function idLike(value)
    return isstring(value) and #value <= 128 and string.match(value, "^[a-zA-Z0-9_%-]+$") ~= nil
end

---@param spec any
---@return string?, table<string, boolean>?
local function selector(spec)
    if not istable(spec) then return nil end
    local key, list = next(spec --[[@as table<string, any>]])
    if (key ~= "bases" and key ~= "classes" and key ~= "prefixes") or table.Count(spec) ~= 1 then return nil end
    if not istable(list) or #list == 0 or table.Count(list) ~= #list then return nil end
    ---@type table<string, boolean>
    local values = {}
    for index = 1, #list do
        if not idLike(list[index]) then return nil end
        values[list[index]] = true
    end
    return key, values
end

---@param weapon PW.PlaylistWeaponFact
---@param key string
---@param values table<string, boolean>
---@return boolean
local function matches(weapon, key, values)
    if key == "bases" then return values[weapon.adapter] == true end
    if key == "classes" then return values[weapon.class] == true end
    for prefix in pairs(values) do
        if string.sub(weapon.class, 1, #prefix) == prefix then return true end
    end
    return false
end

function lib._ResolvePool(spec, catalog)
    local key, values = selector(spec)
    if key == nil and not isfunction(spec) then
        return nil, "Weapons must select bases, classes, prefixes, or a predicate"
    end
    ---@type table<string, true>
    local members = {}
    for _, weapon in ipairs(catalog) do
        if isfunction(spec) then
            local ok, answer = pcall(spec, weapon.class, table.Copy(weapon))
            if not ok or not isbool(answer) then return nil, "Weapons predicate must return a boolean" end
            if answer then members[weapon.class] = true end
        elseif matches(weapon, assert(key), assert(values)) then
            members[weapon.class] = true
        end
    end
    if next(members) == nil then
        return nil, "Weapons has no matching enabled registered weapon (check installed adapters and content)"
    end
    return members
end

---@param a string
---@param b string
---@return boolean
local function byteOrder(a, b)
    -- Sort by byte, not the machine's collation locale.
    for index = 1, math.min(#a, #b) do
        local x, y = string.byte(a, index), string.byte(b, index)
        if x ~= y then return x < y end
    end
    return #a < #b
end

---@param a PW.PlaylistWeaponFact
---@param b PW.PlaylistWeaponFact
---@return boolean
local function ordered(a, b)
    if a.level ~= b.level then return a.level < b.level end
    return byteOrder(a.class, b.class)
end

local archetypes = {
    { name = "Assault", category = { ar = true } },
    { name = "Close Quarters", category = { shotgun = true } },
    { name = "Run and Gun", category = { smg = true } },
    { name = "Support", category = { lmg = true } },
    { name = "Marksman", category = { sniper = true, dmr = true } }
}

---@param presets PW.PlaylistPreset[]
---@param sidearms PW.PlaylistWeaponFact[]
---@param primaries PW.PlaylistWeaponFact[]
---@param check fun(loadout: PW.Loadout): boolean
local function generate(presets, primaries, sidearms, check)
    ---@type table<string, boolean>
    local seen = {}
    ---@param primary string
    ---@param secondary string?
    ---@param name string
    ---@return boolean
    local function add(primary, secondary, name)
        local key = primary .. "\0" .. (secondary or "")
        if seen[key] then return false end
        seen[key] = true
        local loadout = { primary = primary, secondary = secondary }
        if not check(loadout) then return false end
        presets[#presets + 1] = { ClassName = "playlist_" .. (#presets + 1), Name = name, Loadout = loadout }
        return true
    end
    ---@param primary string
    ---@param name string
    ---@return boolean
    local function addPair(primary, name)
        for _, sidearm in ipairs(sidearms) do
            if add(primary, sidearm.class, name) then return true end
        end
        return false
    end
    ---@param categories table<string, boolean>
    ---@param name string
    local function addArchetype(categories, name)
        for _, weapon in ipairs(primaries) do
            if categories[weapon.category] and addPair(weapon.class, name) then return end
        end
        for _, weapon in ipairs(primaries) do
            if categories[weapon.category] and add(weapon.class, nil, name) then return end
        end
    end
    for _, archetype in ipairs(archetypes) do addArchetype(archetype.category, archetype.name) end
    for _, sidearm in ipairs(sidearms) do
        for _, weapon in ipairs(primaries) do
            if #presets == presetCount then return end
            add(weapon.class, sidearm.class, "Reserve " .. (#presets + 1))
        end
    end
    for _, weapon in ipairs(primaries) do
        if #presets == presetCount then return end
        add(weapon.class, nil, "Reserve " .. (#presets + 1))
    end
end

function lib._GeneratePresets(members, catalog, check)
    ---@type PW.PlaylistWeaponFact[]
    local primaries = {}
    ---@type PW.PlaylistWeaponFact[]
    local sidearms = {}
    for _, weapon in ipairs(catalog) do
        if members[weapon.class] then
            if weapon.primary then primaries[#primaries + 1] = weapon end
            if weapon.secondary and weapon.category == "pistol" then sidearms[#sidearms + 1] = weapon end
        end
    end
    if #primaries == 0 then return nil, "Classes needs a legal primary weapon from the pool" end
    table.sort(primaries, ordered)
    table.sort(sidearms, ordered)
    ---@type PW.PlaylistPreset[]
    local presets = {}
    generate(presets, primaries, sidearms, check)
    if #presets ~= presetCount then return nil, "Classes needs five distinct eligible presets from the pool" end
    return presets
end

---@param values table<string, any>
---@return string[]
local function sortedKeys(values)
    local keys = table.GetKeys(values) --[[@as string[] ]]
    table.sort(keys, byteOrder)
    return keys
end

---@param tokens string[]
---@param preset PW.PlaylistPreset
---@return boolean
local function appendPreset(tokens, preset)
    local slots = sortedKeys(preset.Loadout)
    if #slots > 32 or #preset.Name > 64 then return false end
    table.Add(tokens, { preset.ClassName, preset.Name, tostring(#slots) })
    for _, slot in ipairs(slots) do
        local items = PW.Loadout._Items(preset.Loadout[slot])
        if #slot > 64 or items == nil or #items > 16 then return false end
        table.Add(tokens, { slot, tostring(#items) })
        for _, item in ipairs(items) do
            if #item > 128 then return false end
            tokens[#tokens + 1] = item
        end
    end
    return true
end

function lib._WeaponFingerprint(scope, adapters)
    local classes = sortedKeys(scope.members)
    if #classes > 4096 or #scope.presets ~= presetCount then return nil end
    local version = scope.presetLevels and "pw-weapon-scope-preset-levels-v1" or "pw-weapon-scope-v1"
    local tokens = { version, scope.reason, tostring(#classes) }
    for _, class in ipairs(classes) do
        local adapter = adapters[class]
        if not idLike(class) or not idLike(adapter) then return nil end
        tokens[#tokens + 1], tokens[#tokens + 2] = class, adapter
    end
    for _, preset in ipairs(scope.presets) do
        if not appendPreset(tokens, preset) then return nil end
    end
    for index, token in ipairs(tokens) do tokens[index] = #token .. ":" .. token end
    return util.SHA256(table.concat(tokens))
end

function lib._WeaponRestriction(pool, slots, loadout, current)
    for id, slot in pairs(slots) do
        if slot.kind ~= "weapons" or loadout[id] == nil then continue end
        local items = PW.Loadout._Items(loadout[id])
        if items == nil then return pool.reason end
        for _, class in ipairs(items) do
            if not pool.members[class] or not current(class) then return pool.reason end
        end
    end
end
