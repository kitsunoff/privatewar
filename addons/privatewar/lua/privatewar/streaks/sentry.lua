STREAK.Name = "Sentry"
STREAK.Description = "Deploy ahead on level ground. Fires on visible enemies for 30 seconds. Counter: Cold Blooded."
STREAK.Kills = 5
STREAK.Score = 500
STREAK.Duration = 30
STREAK.Unlock = 1
STREAK.AIModel = "models/combine_turrets/floor_turret.mdl"
STREAK.AIRange = 1200
STREAK.AIDamage = 9
STREAK.AIHealth = 180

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
