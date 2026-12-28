-- Passive regeneration observes the existing damage path; it never changes damage or armor.
-- Only confirmed windows and the round latch survive a reload; a pre-damage sample is transient.
---@type table<Entity, integer>
local before = {}

---@return PW.HealthRegenStore
local function recovery()
    local match = PW._Match
    if match.healthRegen == nil then match.healthRegen = { hurt = {}, roundPaused = false } end
    return match.healthRegen
end

---@param ply Player
---@return boolean
local function eligible(ply)
    return IsValid(ply) and ply:Alive() and ply:Team() ~= TEAM_SPECTATOR and ply:Team() ~= TEAM_UNASSIGNED
        and ply:GetObserverMode() == OBS_MODE_NONE and not ply:GetNW2Bool("pw_spectating", false)
end

---@param ply Player
local function clear(ply)
    recovery().hurt[ply], before[ply] = nil, nil
end

---@param paused boolean
local function reset(paused)
    PW._Match.healthRegen = { hurt = {}, roundPaused = paused }
    table.Empty(before)
end

---@param ply Player
local function capture(ply)
    if PW.Setting("health_regen.enabled") == false then return end
    if not recovery().roundPaused and eligible(ply) then before[ply] = ply:Health() end
end

PW.HookFor(MODULE, "PostEntityTakeDamage", function(_, target, dmg, took)
    local previous = before[target]
    if previous == nil then return end
    before[target] = nil
    -- A positive event without HP loss (e.g. fully absorbed by armor) is not a hit for this clock.
    local ply = target --[[@as Player]]
    if not took or (dmg --[[@as CTakeDamageInfo]]):GetDamage() <= 0 or not eligible(ply)
        or ply:Health() >= previous then return end
    recovery().hurt[ply] = { startsAt = CurTime() + 5, granted = 0 }
end)

---@param window PW.HealthRegenWindow
---@param now number
---@return integer
local function due(window, now)
    -- Accrue only after the delay, retaining sub-HP time without rounding it on every server tick.
    return math.max(0, math.floor((now - window.startsAt) * 20 + 1e-7) - window.granted)
end

---@param ply Player
---@param window PW.HealthRegenWindow
---@param now number
local function heal(ply, window, now)
    if not eligible(ply) then clear(ply) return end
    local hp, maxHp = ply:Health(), ply:GetMaxHealth()
    if hp <= 0 or hp >= maxHp then clear(ply) return end
    local amount = math.min(maxHp - hp, due(window, now))
    if amount <= 0 then return end
    ply:SetHealth(hp + amount)
    window.granted = window.granted + amount
    if hp + amount == maxHp then clear(ply) end
end

function MODULE:_Tick()
    -- A veto in another engine hook can suppress the post-hook entirely.
    if next(before) ~= nil then table.Empty(before) end
    if PW.Setting("health_regen.enabled") == false then return end
    local now = CurTime()
    for ply, window in pairs(recovery().hurt) do heal(ply, window, now) end
end

PW.HookFor(MODULE, "_PW_PlayerDamageAccepted", function(_, ply) capture(ply) end)
PW.HookFor(MODULE, "_PW_AfterModeThink", function(self) PW.Call(self, "_Tick") end)
for _, name in ipairs({ "PlayerSpawn", "DoPlayerDeath", "PlayerSilentDeath", "PlayerDisconnected" }) do
    PW.HookFor(MODULE, name, function(_, ply) clear(ply) end)
end

-- Boundary observers only retire state. Track the round even while disabled so re-enabling during
-- intermission cannot observe damage until the next start. Only subscribed module hooks can heal.
local observer = "PW.HealthRegen"
hook.Add("PW_RoundPreparing", observer, function() reset(true) end)
hook.Add("PW_RoundStart", observer, function() reset(false) end)
hook.Add("PW_RoundEnd", observer, function() reset(true) end)
hook.Add("PW_MatchEnd", observer, function() reset(false) end)
hook.Add("PW_PhaseChange", observer, function(phase)
    if phase ~= "LIVE" then reset(false) end
end)
local function retire() reset(recovery().roundPaused) end

hook.Add("PW_EntityDisabled", observer, function(kind, id)
    if kind == "modules" and id == "health_regen" then retire() end
end)
hook.Add("PW_RegistriesLoaded", observer, function()
    if not IsValid(PW.Modules.Get("health_regen")) then retire() end
end)
