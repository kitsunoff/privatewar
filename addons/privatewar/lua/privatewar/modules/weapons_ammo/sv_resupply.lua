-- Existing weapons and ordinary primary reserve only; never the spawn Give path.
local lib = PW.WeaponAmmo --[[@as PW.WeaponAmmoLib]]
local module = MODULE

---@param wep Weapon
---@param owner Player
---@return boolean
local function owned(wep, owner)
    return IsValid(wep) and wep:IsWeapon() and wep:GetOwner() == owner
end

---@param ammo integer
---@return boolean
local function ordinary(ammo)
    if ammo < 0 then return false end
    local name = game.GetAmmoName(ammo)
    if name == nil then return false end
    local equipment = rawget(PW, "Equipment") --[[@as PW.EquipmentLib?]]
    for _, excluded in ipairs(equipment ~= nil and equipment.AmmoTypes or { "pw_frag", "pw_flash" }) do
        if string.lower(name) == string.lower(excluded) then return false end
    end
    return true
end

function lib.Resupply(ply, weapons, opts)
    if not module:IsValid() or not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return {} end
    local options = opts or {}
    ---@type PW.ResupplyEntry[]
    local entries = {}
    for i, wep in ipairs(weapons) do
        if i > 64 then break end
        if owned(wep, ply) and (wep --[[@as table]]).PWGrenade ~= true then
            local ammo = PW.Adapters.CallFor(wep, "GetAmmoType", wep)
            local capacity = select(2, PW.Adapters.CallFor(wep, "GetClip", wep))
            if isnumber(ammo) and ordinary(ammo) and isnumber(capacity) then
                entries[#entries + 1] = { ammo = ammo, capacity = capacity, reserve = ply:GetAmmoCount(ammo) }
            end
        end
    end
    local plan = lib._ResupplyPlan(entries, options.fraction or 1, options.maxMagazines or 3)
    for ammo, amount in pairs(plan) do ply:SetAmmo(ply:GetAmmoCount(ammo) + amount, ammo) end
    return plan
end

---The gun a bullet-like projectile records as its firing weapon (MW Base field `Weapon`), when the projectile is a
---non-weapon entity owned by owner; nil otherwise. No guess from the held weapon (design/05-loadout.md d.16).
---@param inflictor Entity
---@param owner Player
---@return Weapon?
local function firingWeapon(inflictor, owner)
    if not IsValid(inflictor) or inflictor == owner or inflictor:IsWeapon() or inflictor:IsPlayer() then return nil end
    if inflictor:GetOwner() ~= owner then return nil end
    local gun = (inflictor --[[@as table<string, any>]]).Weapon --[[@as any]]
    if (istable(gun) or isentity(gun)) and IsValid(gun) and isfunction(gun.IsWeapon) and gun:IsWeapon() then
        return gun --[[@as Weapon]]
    end
    return nil
end

function lib.DamageWeapon(owner, dmg, opts)
    local streaks = rawget(PW, "Streaks") --[[@as PW.StreaksLib?]]
    if streaks ~= nil and streaks.IsDamage ~= nil and streaks.IsDamage() then return nil, false end
    if not IsValid(owner) or not owner:IsPlayer() or dmg == nil then return nil, false end
    local projectiles = opts ~= nil and opts.projectiles == true
    local inflictor = dmg:GetInflictor()
    local weapon = inflictor ~= owner and IsValid(inflictor) and inflictor:IsWeapon()
    local mask = bit.bor(DMG_BULLET, DMG_BUCKSHOT, DMG_CLUB, DMG_SLASH)
    if projectiles then mask = bit.bor(mask, DMG_SNIPER) end
    local direct = isfunction(dmg.IsDamageType)
        and dmg:IsDamageType(mask)
        and not dmg:IsDamageType(bit.bor(DMG_BLAST, DMG_BURN, DMG_FALL))
    local active = direct and inflictor == owner and owner:GetActiveWeapon() or nil
    local firing = projectiles and not weapon and firingWeapon(inflictor, owner) or nil
    local kind, eligible = lib._DamageSource({
        weapon = weapon, owned = weapon and owned(inflictor --[[@as Weapon]], owner),
        grenade = weapon and (inflictor --[[@as table]]).PWGrenade == true,
        playerInflictor = inflictor == owner, active = active ~= nil and owned(active, owner), direct = direct,
        projectile = firing ~= nil, firingOwned = firing ~= nil and owned(firing, owner),
        firingActive = firing ~= nil and owner:GetActiveWeapon() == firing,
        firingGrenade = firing ~= nil and (firing --[[@as table]]).PWGrenade == true
    })
    if kind == "weapon" then return inflictor --[[@as Weapon]], eligible end
    if kind == "active" then return active, eligible end
    if kind == "projectile" then return firing, eligible end
    return nil, false
end
