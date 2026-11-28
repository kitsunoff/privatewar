-- Optional bot-only candidate provider for MW Base weapons (changes/in-progress/mwbase-integration.md section 10
-- question 4). A mirror of the TFA provider (modules/bots_tfa_loadouts in privatewar-tfa). Never registers classes or
-- edits human/progression state.
--
-- Decisions of the lane agent:
--   1. Every MW Base slot has its default attachment at index 1 (the stock part), so unlike ARC9 and TFA a slot
--      default does not exclude the slot from accessory picks; the options offered are indexes 2 and up.
--   2. Roles come from the attachment's Category (MW Base's own grouping): optics, muzzle devices, rear grips,
--      stocks and lasers. Underbarrel slots mix grips and launchers and are left out, as are ammunition, magazines,
--      barrels and perks. Cosmetic attachments (CosmeticChange) are the camo pick.
--   3. At most two functional attachments per build (the shared generator rule), below the record's suggested Deck
--      cap of three non-cosmetic attachments.
if not PW or PW.API ~= 1 then return end

MODULE.Name = "Generated MW Base bot loadouts"
MODULE.Settings = {
    generate = { scope = "match", type = "bool", default = true, label = "Generate MW Base loadouts",
        description = "Add up to 18 map-stable bot-only builds to the existing class pool. " ..
            "Budget, bans and enabled items still apply. Unavailable builds use the existing pool." }
}

local lib = (rawget(PW, "MwBaseBotLoadouts") or {}) --[[@as PW.MwBaseBotLoadoutsLib]]
PW.MwBaseBotLoadouts = lib

lib.Version = 1
lib.Archetypes = { "smg", "ar", "shotgun", "lmg", "sniper", "pistol" }

-- One perk per existing group (the same sets as the ARC9 and TFA providers).
lib.Perks = {
    smg = { "fleet_foot", "quick_draw", "quiet_steps" },
    ar = { "ready_up", "recoil_control", "adrenaline" },
    shotgun = { "flash_guard", "sleight_of_hand", "adrenaline" },
    lmg = { "flak_jacket", "sleight_of_hand", "retaliation" },
    sniper = { "soft_landing", "sightline", "ghost" },
    pistol = { "flak_jacket", "quick_draw", "adrenaline" }
}

lib.Roles = {
    { match = "optic", role = "optic" }, { match = "scope", role = "optic" }, { match = "muzzle", role = "muzzle" },
    { match = "grip", role = "grip" }, { match = "stock", role = "stock" }, { match = "laser", role = "laser" }
}

function lib.Available(atts, adapter)
    return atts ~= nil and adapter ~= nil and adapter:IsValid() and adapter:IsAvailable()
end

function lib.DescribeWeapon(class, category, kind, stored)
    if kind ~= "gun" and kind ~= "melee" then return nil end
    if kind == "gun" and (stored.UseLauncherLogic == true or istable(stored.Projectile)) then return nil end
    local sub = string.lower(tostring(stored.SubCategory or ""))
    return { class = class, category = kind == "gun" and category or nil,
        knife = kind == "melee" and (stored.HoldType == "knife" or (sub == "melee"
            and string.find(class, "knife", 1, true) ~= nil)) }
end

function lib.OptionRole(att)
    if not istable(att) then return nil end
    ---@cast att MwAttachment
    if att.CosmeticChange == true then return "camo" end
    local text = string.lower(tostring(att.Category or ""))
    if text == "" then return nil end
    for _, entry in ipairs(lib.Roles) do
        if string.find(text, entry.match, 1, true) then return entry.role end
    end
    return nil
end

function lib.Candidates(state, map, enabled)
    if not enabled or state == nil or state.map ~= map or state.version ~= lib.Version
        or state.status ~= "ready" then return {} end
    return state.entries
end

function lib.Keep(state, map)
    if state == nil or state.map ~= map then return nil end
    if state.version ~= lib.Version then
        state.status, state.entries, state.job = "stale", {}, nil
    elseif state.status == "working" then
        -- A coroutine closes over old code/adapters. Do not resume it or reroll the same map on reload.
        state.status, state.entries, state.job = "failed", {}, nil
        state.error = "generation interrupted by reload"
    end
    return state
end

if SERVER then AddCSLuaFile("privatewar/modules/bots_mwbase_loadouts/sh_generate.lua") end
include("privatewar/modules/bots_mwbase_loadouts/sh_generate.lua")
