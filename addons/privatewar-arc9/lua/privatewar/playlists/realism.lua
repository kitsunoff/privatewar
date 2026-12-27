PLAYLIST.Name = "GMOD REALISM"
PLAYLIST.Description = "Firearms: Source objectives. 35 HP, no regen, slower movement, short sprints and minimal HUD."
PLAYLIST.Modes = { dom = 1, hardpoint = 1, snd = 1 }
PLAYLIST._ReducedRules = true

function PLAYLIST:IsAvailable()
    if PW.RulesOverrides == nil or not PW.RulesOverrides._Ready() then return false, "Reduced rules unavailable" end
    return true
end

-- Membership is broader than starter eligibility. A player may still use an earned FAS weapon.
function PLAYLIST.Weapons(class, weapon)
    return weapon.adapter == "arc9" and string.StartsWith(class, "arc9_fas_")
end

-- The sorted pool is already restricted to enabled FAS entries. The first unlocked gun in a role can vary
-- with the installed packs. Never borrow levels, generate attachments or give a non-FAS fallback sidearm.
---@param catalog PW.PlaylistWeaponFact[]
function PLAYLIST.Classes(catalog)
    ---@type table<string, string>
    local first = {}
    ---@type string?
    local fallback
    for _, weapon in ipairs(catalog) do
        if weapon.primary and weapon.level <= 1 then
            first[weapon.category] = first[weapon.category] or weapon.class
            fallback = fallback or weapon.class
        end
    end
    if fallback == nil then return {} end
    return {
        { Name = "FAS Assault", Loadout = { primary = first.ar or fallback,
            perk1 = "ready_up", perk2 = "sleight_of_hand", lethal = "frag", tactical = "flash" } },
        { Name = "FAS Flanker", Loadout = { primary = first.smg or fallback,
            perk1 = "ready_up", perk2 = "sleight_of_hand", lethal = "frag" } },
        { Name = "FAS Breacher", Loadout = { primary = first.shotgun or first.smg or fallback,
            perk1 = "flak_jacket", perk2 = "sleight_of_hand", tactical = "flash" } },
        { Name = "FAS Overwatch", Loadout = { primary = first.sniper or first.dmr or first.ar or fallback,
            perk1 = "ready_up", tactical = "flash" } },
        { Name = "FAS Anchor", Loadout = { primary = first.lmg or first.ar or fallback,
            perk1 = "flak_jacket", lethal = "frag" } }
    }
end
