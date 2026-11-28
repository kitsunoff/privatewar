-- Knife fallback of the generated bot loadouts (maintainer decision, 2026-11-28: a generated loadout always carries a
-- knife, so the pistol archetype is never dropped for a base without one). Pure rules over plain facts; the server
-- glue (InstalledFallbackKnives, init.lua) lists the registered weapons.
--
-- Decisions of the lane agent (open question in the integration records): the order is a knife of the generator's
-- own base (the generators keep their own list), else the knives of every other installed base, else the core
-- default melee (PW.Loadout.Default().melee, the crowbar). A mixed-base knife is preferred over the crowbar because
-- it is a knife; the crowbar is the guarantee that always exists.
local lib = PW.BotLoadouts --[[@as PW.BotLoadoutsLib]]

-- Two-handed melee hold types (shields, bats, sledgehammers) are never knives, whatever the class name says.
local oneHanded = { melee = true, [""] = true }

function lib.IsKnife(class, kind, holdType)
    if kind ~= "melee" then return false end
    local hold = isstring(holdType) and holdType or ""
    if hold == "knife" then return true end
    return oneHanded[hold] == true and string.find(string.lower(class), "knife", 1, true) ~= nil
end

function lib.FallbackKnives(weapons, default)
    ---@type string[]
    local out = {}
    for _, weapon in ipairs(weapons) do
        if weapon.knife and not weapon.own then out[#out + 1] = weapon.class end
    end
    table.sort(out)
    if #out == 0 and default ~= nil then out[1] = default end
    return out
end
