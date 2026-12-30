-- Admit only reviewed original ARC9 grenade classes. ARC9 owns their animations, ammo debit and entities.
local arc9, module = PW.Arc9, MODULE
local sonar, rock = "arc9_go_nade_sonar", "arc9_go_nade_rock"

---@type table<string, PW.Arc9EquipmentProfile>
local profiles = {
    arc9_fas_claymore = { category = "lethal", behavior = "remote_trap", projectile = "fas_nade_claymore_thrown" },
    arc9_fas_flare = { category = "lethal", behavior = "support_fire", projectile = "fas_nade_flare_thrown" },
    arc9_fas_m18 = { category = "tactical", behavior = "throw", projectile = "fas_nade_m18_thrown" },
    arc9_fas_m67 = { category = "lethal", behavior = "throw", projectile = "fas_nade_m67_thrown" },
    arc9_fas_m84 = { category = "tactical", behavior = "throw", projectile = "fas_nade_m84_thrown" },
    arc9_go_nade_breach = { category = "lethal", behavior = "remote", projectile = "arc9_gsr_breach" },
    arc9_go_nade_c4 = { category = "lethal", behavior = "timed_place", projectile = "arc9_gsr_c4_ent" },
    arc9_go_nade_claymores = { category = "lethal", behavior = "trap", projectile = "arc9_gsr_thrownclaymore" },
    arc9_go_nade_decoy = { category = "tactical", behavior = "throw", projectile = "arc9_gsr_throwndecoy" },
    arc9_go_nade_flashbang = { category = "tactical", behavior = "throw", projectile = "arc9_gsr_thrownflash" },
    arc9_go_nade_frag = { category = "lethal", behavior = "throw", projectile = "arc9_gsr_thrownfrag" },
    arc9_go_nade_incendiary = { category = "lethal", behavior = "throw", projectile = "arc9_gsr_thrownincen" },
    arc9_go_nade_landmines = { category = "lethal", behavior = "trap", projectile = "arc9_gsr_thrownlandmines" },
    arc9_go_nade_mines = { category = "tactical", behavior = "trap", projectile = "arc9_gsr_thrownbumpmine" },
    arc9_go_nade_molotov = { category = "lethal", behavior = "throw", projectile = "arc9_gsr_thrownmolotov" },
    arc9_go_nade_rock = { category = "lethal", behavior = "throw", projectile = "arc9_gsr_thrownrock" },
    arc9_go_nade_smoke = { category = "tactical", behavior = "throw", projectile = "arc9_gsr_thrownsmoke" },
    arc9_go_nade_sonar = { category = "tactical", behavior = "reveal", projectile = "arc9_gsr_thrownsonar" }
}

function arc9._EquipmentProfiles()
    return table.Copy(profiles)
end

---@param class string
---@return string
local function ammoFor(class)
    -- FAS Claymore uses the stock SLAM pool. The equipment owner rejects simultaneous inventory aliases.
    return class == "arc9_fas_claymore" and "slam" or class
end

---@param profile PW.Arc9EquipmentProfile
---@return boolean
local function isRemote(profile)
    return profile.behavior == "remote" or profile.behavior == "remote_trap"
end

function arc9._EquipmentArmed(wep)
    local grenade = wep --[[@as PW.Arc9Weapon]]
    local profile = IsValid(grenade) and profiles[grenade:GetClass()] or nil
    if profile == nil or not isRemote(profile) or not isfunction(grenade.GetDetonatorEntity) then return false end
    local owner = grenade:GetOwner()
    local ent = grenade:GetDetonatorEntity()
    if not IsValid(owner) or not IsValid(ent) or ent:GetClass() ~= profile.projectile then return false end
    if SERVER then
        return arc9._EquipmentRemoteOwned ~= nil and arc9._EquipmentRemoteOwned(owner --[[@as Player]], wep, ent)
    end
    local holder = ent:GetOwner()
    return owner == LocalPlayer() and (holder == owner or holder == NULL)
end

function arc9._EquipmentOffer(class, source)
    local profile, swep = profiles[class], source.swep
    if profile == nil or swep == nil or not (source.baseAvailable and source.adapterEnabled and source.nadeBase
        and source.ammoRegistered and source.projectileRegistered) then return nil end
    if swep.Spawnable ~= true or swep.Throwable ~= true or swep.AdminOnly == true or swep.NotAWeapon == true then
        return nil
    end
    local ammo, infinite = ammoFor(class), class == rock
    if swep.Ammo ~= ammo or swep.ShootEnt ~= profile.projectile or (swep.InfiniteAmmo == true) ~= infinite
        or (swep.Detonator == true) ~= isRemote(profile) then return nil end
    if class == sonar and source.sonarSafe ~= true then return nil end

    local name = isstring(swep.PrintName) and swep.PrintName ~= "" and swep.PrintName or class
    return {
        ClassName = class, Name = name .. " [ARC9]", Count = 1, Category = profile.category, Weapon = class,
        NativeAmmo = ammo, NativeInfinite = infinite, Refillable = not infinite, BotThrowable = false,
        CanSelectEmpty = isRemote(profile) and arc9._EquipmentArmed or nil,
        OnUse = function() return false end
    } --[[@as PW.EquipmentItem]]
end

function arc9._EquipmentAvailable()
    if rawget(_G, "ARC9") == nil or not module:IsValid() then return false end
    local adapter = PW.WeaponAdapters.Get("arc9") --[[@as PW.Adapter?]]
    return adapter ~= nil and adapter:IsValid() and PW.Adapters.Call(adapter, "IsAvailable") == true
end

function arc9._RegisterEquipment()
    local registry = PW.Registries.equipment
    if registry == nil or PW.Equipment == nil or not arc9._EquipmentAvailable() then return end
    local registerSonar = arc9._RegisterSonar
    local sonarSafe = registerSonar ~= nil and registerSonar() == true
    for class, profile in pairs(profiles) do
        if weapons.GetStored(class) == nil or not weapons.IsBasedOn(class, "arc9_base_nade") then continue end
        local def = arc9._EquipmentOffer(class, {
            baseAvailable = true, adapterEnabled = true, nadeBase = true,
            ammoRegistered = game.GetAmmoID(ammoFor(class)) >= 0,
            projectileRegistered = scripted_ents.GetStored(profile.projectile) ~= nil,
            sonarSafe = sonarSafe, swep = weapons.Get(class) --[[@as table<string, any>?]]
        })
        if def == nil then continue end
        if class == sonar and SERVER then
            def.OnUnequip = function(_, owner) arc9._CleanupEquipment(owner, sonar) end
        end
        registry.Register(def, class, { soft = true })
    end
end

if CLIENT then
    function MODULE:PW_WeaponsLoaded() arc9._RegisterEquipment() end
else
    include("privatewar/modules/arc9/sv_equipment.lua")
end
