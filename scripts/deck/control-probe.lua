-- Fixed read-only probe for Deck status and readiness. Never run a caller-supplied file here.
local gamemode = engine.ActiveGamemode()
local phase, matchMode = "na", "na"
local localPlayer = "na"
if CLIENT then
    localPlayer = IsValid(LocalPlayer()) and "yes" or "no"
end
if gamemode == "privatewar" and PW then
    if SERVER and PW.Match and PW.Match.GetPhase then
        phase = PW.Match.GetPhase() or "na"
        if PW.ActiveMode then matchMode = PW.ActiveMode.ClassName or "na" end
    elseif CLIENT and PW.Phase and PW.Phase.GetPhase then
        phase = PW.Phase.GetPhase()
    end
end
print(string.format("map=%s gamemode=%s phase=%s match_mode=%s players=%d bots=%d local_player=%s",
    game.GetMap(), gamemode, phase, matchMode, player.GetCount(), #player.GetBots(), localPlayer))
