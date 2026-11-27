-- TFA integration module (T-3.7; changes/planned/tfa-integration.md; notes/33; 04-weapons.md d.2, d.4, d.6, d.7).
-- Shared. Ships in the separate addon privatewar-tfa and loads only with the gamemode (it lives under
-- lua/privatewar/, which only the gamemode's loader reads). Owns what is base-specific and not per weapon class:
-- the data tables and pure rules the tfa adapter uses (sh_rules.lua, sh_build.lua), the session state PW._Tfa and,
-- in init.lua and cl_init.lua, the customization lock and the session ConVar sets.
if not PW or PW.API ~= 1 then return end

MODULE.Name = "TFA integration"

local lib = (rawget(PW, "Tfa") or {}) --[[@as PW.TfaLib]]
PW.Tfa = lib

-- Section 5.1: TFA weapon types (lower case) to PW categories. Grenade, Melee and Weapon have none.
lib.Categories = {
    ["pistol"] = "pistol", ["machine pistol"] = "pistol", ["revolver"] = "pistol", ["dual pistols"] = "pistol",
    ["dual revolvers"] = "pistol", ["dual guns"] = "pistol",
    ["sub-machine gun"] = "smg", ["dual sub-machine guns"] = "smg",
    ["rifle"] = "ar", ["carbine"] = "ar",
    ["light machine gun"] = "lmg",
    ["shotgun"] = "shotgun",
    ["designated marksman rifle"] = "sniper", ["sniper rifle"] = "sniper",
    ["launcher"] = "special", ["bow"] = "special"
}

-- Section 5.2: the first option id that contains one of these substrings names its slot. Ammo is checked before
-- Magazine so that ammunition ids such as am_magnum are not named by their "mag" substring.
lib.SlotNames = {
    { match = { "si_", "sight", "scope", "optic" }, name = "Optic" },
    { match = { "br_", "supp", "muzzle", "barrel" }, name = "Muzzle" },
    { match = { "fg_", "grip" }, name = "Grip" },
    { match = { "laser", "flashlight", "light" }, name = "Laser" },
    { match = { "am_", "ammo", "sg_" }, name = "Ammo" },
    { match = { "mag", "drum" }, name = "Magazine" },
    { match = { "ub_", "gl", "launcher" }, name = "Underbarrel" },
    { match = { "skin", "camo", "reskin" }, name = "Camo" }
}

lib.VisualKeys = {
    Skin = true, MaterialTable = true, MaterialTable_V = true, MaterialTable_W = true, ViewModelBodygroups = true,
    WorldModelBodygroups = true, Bodygroups_V = true, Bodygroups_W = true
}
lib.ElementKeys = { ViewModelElements = true, WorldModelElements = true }

-- Section 5.6: the TFA stats behind each PW.OptionStats field, as { path, share }.
lib.OptionStatKeys = {
    damage = { { "Primary.Damage", 1 }, { "Primary.NumShots", 1 } },
    range = { { "Primary.Range", 1 } },
    rpm = { { "Primary.RPM", 1 } },
    recoil = { { "Primary.KickUp", 1 / 3 }, { "Primary.KickDown", 1 / 3 }, { "Primary.KickHorizontal", 1 / 3 } },
    spread = { { "Primary.Spread", 1 }, { "Primary.IronAccuracy", 0.5 } },
    adsTime = { { "IronSightTime", 1 } },
    moveSpeed = { { "RegularMoveSpeedMultiplier", 1 }, { "AimingDownSightsSpeedMultiplier", 0.5 } },
    reloadTime = { { "ProceduralReloadTime", 1 } }
}

-- Section 5.5 and 6.4: session sets, restored on ShutDown. sv_tfa_cmenu 0 closes the context-menu key path;
-- Apply depends on sv_tfa_attachments_enabled 1. The client keeps no saved choices (no refused requests).
lib.LockConVars = { sv_tfa_cmenu = "0", sv_tfa_attachments_enabled = "1" }
lib.ClientLockConVars = { cl_tfa_attachments_persist_enabled = "0" }
-- 09-hud.md d.1: Private War draws its own hitmarker and hints; TFA's ammo HUD is hidden through HUDShouldDraw.
lib.ClientHudConVars = { cl_tfa_hud_hitmarker_enabled = "0", cl_tfa_hud_keybindhints_enabled = "0" }
lib.HiddenHud = { TFA_HUDAmmo = true, TFA_HUDFallback = true }

-- The session state of this realm, kept across a reload. applying and pending have weak keys: a removed weapon
-- leaves them on its own.
local kept = rawget(PW, "_Tfa") --[[@as PW.TfaStore?]]
if kept == nil then
    PW._Tfa = {
        lock = { on = false, saved = {} }, clientLock = { on = false, saved = {} }, hud = { on = false, saved = {} },
        perf = { on = false, saved = {} }, memo = { values = {} },
        applying = setmetatable({}, { __mode = "k" }), pending = setmetatable({}, { __mode = "k" })
    }
end
-- The memo starts empty on every load: a reload may change how its values are computed.
PW._Tfa.memo = { revision = nil, values = {} }

function lib.Revision()
    local tfa = rawget(_G, "TFA") --[[@as TFALib?]]
    local atts = tfa ~= nil and tfa.Attachments ~= nil and tfa.Attachments.Atts or nil
    if atts == nil then return "none" end
    return tostring(atts) .. ":" .. table.Count(atts)
end

if SERVER then AddCSLuaFile("privatewar/modules/tfa/sh_rules.lua") end
include("privatewar/modules/tfa/sh_rules.lua")
