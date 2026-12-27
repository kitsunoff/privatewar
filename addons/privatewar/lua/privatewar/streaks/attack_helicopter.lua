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

if SERVER then
    local ai = assert(assert(PW.Streaks)._AI)
    STREAK.Prepare = ai.Prepare
    STREAK.OnEquip = ai.Deploy
    STREAK.OnUnequip = ai.Retire
    STREAK.BotShouldUse = ai.BotReady
else
    function STREAK:OnEquip() end
end
