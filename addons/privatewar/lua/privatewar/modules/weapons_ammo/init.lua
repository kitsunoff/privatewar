-- Weapon ammo module, server glue (T-3.4). Thin wrapper around the pure arithmetic of shared.lua: the engine calls
-- (Give, SetClip1, SetAmmo) and the adapter calls are here.

local lib = PW.WeaponAmmo --[[@as PW.WeaponAmmoLib]]
local hl2 = include("privatewar/modules/weapons_core/sh_hl2.lua") --[[@as PW.StockHL2Weapons]]

include("privatewar/modules/weapons_ammo/sv_resupply.lua")

function lib._GiveDeferred(ply, class)
    if not IsValid(ply) or not isstring(class) then return nil end
    -- An unknown class can terminate the engine in Give. Stock HL2 weapons are not registered Lua SWEPs.
    local stock = hl2[class]
    if stock == nil and weapons.GetStored(class) == nil then return nil end
    if ply:HasWeapon(class) then return nil end
    local equipment = PW.Equipment
    local ammo = stock ~= nil and stock.ammo or nil
    if ammo ~= nil and equipment ~= nil and equipment._NativeAmmoReserved ~= nil
        and equipment._NativeAmmoReserved(ply, game.GetAmmoID(ammo)) then return nil end
    if PW.Playlist ~= nil and PW.Playlist._CanPickupWeapon(class, ply, nil, true) == false then return nil end
    -- bNoAmmo: the engine gives no default ammo; the adapter then stops what the base gives on its own.
    local wep = ply:Give(class, true)
    if not IsValid(wep) or (isentity(wep) and wep:GetOwner() ~= ply) then return nil end
    PW.Adapters.CallFor(wep, "SuppressDefaultAmmo", wep)
    return wep
end

function lib._Provision(ply, wep, opts)
    if not IsValid(ply) or not IsValid(wep) or wep:GetOwner() ~= ply then return end
    local equipment = PW.Equipment
    if equipment ~= nil and equipment.IsNativeOwned ~= nil and equipment.IsNativeOwned(ply, wep) then return end
    ---@type number?
    local capacity = select(2, PW.Adapters.CallFor(wep, "GetClip", wep))
    local clipSize = isnumber(capacity) and capacity or 0
    if clipSize > 0 then wep:SetClip1(clipSize) end
    local ammoType = PW.Adapters.CallFor(wep, "GetAmmoType", wep)
    if isnumber(ammoType) and ammoType >= 0 then
        if equipment ~= nil and equipment._NativeAmmoReserved ~= nil
            and equipment._NativeAmmoReserved(ply, ammoType) then return end
        local magazines = (opts ~= nil and opts.magazines) or lib._Magazines()
        -- Absolute: whatever the base left behind is replaced, not added to.
        ply:SetAmmo(lib._ReserveFor(clipSize, magazines), ammoType)
    end
end

function lib.Give(ply, class, opts)
    local wep = lib._GiveDeferred(ply, class)
    if wep == nil then return nil end
    lib._Provision(ply, wep, opts)
    return wep
end
