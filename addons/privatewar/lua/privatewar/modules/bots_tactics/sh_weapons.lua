-- Bots tactics, the weapon guard (changes/planned/snd-bot-behaviour.md step 1). Pure over plain data: a bot never
-- stays on a weapon it cannot use. Bots never fire grenade SWEPs (they throw through PW.Equipment.Use), so an active
-- grenade or throwable, or a gun with no rounds left, is replaced by the previous gun, another gun with ammo or the
-- melee weapon. The guard writes intent.weapon only for that, clears its own write once the class is active, and
-- never touches the selection of a running melee behaviour or a bot throw still in its window.

local lib = PW.BotTactics --[[@as PW.BotTacticsLib]]

function lib.WeaponUsable(entry)
    if entry.grenade or entry.kind == "throwable" then return false end
    if entry.capacity <= 0 then return true end
    return entry.clip > 0 or entry.reserve > 0
end

---@param weapons PW.BotWeaponEntry[]
---@param class string?
---@return PW.BotWeaponEntry?
local function find(weapons, class)
    if class == nil then return nil end
    for _, entry in ipairs(weapons) do
        if entry.class == class then return entry end
    end
    return nil
end

---@param entry PW.BotWeaponEntry?
---@return boolean
local function usableGun(entry)
    return entry ~= nil and entry.kind ~= "melee" and lib.WeaponUsable(entry)
end

function lib.UsableWeapon(facts)
    if facts.throwing then return nil end
    local weapons = facts.weapons
    if facts.active ~= nil then
        local active = find(weapons, facts.active)
        if active == nil or lib.WeaponUsable(active) then return nil end
    end
    local previous = find(weapons, facts.previous)
    if usableGun(previous) then return (previous --[[@as PW.BotWeaponEntry]]).class end
    for _, entry in ipairs(weapons) do
        if usableGun(entry) then return entry.class end
    end
    for _, entry in ipairs(weapons) do
        if entry.kind == "melee" and lib.WeaponUsable(entry) then return entry.class end
    end
    return nil
end

function lib.WeaponGuard(intent, f, meleeRunning, throwing)
    if meleeRunning then return nil end
    local weapons = f.weapons or {}
    if usableGun(find(weapons, f.active)) then f.lastUsable = f.active end
    local own = f.guardWeapon
    if own ~= nil and intent.weapon ~= own then
        f.guardWeapon, own = nil, nil
    end
    if own ~= nil and (f.active == own or throwing) then
        intent.weapon, f.guardWeapon = nil, nil
        return nil
    end
    local pick = lib.UsableWeapon({ active = f.active, weapons = weapons, previous = f.lastUsable,
        throwing = throwing })
    if pick == nil or intent.weapon == pick then return nil end
    local wanted = find(weapons, intent.weapon)
    if own == nil and intent.weapon ~= f.active and wanted ~= nil and lib.WeaponUsable(wanted) then
        return nil -- Another writer's usable switch is on its way.
    end
    intent.weapon, f.guardWeapon = pick, pick
    return pick
end
