-- Capture only after synchronous base spawn completion. Refresh is never a heal.
local lib = PW.PlayerOverrides --[[@as PW.PlayerOverridesLib]]

---@type table<Player, PW.PlayerOverrideBaseline>
local held = PW._PlayerOverrideBaselines or setmetatable({}, { __mode = "k" })
PW._PlayerOverrideBaselines = held
---@type table<Player, table<string, number>>
local sources = PW._PlayerOverrideMoveSources or setmetatable({}, { __mode = "k" })
PW._PlayerOverrideMoveSources = sources
---@type table<Player, boolean>
local spawning = setmetatable({}, { __mode = "k" })

---@param value any
---@return boolean
local function positive(value)
    return isnumber(value) and value > 0 and value < math.huge
end

---@param profile any
---@param baseline PW.PlayerOverrideBaseline
---@return boolean
local function valid(profile, baseline)
    if not istable(profile) then return false end
    for _, key in ipairs({ "maxHealth", "spawnHealth", "walkSpeedMult", "runSpeedMult" }) do
        if profile[key] ~= nil and not positive(profile[key]) then return false end
    end
    return (profile.spawnHealth or 0) <= (profile.maxHealth or baseline.max)
end

-- Only post-base spawn can acquire match values. Late perk/stim cleanup can still call Refresh
-- after Release while the phase is LIVE and the outgoing snapshot is readable.
---@param spawned boolean
---@param base? PW.PlayerOverrideBaseline
---@return number?, number
local function matchValues(spawned, base)
    if not spawned then return base and base.matchHealth, base and base.matchSpeed or 1 end
    local phase = assert(PW.Match).GetPhase()
    if phase ~= "PREMATCH" and phase ~= "LIVE" then return nil, 1 end
    local hp = PW.Setting("player_overrides.maxhealth")
    return positive(hp) and hp or nil, PW.Setting("player_overrides.speedscale") or 1
end

---@param ply Player
---@return boolean
local function isPlayer(ply)
    return IsValid(ply) and isfunction(ply.IsPlayer) and ply:IsPlayer()
end

function lib.Release(ply)
    local baseline = held[ply]
    if baseline == nil then return false end
    held[ply] = nil
    if not IsValid(ply) then return true end
    ply:SetMaxHealth(baseline.max)
    ply:SetWalkSpeed(baseline.walk)
    ply:SetRunSpeed(baseline.run)
    if ply:Alive() and ply:Health() > baseline.max then ply:SetHealth(baseline.max) end
    return true
end

---@param ply Player
---@param spawned boolean
---@return boolean, string?
local function apply(ply, spawned)
    if not isPlayer(ply) then return false, "invalid player" end
    if not IsValid(PW.Modules.Get("player_overrides")) then return false, "disabled" end
    local profile = PW.Ask("PW_PlayerOverrides", ply)
    local speed = PW.Stat ~= nil and PW.Stat(ply, "move_speed", 1) or 1
    local matchHealth, matchSpeed = matchValues(spawned, held[ply])
    local factor = lib._SpeedFactor(sources[ply])
    if profile == nil and speed == 1 and factor == 1 and matchHealth == nil and matchSpeed == 1 then
        lib.Release(ply)
        return false, "no provider"
    end
    profile = profile or {}
    local baseline = held[ply] or { max = ply:GetMaxHealth(), walk = ply:GetWalkSpeed(), run = ply:GetRunSpeed(),
        matchHealth = matchHealth, matchSpeed = matchSpeed }
    if not valid(profile, baseline) then return false, "invalid profile" end
    held[ply] = baseline
    factor = factor * matchSpeed
    ply:SetMaxHealth(matchHealth or profile.maxHealth or baseline.max)
    ply:SetWalkSpeed(baseline.walk * (profile.walkSpeedMult or 1) * speed * factor)
    ply:SetRunSpeed(baseline.run * (profile.runSpeedMult or 1) * speed * factor)
    local hp = matchHealth or profile.spawnHealth
    if spawned and hp ~= nil and ply:Alive() then ply:SetHealth(hp) end
    return true
end

function lib.Refresh(ply)
    return apply(ply, false)
end

function lib.MoveSource(ply, id, mult)
    local owned = sources[ply]
    if mult == nil then
        if owned ~= nil then
            owned[id] = nil
            if next(owned) == nil then sources[ply] = nil end
        end
    elseif isPlayer(ply) and IsValid(PW.Modules.Get("player_overrides")) then
        owned = owned or {}
        owned[id] = mult
        sources[ply] = owned
    end
    lib.Refresh(ply)
end

function MODULE:PW_PlayerStatsChanged(ply)
    if spawning[ply] then return end -- in-base loadout changes are applied at the synchronous post-base signal
    if IsValid(ply) and isfunction(ply.GetWalkSpeed) and isfunction(ply.IsPlayer) then lib.Refresh(ply) end
end

PW.HookFor(MODULE, "PlayerSpawn", function(_, ply)
    spawning[ply] = true
    sources[ply] = nil
    lib.Release(ply) -- never carry the previous life's owned speeds/max into ordinary initialization
end)

PW.HookFor(MODULE, "GetFallDamage", function(_, ply, speed)
    local mult = PW.Stat ~= nil and PW.Stat(ply, "fall_damage", 1) or 1
    if mult == 1 then return end
    local baseline = PW.Ask("PW_FallDamageBaseline", ply, speed)
    if not isnumber(baseline) then baseline = GAMEMODE:GetFallDamage(ply, speed) end
    return baseline * mult
end)

---@param ply Player
function MODULE:PW_PlayerSpawned(ply)
    spawning[ply] = nil
    held[ply] = nil -- a new life has already received ordinary engine initialization
    apply(ply, true)
end

local function releaseAll()
    for ply in pairs(sources) do sources[ply] = nil end
    for ply in pairs(held) do lib.Release(ply) end
    for ply in pairs(spawning) do spawning[ply] = nil end
end

function MODULE:PW_MatchEnd() releaseAll() end

hook.Add("PW_EntityDisabled", "PW.PlayerOverrides", function(kind, id)
    if kind == "modules" and id == "player_overrides" then releaseAll() end
end)

-- Intro and round preparation can abort before PW_MatchStart (and therefore without PW_MatchEnd).
function MODULE:PW_PhaseChange(phase)
    if phase ~= "PREMATCH" and phase ~= "LIVE" then releaseAll() end
end

PW.HookFor(MODULE, "PlayerDisconnected", function(_, ply)
    held[ply], spawning[ply], sources[ply] = nil, nil, nil
end)
