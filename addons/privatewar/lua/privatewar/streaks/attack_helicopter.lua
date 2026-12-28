STREAK.Name = "Attack Helicopter"
STREAK.Description = "Aim outdoors. Flies in and attacks visible enemies for up to 40s. Counter: Cold Blooded."
STREAK.Kills = 9
STREAK.Score = 900
STREAK.Duration = 40
STREAK.Unlock = 1
STREAK.AIModel = "models/combine_helicopter.mdl"
STREAK.AIFlight = true
STREAK.AIRange = 1750
STREAK.AIDamage = 8
STREAK.AIHealth = 550

function STREAK:OnEquip() end
if SERVER then
    local bind = PW.Streaks and PW.Streaks.BindAI
    if bind ~= nil and isfunction(bind) then
        bind(STREAK)
    else
        function STREAK:Prepare() return false end
        function STREAK:BotShouldUse() return false end
    end
end
