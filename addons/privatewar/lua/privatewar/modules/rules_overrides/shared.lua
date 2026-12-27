-- An accepted playlist owns this flag, never the lobby selection or the host's pending Custom settings.
MODULE.Name = "Reduced playlist rules"
local lib = (rawget(PW, "RulesOverrides") or { _Lives = {} }) --[[@as PW.RulesOverridesLib]]
PW.RulesOverrides = lib
local key, sprintKey = "pw_reduced_rules", "pw_sprint_blocked"

function lib._Active() return GetGlobal2Bool(key, false) end

function lib._Fresh()
    return { energy = 3, pause = 0, exhausted = false, jumping = false, landing = 0, blocked = false }
end

-- Seconds of sprint rather than a tick counter. An exhausted runner has to recover a full second of reserve
-- before auto-resuming, including bots that continue requesting sprint. A held jump is not a new takeoff.
function lib._Step(state, dt, sprint, grounded, jump)
    if jump and not state.jumping and grounded then state.landing = 0.5 end
    state.jumping = jump
    local locked = state.landing > 1e-6
    if grounded then state.landing = math.max(0, state.landing - dt) end
    if not grounded and locked then state.landing = 0.5 end
    local allowed = not locked and not state.exhausted
    if allowed and sprint then
        state.energy = math.max(0, state.energy - dt)
        state.exhausted = state.energy < 1e-6
        state.pause = 1
    elseif state.pause > 1e-6 then
        state.pause = math.max(0, state.pause - dt)
    else
        state.energy = math.min(3, state.energy + dt)
        if state.energy >= 1 then state.exhausted = false end
    end
    return allowed
end

-- SetupMove runs after bot intent has become a command. Server decides; a private movement cap is not a baseline
-- speed edit. Replicate only lock transitions, so prediction replays never consume a second tick of stamina.
---@param ply Player
---@param move CMoveData
local function restrict(_, ply, move)
    if not lib._Active() or PW.Phase.GetPhase() ~= "LIVE" or not ply:Alive()
        or ply:GetObserverMode() ~= OBS_MODE_NONE then return end
    local blocked = false
    if SERVER then
        local state = lib._Lives[ply]
        if state == nil then state = lib._Fresh() lib._Lives[ply] = state end
        local moving = move:GetForwardSpeed() ~= 0 or move:GetSideSpeed() ~= 0
        local sprint = moving and move:KeyDown(IN_SPEED) and not move:KeyDown(IN_DUCK)
        blocked = not lib._Step(state, engine.TickInterval(), sprint, ply:OnGround(), move:KeyDown(IN_JUMP))
        if blocked ~= state.blocked then
            state.blocked = blocked
            ply:SetNW2Bool(sprintKey, blocked)
        end
    else
        blocked = ply:GetNW2Bool(sprintKey, false)
    end
    if not blocked or not move:KeyDown(IN_SPEED) then return end
    move:SetButtons(bit.band(move:GetButtons(), bit.bnot(IN_SPEED)))
    local cap = ply:GetWalkSpeed()
    move:SetMaxClientSpeed(math.min(move:GetMaxClientSpeed(), cap))
    move:SetMaxSpeed(math.min(move:GetMaxSpeed(), cap))
end
PW.HookFor(MODULE, "SetupMove", restrict)

if CLIENT then return end

---@param ply Player
local function retire(ply)
    local state = lib._Lives[ply]
    if state ~= nil and state.blocked and IsValid(ply) then ply:SetNW2Bool(sprintKey, false) end
    lib._Lives[ply] = nil
end

function lib._Set(active)
    for ply in pairs(lib._Lives) do retire(ply) end
    if active ~= lib._Active() then SetGlobal2Bool(key, active) end
end

-- Check both the live entities and the pending enable snapshot, including a changelevel restore.
function lib._Ready()
    for _, id in ipairs({ "rules_overrides", "player_overrides", "hud" }) do
        if not IsValid(PW.Modules.Get(id)) then return false end
        local name = PW.Enable ~= nil and PW.Enable.ConVarName("modules", id) or nil
        local flag = name ~= nil and GetConVar(name) or nil
        if flag ~= nil and not flag:GetBool() then return false end
    end
    return true
end

function MODULE:PW_PlayerOverrides()
    if lib._Active() then
        return { maxHealth = 35, spawnHealth = 35, walkSpeedMult = 0.75, runSpeedMult = 0.75 }
    end
end

function MODULE:PW_PhaseChange(phase)
    if phase ~= "PREMATCH" and phase ~= "LIVE" then lib._Set(false) end
end

function MODULE:PW_MatchEnd() lib._Set(false) end

PW.HookFor(MODULE, "PlayerSpawn", function(_, ply) retire(ply) end)
PW.HookFor(MODULE, "PlayerDisconnected", function(_, ply) retire(ply) end)
hook.Add("PW_EntityDisabled", "PW.ReducedRules", function(kind, id)
    if kind == "modules" and id == "rules_overrides" then lib._Set(false) end
end)
