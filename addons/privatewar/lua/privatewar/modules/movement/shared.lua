MODULE.Name = "Movement"
MODULE.Settings = {
    stamina = { scope = "match", weaponPlaylist = true, type = "bool", default = false,
        label = "Sprint stamina", description = "Limit sprint to 3 seconds and pause sprint after jumping." }
}

-- Bot intent is already in the command. Prediction only reapplies the server's block; it cannot
-- charge another tick or read pending Custom settings. Preserve tighter weapon movement limits.
---@param self table
---@param ply Player
---@param move CMoveData
local function restrict(self, ply, move)
    if PW.Phase.GetPhase() ~= "LIVE" or not ply:Alive() or ply:GetObserverMode() ~= OBS_MODE_NONE then return end
    ---@type boolean
    local blocked
    if SERVER then
        if not PW.Setting("movement.stamina") then return end
        blocked = self:_Blocked(ply, move) == true
    else
        blocked = ply:GetNW2Bool("pw_sprint_blocked", false)
    end
    if not blocked or not move:KeyDown(IN_SPEED) then return end
    move:SetButtons(bit.band(move:GetButtons(), bit.bnot(IN_SPEED)))
    local cap = ply:GetWalkSpeed()
    local speed = math.min(move:GetMaxSpeed(), cap)
    move:SetMaxClientSpeed(math.min(move:GetMaxClientSpeed(), cap))
    move:SetMaxSpeed(speed)
end
PW.HookFor(MODULE, "SetupMove", restrict)
