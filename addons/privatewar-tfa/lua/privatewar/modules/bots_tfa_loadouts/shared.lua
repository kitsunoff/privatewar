-- Optional bot-only candidate provider for TFA weapons (T-3.7; changes/planned/tfa-integration.md section 5.8). A
-- mirror of the ARC9 provider (modules/bots_arc9_loadouts in privatewar-arc9). Never registers classes or edits
-- human/progression state.
if not PW or PW.API ~= 1 then return end

MODULE.Name = "Generated TFA bot loadouts"
MODULE.Settings = {
    generate = { scope = "match", type = "bool", default = true, label = "Generate TFA loadouts",
        description = "Add up to 18 map-stable bot-only builds to the existing class pool. " ..
            "Budget, bans and enabled items still apply. Unavailable builds use the existing pool." }
}

local lib = (rawget(PW, "TfaBotLoadouts") or {}) --[[@as PW.TfaBotLoadoutsLib]]
PW.TfaBotLoadouts = lib

lib.Version = 1
lib.Archetypes = { "smg", "ar", "shotgun", "lmg", "sniper", "pistol" }

-- One perk per existing group. Pistol-only prioritizes explosive resistance and health regeneration.
lib.Perks = {
    smg = { "fleet_foot", "quick_draw", "quiet_steps" },
    ar = { "ready_up", "recoil_control", "adrenaline" },
    shotgun = { "flash_guard", "sleight_of_hand", "adrenaline" },
    lmg = { "flak_jacket", "sleight_of_hand", "retaliation" },
    sniper = { "soft_landing", "sightline", "ghost" },
    pistol = { "flak_jacket", "quick_draw", "adrenaline" }
}

-- Slot names of PW.Tfa.SlotNames that are bot accessories; Magazine, Ammo, Underbarrel and "Slot N" are not.
lib.Roles = { Optic = "optic", Muzzle = "muzzle", Grip = "grip", Laser = "laser" }

function lib.Available(tfa, adapter)
    return tfa ~= nil and adapter ~= nil and adapter:IsValid() and adapter:IsAvailable()
end

function lib.DescribeWeapon(class, category, kind, stored)
    if kind ~= "gun" and kind ~= "melee" then return nil end
    local primary = istable(stored.Primary) and stored.Primary or {}
    if stored.IsGrenade == true or stored.IsBow == true then return nil end
    if kind == "gun" and primary.Projectile ~= nil and primary.Projectile ~= "" then return nil end
    return { class = class, category = kind == "gun" and category or nil,
        knife = kind == "melee" and (stored.IsKnife == true or stored.HoldType == "knife") }
end

-- The role of an option: camo for a cosmetic attachment; else the accessory its own id names (PW.Tfa.SlotNames),
-- so an underbarrel launcher or ammunition in a mixed slot (one attachment slot for everything, as in the installed
-- packs) never becomes an accessory. slotName decides only when no id is known.
function lib.OptionRole(att, slotName, id)
    if not istable(att) then return nil end
    if PW.Tfa._IsCosmeticAtt(att) then return "camo" end
    local name = slotName
    if isstring(id) then name = PW.Tfa._SlotName({ id --[[@as string]] }, 0) end
    return lib.Roles[name or ""]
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

if SERVER then AddCSLuaFile("privatewar/modules/bots_tfa_loadouts/sh_generate.lua") end
include("privatewar/modules/bots_tfa_loadouts/sh_generate.lua")
