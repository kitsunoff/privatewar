-- Preserve the native SWEP and inherit the launched model, collision, arming and fuse. Only this derived SENT's
-- detonation is different: no Workshop entity list or receiver, with disclosure exclusively through PW.Reveal.
local lib = PW.Arc9 --[[@as table<string, any>]]
local weaponClass = "arc9_go_nade_sonar"
local nativeClass = "arc9_gsr_thrownsonar"
local payloadClass = "pw_arc9_sonar"

---@type table?
local nativeDefinition
---@type table?
local payloadDefinition

---@type table<Weapon, PW.Arc9SonarThrow|"denied"|"overlap">
local pending = setmetatable({}, { __mode = "k" })
---@type table<Entity, PW.Arc9SonarThrow>
local bound = setmetatable({}, { __mode = "k" })

---@param class string
---@return table<string, any>?
local function definition(class)
    local stored = scripted_ents.GetStored(class)
    return stored and stored.t or nil
end

---@return boolean
local function registered()
    return payloadDefinition ~= nil and rawequal(definition(payloadClass), payloadDefinition)
        and rawequal(definition(nativeClass), nativeDefinition)
end

---@return boolean
local function revealAvailable()
    local streaks = PW.Streaks
    local modules = PW.Registries.modules
    local provider = modules ~= nil and modules.Get("streaks") or nil
    return provider ~= nil and provider:IsValid() and isfunction(PW.Reveal) and isfunction(PW.IsEnemy)
        and streaks ~= nil and isfunction(streaks.RetireRevealSource)
end

---@param throw PW.Arc9SonarThrow
---@return boolean
local function authorized(throw)
    local owner = throw.owner
    if not registered() or not revealAvailable() or not IsValid(owner) or not owner:IsPlayer() or not owner:Alive()
        or owner:GetObserverMode() ~= OBS_MODE_NONE or owner:GetNW2Bool("pw_spectating", false) then return false end
    local ok, allowed = pcall(throw.eligible)
    return ok and allowed == true
end

---@param owner Player
---@param origin Vector
---@return Player[]
local function candidates(owner, origin)
    ---@type Player[]
    local players = {}
    local isEnemy = PW.IsEnemy
    if isEnemy == nil then return players end
    for _, entity in ipairs(ents.FindInSphere(origin, 500)) do
        if not entity:IsPlayer() then continue end
        local target = entity --[[@as Player]]
        if target ~= owner and target:Alive() and target:GetObserverMode() == OBS_MODE_NONE
            and not target:GetNW2Bool("pw_spectating", false) and isEnemy(owner, target) then
            players[#players + 1] = target
        end
    end
    return players
end

---@param nade Entity
local function detonate(nade)
    local throw = bound[nade]
    bound[nade] = nil
    if not IsValid(nade) or nade:IsMarkedForDeletion() then return end
    local origin = nade:GetPos()
    local sameOwner = throw ~= nil and nade:GetOwner() == throw.owner
    SafeRemoveEntity(nade)
    if not sameOwner or throw == nil or not authorized(throw) then return end
    sound.Play("weapons/csgo/sensorgrenade/sensor_explode.wav", origin, 75, 100, 1)
    ParticleEffect("weapon_sensorgren_detonate", origin, angle_zero)
    local reveal = PW.Reveal
    if reveal ~= nil then reveal(throw.owner, candidates(throw.owner, origin), 3, throw.owner, throw.source) end
end

---@return boolean
function lib._RegisterSonar()
    local base = definition(nativeClass)
    if base == nil or (SERVER and not (isfunction(base.Fuse) and isfunction(base.Detonate)))
        or (CLIENT and not isfunction(base.Draw)) then return false end
    if not registered() then
        local previous = definition(payloadClass)
        if previous ~= nil and previous.PWArc9Sonar ~= true then return false end
        scripted_ents.Register({ Type = "anim", Base = nativeClass, Spawnable = false, PWArc9Sonar = true,
            Detonate = SERVER and detonate or nil }, payloadClass)
        nativeDefinition, payloadDefinition = base, definition(payloadClass)
    end
    return registered() and (CLIENT or revealAvailable())
end

-- The stat hook is a safe routing rule, not permission to reveal. Even an unadmitted copy of this exact SWEP
-- resolves to our payload (or to no entity when its dependency is absent); unrelated GSR entities are untouched.
---@param wep Weapon
---@param class string
---@return string?
local function route(wep, class)
    if class == nativeClass and IsValid(wep) and wep:GetClass() == weaponClass then return payloadClass end
    return nil
end
hook.Add("ARC9_ShootEntHook", "PW_ARC9SonarPayload", route)

---@param wep PW.Arc9Weapon
---@return boolean
local function processed(wep)
    return wep:GetProcessedValue("ShootEnt") == payloadClass and wep:GetProcessedValue("FuseTimer") == -1
        and wep:GetProcessedValue("Num") == 1 and wep:GetProcessedValue("Detonator", true) == false
end

---@param wep Weapon
---@return boolean
local function preflight(wep)
    if not registered() or not IsValid(wep) or wep:GetClass() ~= weaponClass
        or (SERVER and not revealAvailable()) then return false end
    local ok, safe = pcall(processed, wep --[[@as PW.Arc9Weapon]])
    return ok and safe == true
end
lib._SonarPreflight = preflight

if CLIENT then return end

-- ARC9's public release and spawn notifications carry no shared callback ID. Overlapping releases on the same
-- weapon are ambiguous, including a denied release; never assign either projectile to the other's entry.
---@param wep Weapon
---@param owner? Player
---@param eligible? fun(): boolean
---@param source? PW.EquipmentEntryRef
---@return boolean
function lib._SonarThrow(wep, owner, eligible, source)
    if not IsValid(wep) or wep:GetClass() ~= weaponClass then return false end
    if pending[wep] ~= nil then
        pending[wep] = "overlap"
        return false
    end
    pending[wep] = "denied"
    if owner == nil or eligible == nil or source == nil or wep:GetOwner() ~= owner
        or not preflight(wep) then return false end
    local throw = { owner = owner, eligible = eligible, source = source }
    if not authorized(throw) then return false end
    pending[wep] = throw
    return true
end

---@param nade Entity
local function forget(nade)
    bound[nade] = nil
end

---@param wep Weapon
---@param projectiles Entity[]
---@return boolean
function lib._SonarCreated(wep, projectiles)
    local throw = pending[wep]
    if throw == "overlap" then return false end
    pending[wep] = nil
    if not istable(throw) or table.Count(projectiles) ~= 1 then return false end
    ---@cast throw PW.Arc9SonarThrow
    if not authorized(throw) then return false end
    local nade = projectiles[1] --[[@as PW.Arc9SonarPayload]]
    if not IsValid(nade) or nade:IsMarkedForDeletion() or nade:GetClass() ~= payloadClass
        or nade:GetOwner() ~= throw.owner or nade.Detonate ~= detonate or bound[nade] ~= nil then return false end
    bound[nade] = throw
    nade:CallOnRemove("PW_ARC9Sonar", forget)
    return true
end
