PLAYLIST.Name = "Hardcore"
PLAYLIST.Description = "Team Deathmatch with 35 health, no health regeneration and a reduced HUD."
PLAYLIST.Modes = { tdm = 1 }
PLAYLIST.RequiredModules = { "match_rules" }
PLAYLIST.Settings = {
    ["player_overrides.maxhealth"] = 35,
    ["player_overrides.speedscale"] = 1,
    ["health_regen.enabled"] = false,
    ["movement.stamina"] = false,
    ["hud.radar"] = false,
    ["hud.hitmarker"] = false,
    ["hud.vitals"] = false,
    ["hud.weapon"] = false,
    ["hud.equipment"] = false,
    ["hud.scorepopups"] = false,
    ["hud.medals"] = false
}
