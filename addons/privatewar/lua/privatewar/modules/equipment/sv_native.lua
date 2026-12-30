-- Server-owned admission for addon SWEPs that implement their own controls and debit their own reserve.
local lib = PW.Equipment --[[@as PW.EquipmentLib]]
local stockWeapons = include("privatewar/modules/weapons_core/sh_hl2.lua") --[[@as PW.StockHL2Weapons]]

---@param wep Weapon
---@param ammo integer
---@return boolean
local function drawsReserve(wep, ammo)
    local name = (wep --[[@as table<string, any>]]).Ammo
    local stock = stockWeapons[wep:GetClass()]
    local stockAmmo = stock ~= nil and stock.ammo or nil
    -- An engine class can reach PlayerCanPickupWeapon before its live ammo indices have been assigned.
    return (stockAmmo ~= nil and game.GetAmmoID(stockAmmo) == ammo)
        or (isstring(name) and game.GetAmmoID(name) == ammo)
        or wep:GetPrimaryAmmoType() == ammo or wep:GetSecondaryAmmoType() == ammo
        or PW.Adapters.CallFor(wep, "GetAmmoType", wep) == ammo
end

function lib._NativeAmmoMatches(wep, ammo)
    local name = (wep --[[@as table<string, any>]]).Ammo
    if not isstring(name) then return false end
    local expected = game.GetAmmoID(ammo)
    local reported = wep:GetPrimaryAmmoType()
    return expected >= 0 and game.GetAmmoID(name) == expected and (reported < 0 or reported == expected)
end

function lib._NativeResourceFree(ply, entry)
    if not isentity(ply) or not IsValid(ply) or entry.ammo == nil then return false end
    local ammo = game.GetAmmoID(entry.ammo)
    if ammo < 0 then return false end
    for _, weapon in ipairs(ply:GetWeapons()) do
        if weapon ~= entry.nativeWeapon and IsValid(weapon) and drawsReserve(weapon, ammo) then return false end
    end
    return true
end

---@param ply Player
---@param wep Weapon
---@return PW.EquipmentLiveEntry?
local function boundEntry(ply, wep)
    if not isentity(ply) or not IsValid(ply) or not isentity(wep) or not IsValid(wep)
        or wep:GetOwner() ~= ply then return nil end
    local class = wep:GetClass()
    local slot, index = lib._WeaponEntry(ply, class)
    local entry = slot ~= nil and lib._Entry(ply, slot, index) or nil
    if entry == nil or not entry.native or entry.nativeWeapon ~= wep or not lib._EntryCurrent(ply, entry)
        or ply:GetWeapon(class) ~= wep then return nil end
    return entry
end

function lib.IsNativeOwned(ply, wep)
    return boundEntry(ply, wep) ~= nil
end

---@param ply Player
---@param wep Weapon
---@return PW.EquipmentLiveEntry?
local function usableNative(ply, wep)
    if PW._Match.phase == "LIVE" and PW._Match.abortReason ~= nil then return nil end
    local entry = boundEntry(ply, wep)
    if entry == nil or entry.busy or not entry.armed or not lib._Playable(ply, true) or entry.ammo == nil then
        return nil
    end
    -- The ordinary bot input writer does not own a native prime/release transaction.
    if ply:IsBot() and PW.Bot ~= nil and PW.Bot.Get(ply) ~= nil then return nil end
    if not lib._NativeResourceFree(ply, entry) or boundEntry(ply, wep) ~= entry or ply:GetActiveWeapon() ~= wep
        or not lib._NativeAmmoMatches(wep, entry.ammo) then return nil end
    return entry
end

function lib.CanUseNative(ply, wep, armed)
    local entry = usableNative(ply, wep)
    if entry == nil then return false end
    -- The integration separately proves its native detonator is armed. That action does not purchase a new throw.
    if armed == true or entry.infinite then return true end
    local ammo = assert(entry.ammo)
    return lib._NativeCount(ply, wep, ammo) == entry.count
        and lib._CanUse(entry, assert(PW._Equipment).clock(), lib.Cooldown)
end

function lib.RecordNativeUse(ply, wep)
    local entry = usableNative(ply, wep)
    if entry == nil or entry.infinite then return false end
    local count = lib._NativeCount(ply, wep, assert(entry.ammo))
    -- Native providers report after a one-unit debit, even when a remaining charge moved into the clip.
    -- This does not write ammo. Replaying the notification cannot schedule another refill.
    if count ~= entry.count - 1 then return false end
    entry.count, entry.last = count, assert(PW._Equipment).clock()
    lib._SyncRestock(ply, entry)
    lib._Publish(ply, entry)
    return true
end

---@param ply Player
---@param entry PW.EquipmentLiveEntry
---@return Weapon?
local function reserveOwner(ply, entry)
    local sw = entry.nativeWeapon
    if sw ~= nil and IsValid(sw) and sw:GetOwner() == ply then return sw end
end

---@param ply Player
---@param ammo integer
---@return boolean
function lib._NativeAmmoReserved(ply, ammo)
    for _, entry in pairs(lib._Entries(ply) or {}) do
        if entry.native and entry.ammo ~= nil and game.GetAmmoID(entry.ammo) == ammo
            and reserveOwner(ply, entry) ~= nil then return true end
    end
    return false
end

function lib._NativePickupConflict(ply, wep)
    for _, entry in pairs(lib._Entries(ply) or {}) do
        if entry.native and entry.ammo ~= nil then
            local owned = reserveOwner(ply, entry)
            if owned ~= nil and owned ~= wep and drawsReserve(wep, game.GetAmmoID(entry.ammo)) then return true end
        end
    end
    return false
end
