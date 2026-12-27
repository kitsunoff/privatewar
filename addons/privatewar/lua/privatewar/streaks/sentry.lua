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

if SERVER then
    local ai = assert(assert(PW.Streaks)._AI)
    STREAK.Prepare = ai.Prepare
    STREAK.OnEquip = ai.Deploy
    STREAK.OnUnequip = ai.Retire
    STREAK.BotShouldUse = ai.BotReady
else
    function STREAK:OnEquip() end
end
