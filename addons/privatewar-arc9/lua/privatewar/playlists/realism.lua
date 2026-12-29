PLAYLIST.Name = "GMOD REALISM"
PLAYLIST.Description = "Firearms: Source TDM. 35 HP, no regeneration, slower movement, short sprints and minimal HUD."
PLAYLIST.Modes = { tdm = 1 }
PLAYLIST.RequiredModules = { "match_rules" }
PLAYLIST.Settings = {
    ["player_overrides.maxhealth"] = 35, ["player_overrides.speedscale"] = 0.75,
    ["health_regen.enabled"] = false, ["movement.stamina"] = true,
    ["hud.radar"] = false, ["hud.hitmarker"] = false, ["hud.vitals"] = false, ["hud.weapon"] = false,
    ["hud.equipment"] = false, ["hud.scorepopups"] = false, ["hud.medals"] = false
}

-- Known mounted SWEPs, including model names that differ from their class. Never infer membership from a prefix.
local models = {
    arc9_fas_870 = "shotguns/870", arc9_fas_ks23 = "shotguns/ks23", arc9_fas_m3super90 = "shotguns/m3s90",
    arc9_fas_saiga = "shotguns/saiga", arc9_fas_ak47 = "rifles/ak47", arc9_fas_ak74 = "rifles/ak74",
    arc9_fas_famas = "rifles/famas", arc9_fas_g36c = "rifles/g36c", arc9_fas_g3 = "rifles/g3",
    arc9_fas_m16a2 = "rifles/m16a2", arc9_fas_m4a1 = "rifles/m4a1", arc9_fas_rk95 = "rifles/rk95",
    arc9_fas_sg550 = "rifles/sg55x", arc9_fas_sks = "rifles/sks", arc9_fas_bizon = "smgs/bizon",
    arc9_fas_colt = "smgs/colt", arc9_fas_mac11 = "smgs/mac11", arc9_fas_mp5 = "smgs/mp5",
    arc9_fas_sterling = "smgs/sterling", arc9_fas_uzi = "smgs/uzi", arc9_fas_m14 = "support/m14",
    arc9_fas_m249 = "support/m249", arc9_fas_m24 = "support/m24", arc9_fas_m60 = "support/m60e3",
    arc9_fas_m82 = "support/m82", arc9_fas_mc51 = "support/mc51b", arc9_fas_rpk = "support/rpk",
    arc9_fas_sr25 = "support/sr25", arc9_fas_svd = "support/svd", arc9_fas_deagle = "pistols/deagle",
    arc9_fas_g20 = "pistols/glock20", arc9_fas_grach = "pistols/grach", arc9_fas_m1911 = "pistols/m1911",
    arc9_fas_m93r = "pistols/m9", arc9_fas_ots33 = "pistols/ots33", arc9_fas_p226 = "pistols/p226",
    arc9_fas_ragingbull = "pistols/ragingbull", arc9_fas_dv2 = "misc/dv2", arc9_fas_machete = "misc/machete",
    arc9_fas_m79 = "explosives/m79"
}
local grenades = {
    arc9_fas_claymore = "explosives/claymore", arc9_fas_flare = "explosives/flare", arc9_fas_m18 = "explosives/smoke",
    arc9_fas_m67 = "explosives/m67", arc9_fas_m84 = "explosives/flashbang"
}

function PLAYLIST.Weapons(class, weapon)
    local model = models[class] or grenades[class]
    if model == nil or weapon.adapter ~= "arc9" then return false end
    local swep = weapons.GetStored(class)
    return swep ~= nil and swep.Base == (grenades[class] and "arc9_base_nade" or "arc9_base")
        and swep.Category == "ARC9 - Gunsmith Arms Source"
        and swep.ViewModel == "models/weapons/arc9_fas/" .. model .. ".mdl"
end

local roles = {
    { name = "Assault", categories = { "ar" },
        kit = { perk1 = "ready_up", perk2 = "sleight_of_hand", lethal = "frag", tactical = "flash" } },
    { name = "Flanker", categories = { "smg" },
        kit = { perk1 = "ready_up", perk2 = "sleight_of_hand", lethal = "frag" } },
    { name = "Breacher", categories = { "shotgun" },
        kit = { perk1 = "flak_jacket", perk2 = "sleight_of_hand", tactical = "flash" } },
    { name = "Overwatch", categories = { "sniper", "dmr" }, kit = { perk1 = "ready_up", tactical = "flash" } },
    { name = "Anchor", categories = { "lmg", "ar" }, kit = { perk1 = "flak_jacket", lethal = "frag" } }
}

-- The pool includes earned weapons. Only legal starter kits can fill a role, in category then catalog order.
---@param role { categories: string[], kit: PW.Loadout }
---@param catalog PW.PlaylistWeaponFact[]
---@param check PW.PlaylistPresetCheck
---@return PW.Loadout?
local function starter(role, catalog, check)
    local kit = table.Copy(role.kit)
    for _, category in ipairs(role.categories) do
        for _, weapon in ipairs(catalog) do
            if not weapon.primary or weapon.level > 1 or weapon.category ~= category then continue end
            kit.primary = weapon.class
            if check(kit) then return kit end
        end
    end
end

---@param catalog PW.PlaylistWeaponFact[]
---@param check PW.PlaylistPresetCheck
function PLAYLIST.Classes(catalog, _, check)
    ---@type { Name: string, Loadout: PW.Loadout }[]
    local presets = {}
    for index, role in ipairs(roles) do
        local kit = starter(role, catalog, check)
        if not kit then return {} end
        presets[index] = { Name = "FAS " .. role.name, Loadout = kit }
    end
    return presets
end
