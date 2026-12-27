PLAYLIST.Name = "Hardcore"
PLAYLIST.Description = "Team Deathmatch with 35 HP, no regeneration, slower movement, short sprints and a minimal HUD."
PLAYLIST.Modes = { tdm = 1 }
PLAYLIST._ReducedRules = true

function PLAYLIST:IsActive()
    return PW.RulesOverrides ~= nil and PW.RulesOverrides._Ready()
end
