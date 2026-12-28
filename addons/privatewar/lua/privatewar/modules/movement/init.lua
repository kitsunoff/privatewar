---@type table<Player, PW.SprintLife>
local lives = PW._SprintLives or {}
PW._SprintLives = lives

-- Charge in seconds. Exhausted runners need one second of reserve to resume, even if a bot
-- keeps asking for sprint. Takeoff is an edge, not an auto-repeat while holding jump.
---@param life PW.SprintLife
---@param dt number
---@param sprint boolean
---@param grounded boolean
---@param jump boolean
---@return boolean blocked
local function step(life, dt, sprint, grounded, jump)
    if grounded and jump and not life.jumping then life.landing = 0.5 end
    life.jumping = jump
    local locked = life.landing > 1e-6
    if locked then life.landing = grounded and math.max(0, life.landing - dt) or 0.5 end
    local blocked = locked or life.exhausted
    if sprint and not blocked then
        life.energy = math.max(0, life.energy - dt)
        life.exhausted = life.energy < 1e-6
        life.pause = 1
    else
        life.energy = math.min(3, life.energy + math.max(0, dt - life.pause))
        life.pause = math.max(0, life.pause - dt)
        if life.energy >= 1 - 1e-6 then life.exhausted = false end
    end
    return blocked
end

---@param ply Player
---@param move CMoveData
---@return boolean
function MODULE:_Blocked(ply, move)
    local life = lives[ply]
    if life == nil then
        life = { energy = 3, pause = 0, exhausted = false, jumping = false, landing = 0, blocked = false }
        lives[ply] = life
    end
    local moving = move:GetForwardSpeed() ~= 0 or move:GetSideSpeed() ~= 0
    local sprint = moving and move:KeyDown(IN_SPEED) and not move:KeyDown(IN_DUCK)
    local blocked = step(life, engine.TickInterval(), sprint, ply:OnGround(), move:KeyDown(IN_JUMP))
    if life.blocked ~= blocked then
        life.blocked = blocked
        ply:SetNW2Bool("pw_sprint_blocked", blocked)
    end
    return blocked
end

---@param ply Player
local function clear(ply)
    local life = lives[ply]
    if life and life.blocked and IsValid(ply) then ply:SetNW2Bool("pw_sprint_blocked", false) end
    lives[ply] = nil
end

local function reset()
    for ply in pairs(lives) do clear(ply) end
end

for _, name in ipairs({ "PlayerSpawn", "DoPlayerDeath", "PlayerSilentDeath", "PlayerDisconnected" }) do
    PW.HookFor(MODULE, name, function(_, ply) clear(ply) end)
end

function MODULE:PW_MatchEnd() reset() end

function MODULE:PW_PhaseChange(phase)
    if phase ~= "LIVE" then reset() end
end

hook.Add("PW_EntityDisabled", "PW.Movement", function(kind, id)
    if kind == "modules" and id == "movement" then reset() end
end)
