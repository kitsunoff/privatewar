-- Constraints shared by validation, repair and the class editor. Wildcards opt into each via their definitions.
local lib = PW.Loadout --[[@as PW.LoadoutLib]]

---@param def table<string, any>
---@return string?
local function weaponClass(def)
    local class = def.Weapon
    if isstring(class) and class ~= "" then return string.lower(class --[[@as string]]) end
end

---@param class string
---@param def table<string, any>
---@return string?
local function ammoType(class, def)
    local sw = weapons.GetStored(class) --[[@as table<string, any>?]]
    local primary = sw ~= nil and sw.Primary or nil
    local ammo = def.NativeAmmo
    if ammo == nil and istable(primary) then ammo = (primary --[[@as table<string, any>]]).Ammo end
    if not isstring(ammo) then return nil end
    local key = string.lower(ammo --[[@as string]])
    if key ~= "" and key ~= "none" then return key end
end

function lib._ConflictingPick(slot, id, def, otherId, otherDef)
    if id == otherId then
        if slot.kind == "wildcards" then return "wildcard " .. id .. " is picked twice" end
        if slot.distinct then return id .. " is picked twice in slot " .. slot.id end
    end
    if otherDef == nil then return nil end
    if slot.kind == "wildcards" and isstring(def.ExclusiveGroup) and def.ExclusiveGroup == otherDef.ExclusiveGroup then
        return "conflict with " .. tostring(otherDef.Name or otherId)
    end
    if not slot.distinctResources then return nil end
    local class, otherClass = weaponClass(def), weaponClass(otherDef)
    if class == nil or otherClass == nil then return nil end
    if class == otherClass then return "shares a weapon with " .. otherId end
    local ammo = ammoType(class, def)
    if ammo ~= nil and ammo == ammoType(otherClass, otherDef) then return "shares ammo with " .. otherId end
end

function lib._ConflictingListPick(slot, id, def, kept, lookup)
    if not slot.distinct and not slot.distinctResources and slot.kind ~= "wildcards" then return nil end
    for _, other in ipairs(kept) do
        local reason = lib._ConflictingPick(slot, id, def, other, lookup(slot.kind, other))
        if reason ~= nil then return reason end
    end
end

function lib._WildcardDependency(def)
    local required = def.RequiresModules
    if not istable(required) then return nil end
    local modules = PW.Modules
    for _, id in ipairs(required --[[@as string[] ]]) do
        if not isstring(id) or id == "" then return "has an invalid module requirement" end
        if modules == nil or not IsValid(modules.Get(id)) then return "requires the " .. id .. " module" end
    end
end

function lib._PerkPickSet(slots, loadout, deferred)
    ---@type table<string, boolean>
    local ids = {}
    for id, slot in pairs(slots) do
        if slot.kind == "perks" and (slot.deferred == true) == deferred then
            for _, pick in ipairs(lib._Items(loadout[id]) or {}) do ids[pick] = true end
        end
    end
    return ids
end

function lib._DeferredConflict(slots, loadout)
    local deferred = lib._PerkPickSet(slots, loadout, true)
    if next(deferred) == nil then return nil end
    local ordinary = lib._PerkPickSet(slots, loadout, false)
    local ids = table.GetKeys(deferred) --[[@as string[] ]]
    table.sort(ids)
    for _, id in ipairs(ids) do
        if ordinary[id] then return id .. " is already equipped as a spawn perk" end
    end
end

---@param left any
---@param right any
---@return boolean
local function sameValues(left, right)
    if left == right then return true end
    if not istable(left) or not istable(right) then return false end
    local a, b = left --[[@as table<any, any>]], right --[[@as table<any, any>]]
    if table.Count(a) ~= table.Count(b) then return false end
    for id, value in pairs(a) do if value ~= b[id] then return false end end
    return true
end

---@param left any
---@param right any
---@return boolean
local function sameBuilds(left, right)
    if left == right then return true end
    if not istable(left) or not istable(right) then return false end
    local a, b = left --[[@as table<any, any>]], right --[[@as table<any, any>]]
    if table.Count(a) ~= table.Count(b) then return false end
    for slot, build in pairs(a) do if not sameValues(build, b[slot]) then return false end end
    return true
end

function lib.SameApplied(a, b)
    if a == b then return true end
    if a == nil or b == nil or table.Count(a) ~= table.Count(b) then return false end
    for key, value in pairs(a) do
        if key == "builds" then
            if not sameBuilds(value, b[key]) then return false end
        else
            local left, right = lib._Items(value), lib._Items(b[key])
            if left == nil or right == nil or not sameValues(left, right) then return false end
        end
    end
    return true
end
