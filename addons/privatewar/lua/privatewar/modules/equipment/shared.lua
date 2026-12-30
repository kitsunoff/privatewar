-- Equipment module (T-4.5; 05-loadout.md d.11: equipment is an item in a slot, its behaviour belongs to the item).
-- Shared and pure: the slots lethal and tactical (declared in the loadout module, kind equipment, an action key
-- each), the counts, the use rule and the slot keys; the grenade rules are sh_grenades.lua (T-11.4: grenades are
-- inventory SWEPs). Server state, spawn and death hooks and the grenade SWEPs' glue are init.lua; the key handling
-- (select a grenade SWEP or request weapon-less use) is cl_init.lua; the items are lua/privatewar/equipment/.
--
-- The slot keys select the grenade SWEP on the client (input.SelectWeapon) and the SWEP throws on release.
-- Ordinary weapon-less input keeps its two-bit request. Remapped input carries a physical position and the
-- current server generation. The extended inventory projection is private to the owner.
--
-- Decisions of the lane agent:
--   1. Keys: lethal G (the design), tactical 4 (the design; F stays the flashlight). Each slot also has a console
--      command (the slot's key field: pw_lethal, pw_tactical) for players who bind keys themselves; the default
--      physical keys are client ConVars pw_key_lethal and pw_key_tactical.
--   2. A use (a thrown grenade) costs one count; OnUse returning false refuses the use (count kept). One use per
--      slot per Cooldown.
--   3. Equipment is spent on death and refilled on spawn (CoD rule); items are instances living one life.

MODULE.Name = "Equipment"

local lib = (rawget(PW, "Equipment") or {}) --[[@as PW.EquipmentLib]]
PW.Equipment = lib

lib.Slots = { "lethal", "tactical" }
lib.Keys = {
    lethal = { command = "pw_lethal", convar = "pw_key_lethal", default = "g" },
    tactical = { command = "pw_tactical", convar = "pw_key_tactical", default = "4" }
}
lib.Cooldown = 0.75
lib._StateNet, lib._PositionNet = "pw_equipment_state_v2", "pw_equipment_use_v2"

---@type table<string, string>
local itemKeys = {}
---@type table<string, string>
local countKeys = {}
for _, slot in ipairs(lib.Slots) do
    itemKeys[slot], countKeys[slot] = "pw_eq_" .. slot, "pw_eqn_" .. slot
end

function lib._ItemKey(slot)
    return itemKeys[slot] or ("pw_eq_" .. slot)
end

function lib._CountKey(slot)
    return countKeys[slot] or ("pw_eqn_" .. slot)
end

function lib._EntryKey(slot, index)
    if slot ~= "lethal" and slot ~= "tactical" then return nil end
    if index == nil or index == 1 then return slot end
    if index == 2 then return slot .. "2" end
end

function lib._PositionOf(layout, position)
    if position ~= 1 and position ~= 2 then return nil end
    local slot = lib.Slots[position]
    if layout == 1 then return "lethal", position end
    if layout == 2 then return "tactical", position end
    return slot, 1
end

function lib.Position(ply, position)
    return lib._PositionOf(lib._Layout(ply), position)
end

function lib._WeaponEntry(ply, class)
    for position = 1, 2 do
        local slot, index = lib.Position(ply, position)
        if slot ~= nil and lib._ItemWeapon(lib.Item(ply, slot, index)) == class then return slot, index end
    end
end

function lib._Refill(def)
    local count = def.Count
    if not isnumber(count) or count ~= count or count == math.huge then return 0 end
    return math.max(0, math.floor(count --[[@as number]]))
end

function lib._CanUse(entry, now, cooldown)
    if entry.count < 1 then return false, "empty" end
    local instance = entry.instance
    if instance == nil or not instance:IsValid() then return false, "invalid" end
    if now - entry.last < cooldown then return false, "cooldown" end
    return true
end

function lib._KeySlot(button, codes)
    if button == nil or button == KEY_NONE then return nil end
    for _, slot in ipairs(lib.Slots) do
        if codes[slot] == button then return slot end
    end
    return nil
end

function lib._KeyAction(itemId, weaponClass, count)
    if itemId == nil or count < 1 then return nil end
    if weaponClass ~= nil then return "select" end
    return "use"
end

---@param ply Player
---@param class string
---@param def PW.EquipmentItem?
---@return boolean
local function emptySelection(ply, class, def)
    if ply.GetWeapon == nil then return false end
    local wep = ply:GetWeapon(class)
    if not IsValid(wep) or wep:GetClass() ~= class or wep:GetOwner() ~= ply then return false end
    if def ~= nil and def.NativeAmmo ~= nil and SERVER and not lib.IsNativeOwned(ply, wep) then return false end
    ---@type (fun(owned: Weapon): boolean)?
    local available
    if def ~= nil and def.NativeAmmo ~= nil then available = def.CanSelectEmpty
    else available = (wep --[[@as table<string, any>]]).PWCanSelectEmpty --[[@as (fun(owned: Weapon): boolean)?]] end
    if available == nil or not isfunction(available) then return false end
    local ok, result = pcall(available, wep)
    return ok and result == true
end

function lib._PositionAction(ply, position)
    local slot, index = lib.Position(ply, position)
    if slot == nil then return nil end
    local id = lib.Item(ply, slot, index)
    if id == nil then return nil end
    local def = lib._Lookup(id)
    if CLIENT and def == nil then return nil end
    local entry = SERVER and lib._Entry(ply, slot, index) or nil
    local class = entry ~= nil and entry.weapon or lib._WeaponOf(def)
    local count = lib.Count(ply, slot, index)
    if count == 0 and class ~= nil and emptySelection(ply, class, def) then return "select", class end
    return lib._KeyAction(id, class, count), class
end

function lib._DeclareSlots()
    local loadout = rawget(PW, "Loadout") --[[@as PW.LoadoutLib?]]
    if loadout == nil then return end
    for _, slot in ipairs(lib.Slots) do
        loadout.DeclareSlot(slot, { kind = "equipment", filter = { slot }, key = lib.Keys[slot].command,
            label = "#pw.slot." .. slot })
    end
end

-- The loadout module loads after this one (modules load by id): declare again once every registry is loaded.
lib._DeclareSlots()

function MODULE:PW_RegistriesLoaded()
    lib._DeclareSlots()
end

if SERVER then AddCSLuaFile("privatewar/modules/equipment/sh_grenades.lua") end
include("privatewar/modules/equipment/sh_grenades.lua")

if CLIENT then
    ---@alias PW.EquipmentView table<string, { id: string, count: integer, cap: integer, due: number? }>
    ---@type PW.EquipmentView
    local view = {}
    ---@type integer?, integer
    local generation, layout = nil, 0
    local haveView = false

    net.Receive(lib._StateNet, function()
        local token, mapping = net.ReadUInt(32), net.ReadUInt(2)
        ---@type PW.EquipmentView
        local nextView = {}
        for position = 1, 2 do
            if not net.ReadBool() then continue end
            local slot, index = lib._PositionOf(mapping, position)
            local id, count, cap = net.ReadString(), net.ReadUInt(8), net.ReadUInt(8)
            local due = net.ReadBool() and net.ReadFloat() or nil
            local key = slot ~= nil and lib._EntryKey(slot, index) or nil
            if key ~= nil then nextView[key] = { id = id, count = count, cap = cap, due = due } end
        end
        generation, layout, view, haveView = token ~= 0 and token or nil, mapping, nextView, true
    end)

    function MODULE:PW_PhaseChanged(phase)
        if phase ~= "LIVE" then generation, layout, view = nil, 0, {} end
    end

    function lib._Layout(ply) return ply == LocalPlayer() and layout or 0 end
    function lib._Generation(ply) return ply == LocalPlayer() and generation or nil end

    ---@param ply Player
    ---@param slot string
    ---@param index integer?
    local function localEntry(ply, slot, index)
        local key = ply == LocalPlayer() and lib._EntryKey(slot, index) or nil
        return key ~= nil and view[key] or nil
    end

    function lib.Item(ply, slot, index)
        if ply ~= LocalPlayer() then return nil end
        local entry = localEntry(ply, slot, index)
        if entry ~= nil then return entry.id end
        if haveView or lib._EntryKey(slot, index) ~= slot then return nil end
        local id = ply:GetNW2String(lib._ItemKey(slot), "")
        if id == "" then return nil end
        return id
    end

    ---@param ply Player
    ---@param def PW.EquipmentItem?
    ---@return integer?
    local function heldCount(ply, def)
        local class = lib._WeaponOf(def)
        if class == nil or not ply:HasWeapon(class) then return nil end
        local nativeAmmo = def ~= nil and def.NativeAmmo or nil
        if nativeAmmo ~= nil then
            local wep = ply:GetWeapon(class)
            return IsValid(wep) and lib._NativeCount(ply, wep, nativeAmmo) or nil
        end
        local ammo = lib._AmmoOf(class)
        return ammo ~= nil and ply:GetAmmoCount(ammo) or nil
    end

    function lib.Count(ply, slot, index)
        local id = lib.Item(ply, slot, index)
        if id == nil then return 0 end
        local def = lib._Lookup(id)
        if def ~= nil and def.NativeInfinite == true then return 1 end
        local count = heldCount(ply, def)
        if count ~= nil then return count end
        local entry = localEntry(ply, slot, index)
        return entry ~= nil and entry.count or ply:GetNW2Int(lib._CountKey(slot), 0)
    end

    function lib.Capacity(ply, slot, index)
        local entry = localEntry(ply, slot, index)
        return entry ~= nil and entry.cap or lib.Count(ply, slot, index)
    end

    function lib.Deadline(ply, slot, index)
        local entry = localEntry(ply, slot, index)
        return entry ~= nil and entry.due or nil
    end
end
