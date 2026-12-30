-- Observe ARC9's public grenade events; the original SWEP remains the only thrower.
local arc9, module = PW.Arc9, MODULE
local sonar, rock = "arc9_go_nade_sonar", "arc9_go_nade_rock"
local profiles = arc9._EquipmentProfiles()

if arc9._CleanupEquipment ~= nil then arc9._CleanupEquipment() end

---@class PW.Arc9NativeThrow
---@field owner Player
---@field class string
---@field allowed boolean
---@field remoteWeapon? Weapon
---@field remoteRef? PW.EquipmentEntryRef
---@field remoteDevice? Entity

---@type table<Weapon, PW.Arc9NativeThrow>
local pending = setmetatable({}, { __mode = "k" })
---@type table<Weapon, boolean>
local ambiguous = setmetatable({}, { __mode = "k" })
---@type table<Entity, PW.Arc9NativeThrow>
local projectiles = {}
---@type table<Player, PW.EquipmentEntryRef>
local sonarSources = {}

---@param wep Weapon?
---@return string?
local function curated(wep)
    if wep == nil or not isentity(wep) or not IsValid(wep) or not wep:IsWeapon() then return nil end
    local class = wep:GetClass()
    return profiles[class] ~= nil and class or nil
end

---@param wep PW.Arc9Weapon
---@param class string
---@return boolean
local function liveProfile(wep, class)
    if not arc9._EquipmentAvailable() or wep.ARC9 ~= true or not isfunction(wep.GetProcessedValue)
        or not isfunction(wep.GetValue) or not isfunction(wep.GetInfiniteAmmo)
        or wep:GetInfiniteAmmo() ~= (class == rock) then return false end
    local ammo = class == "arc9_fas_claymore" and "slam" or class
    -- ARC9 reads the processed resource to test availability but the raw stat to debit BottomlessClip ammo.
    if wep:GetProcessedValue("Ammo") ~= ammo or wep:GetValue("Ammo") ~= ammo
        or wep:GetProcessedValue("BottomlessClip", true) ~= true
        or wep:GetProcessedValue("AmmoPerShot") ~= 1 then return false end
    if class == sonar then
        return arc9._SonarPreflight ~= nil and arc9._SonarPreflight(wep) == true
    end
    return wep:GetProcessedValue("ShootEnt") == profiles[class].projectile
end

---@param owner Player
---@param wep PW.Arc9Weapon
---@param class string
---@param armed? boolean
---@return boolean
local function canUse(owner, wep, class, armed)
    local lib = PW.Equipment
    return lib ~= nil and lib.CanUseNative ~= nil and IsValid(owner) and owner:IsPlayer()
        and lib.CanUseNative(owner, wep, armed) and liveProfile(wep, class)
end

---@param owner? Player
---@param class? string
function arc9._CleanupEquipment(owner, class)
    for ent, throw in pairs(projectiles) do
        if (owner == nil or owner == throw.owner) and (class == nil or class == throw.class) then
            projectiles[ent] = nil
            if IsValid(ent) then ent:Remove() end
        end
    end
    for wep, throw in pairs(pending) do
        if (owner == nil or owner == throw.owner) and (class == nil or class == throw.class) then
            pending[wep] = nil
            ambiguous[wep] = true
        end
    end
    if class ~= nil and class ~= sonar then return end
    local retire = PW.Streaks ~= nil and PW.Streaks.RetireRevealSource or nil
    for ply, ref in pairs(sonarSources) do
        if owner == nil or ply == owner then
            sonarSources[ply] = nil
            if retire ~= nil then retire(ref) end
        end
    end
end

---@param owner Player
---@return boolean
local function mayReveal(owner)
    return IsValid(owner) and owner:Alive() and owner:GetObserverMode() == OBS_MODE_NONE
        and not owner:GetNW2Bool("pw_spectating", false)
        and PW.Match ~= nil and PW.Match.GetPhase() == "LIVE"
        and (PW.MatchIntro == nil or not PW.MatchIntro.Freezes(owner))
        and PW.Ask("PW_CanUseLoadoutKind", owner, "equipment") ~= false
end

---@param owner Player
---@return PW.Arc9SonarAuthority?, PW.EquipmentEntryRef?
local function sonarAuthority(owner)
    local lib = PW.Equipment
    if lib == nil or lib.EntryRef == nil then return nil end
    local slot, index = lib._WeaponEntry(owner, sonar)
    if slot == nil then return nil end
    local ref = lib.EntryRef(owner, slot, index)
    if ref == nil then return nil end
    return function()
        local current = PW.Equipment
        return current ~= nil and current == lib and current.EntryRef ~= nil
            and mayReveal(owner) and current.EntryRef(owner, slot, index) == ref and arc9._EquipmentAvailable()
    end, ref
end

---@param wep PW.Arc9Weapon
---@param class string
---@param owner Player
---@return boolean
local function recordUse(wep, class, owner)
    local lib = PW.Equipment
    if lib == nil or lib.IsNativeOwned == nil or not IsValid(owner) or not owner:IsPlayer()
        or not lib.IsNativeOwned(owner, wep) or not liveProfile(wep, class) then return false end
    if class == rock then return canUse(owner, wep, class) end
    return lib.RecordNativeUse ~= nil and lib.RecordNativeUse(owner, wep)
end

---@param owner Player
---@param wep Weapon
---@return PW.EquipmentEntryRef?
local function remoteEntry(owner, wep)
    local lib = PW.Equipment
    if lib == nil or lib.EntryRef == nil or lib.IsNativeOwned == nil or not lib.IsNativeOwned(owner, wep) then
        return nil
    end
    local slot, index = lib._WeaponEntry(owner, wep:GetClass())
    if slot ~= nil then return lib.EntryRef(owner, slot, index) end
end

function arc9._EquipmentRemoteOwned(owner, wep, device)
    local throw = projectiles[device]
    if throw == nil or throw.owner ~= owner or throw.remoteWeapon ~= wep or throw.remoteDevice ~= device
        or throw.remoteRef == nil then return false end
    local holder = device:GetOwner()
    if holder ~= owner and holder ~= NULL then
        -- ARC9 can clear parental/collision ownership; never accept an observed foreign transfer back as NULL.
        throw.remoteDevice = nil
        return false
    end
    return remoteEntry(owner, wep) == throw.remoteRef
end

-- Authority hooks stay in place when ARC9 integration is disabled, to fail closed until inventory is retired.
hook.Add("PlayerCanPickupWeapon", "PW.Arc9Equipment.Pickup", function(ply, wep)
    local class = curated(wep)
    if class == nil then return end
    local lib = PW.Equipment
    local registry = PW.Registries.equipment
    local item = (registry ~= nil and registry.Get(class) or nil) --[[@as PW.EquipmentItem?]]
    if not arc9._EquipmentAvailable() or item == nil or not item:IsValid() or item.Weapon ~= class
        or lib == nil or lib._IsGrantingWeapon == nil or not lib._IsGrantingWeapon(ply, class) then return false end
end)

hook.Add("ARC9_HookP_BlockFire", "PW.Arc9Equipment.BlockFire", function(weapon)
    local class = curated(weapon)
    if class == nil then return end
    local wep = weapon --[[@as PW.Arc9Weapon]]
    if not canUse(wep:GetOwner() --[[@as Player]], wep, class) then return true end
end)

hook.Add("PlayerSwitchWeapon", "PW.Arc9Equipment.SonarPreflight", function(_, _, new)
    if curated(new) == sonar and (arc9._SonarPreflight == nil or not arc9._SonarPreflight(new)) then return true end
end)

hook.Add("ARC9_Hook_GrenadeThrown", "PW.Arc9Equipment.Thrown", function(weapon)
    local class = curated(weapon)
    if class == nil then return end
    local wep = weapon --[[@as PW.Arc9Weapon]]
    local owner = wep:GetOwner() --[[@as Player]]
    -- The native batch event has no throw ID. Never associate overlapping batches with an authorization.
    if pending[wep] ~= nil then ambiguous[wep] = true end
    local accepted = recordUse(wep, class, owner) and not ambiguous[wep]
    if class == sonar then
        local acceptSonar = arc9._SonarThrow
        ---@type PW.Arc9SonarAuthority?
        local eligible
        ---@type PW.EquipmentEntryRef?
        local ref
        if accepted then eligible, ref = sonarAuthority(owner) end
        accepted = acceptSonar ~= nil and acceptSonar(wep, owner, eligible, ref) == true and eligible ~= nil
        if accepted and ref ~= nil then sonarSources[owner] = ref end
    end
    local behavior = profiles[class].behavior
    local ref = accepted and (behavior == "remote" or behavior == "remote_trap") and remoteEntry(owner, wep) or nil
    pending[wep] = { owner = owner, class = class, allowed = accepted,
        remoteRef = ref, remoteWeapon = ref ~= nil and wep or nil }
end)

---@param ent Entity
local function forget(ent)
    projectiles[ent] = nil
end

hook.Add("ARC9_Hook_GrenadeCreated", "PW.Arc9Equipment.Created", function(weapon, batch)
    local class = curated(weapon)
    if class == nil or not istable(batch) then return end
    local wep = weapon --[[@as PW.Arc9Weapon]]
    local owner = wep:GetOwner()
    local throw = pending[wep]
    pending[wep] = nil
    local acceptSonar = arc9._SonarCreated
    local accepted = class ~= sonar or (acceptSonar ~= nil and acceptSonar(wep, batch) == true)
    for _, ent in ipairs(batch --[[@as Entity[] ]]) do
        if not isentity(ent) or not IsValid(ent) or ent:GetOwner() ~= owner then continue end
        if not accepted or throw == nil or not throw.allowed or throw.owner ~= owner
            or (class ~= sonar and ent:GetClass() ~= profiles[class].projectile) then
            ent:Remove()
        else
            projectiles[ent] = throw
            if throw.remoteRef ~= nil and remoteEntry(throw.owner, wep) == throw.remoteRef
                and isfunction(wep.GetDetonatorEntity) and wep:GetDetonatorEntity() == ent then
                throw.remoteDevice = ent
            end
            ent:CallOnRemove("PW.Arc9Equipment", forget)
        end
    end
end)

---@param owner Player
---@return boolean
local function hasCuratedQuick(owner)
    for _, held in ipairs(owner:GetWeapons() --[[@as PW.Arc9Weapon[] ]]) do
        if held.IsQuickGrenade and curated(held) ~= nil then return true end
    end
    return false
end

---@param wep PW.Arc9Weapon
local function cancelPrime(wep)
    if isfunction(wep.GetGrenadePrimed) and wep:GetGrenadePrimed() and isfunction(wep.SetGrenadePrimed) then
        wep:SetGrenadePrimed(false)
    end
end

---@param owner Player
---@param cmd CUserCmd
local function filterInput(owner, cmd)
    local wep = owner:GetActiveWeapon() --[[@as PW.Arc9Weapon]]
    local class = curated(wep)
    -- ARC9 quick deploy can prime or TouchOff without its BlockFire hook. Do not intercept ordinary gear.
    if cmd:KeyDown(IN_GRENADE1) and hasCuratedQuick(owner) then cmd:RemoveKey(IN_GRENADE1) end
    if class == nil then return end
    local primed = isfunction(wep.GetGrenadePrimed) and wep:GetGrenadePrimed()
    local armed = isfunction(wep.GetDetonatorEntity) and IsValid(wep:GetDetonatorEntity())
    if not (primed or armed) then return end
    if (not armed or arc9._EquipmentArmed(wep)) and canUse(owner, wep, class, armed) then return end
    -- Masking attack alone would release a primed grenade. Cancel prime before forwarding the command.
    if primed then cancelPrime(wep) end
    cmd:RemoveKey(IN_ATTACK)
    cmd:RemoveKey(IN_ATTACK2)
end
hook.Add("StartCommand", "PW.Arc9Equipment.Input", filterInput)

local function cancelAllPrimes()
    for _, owner in ipairs(player.GetAll()) do
        local wep = owner:GetActiveWeapon() --[[@as PW.Arc9Weapon]]
        if curated(wep) ~= nil then cancelPrime(wep) end
    end
end

local function endPlay()
    cancelAllPrimes()
    arc9._CleanupEquipment()
end

PW.HookFor(module, "PW_IntroFreezeStart", cancelAllPrimes)
PW.HookFor(module, "PW_RoundEnd", endPlay)
PW.HookFor(module, "PW_MatchEnd", endPlay)
PW.HookFor(module, "PW_EquipmentRevoked", function(_, owner) arc9._CleanupEquipment(owner) end)
PW.HookFor(module, "PlayerDisconnected", function(_, owner) arc9._CleanupEquipment(owner) end)

hook.Add("PW_EntityDisabled", "PW.Arc9Equipment.Cleanup", function(kind, id)
    if (kind == "modules" and id == "arc9") or (kind == "weapon_adapters" and id == "arc9") then
        endPlay()
    elseif kind == "equipment" and profiles[id] ~= nil then
        arc9._CleanupEquipment(nil, id)
    end
end)
