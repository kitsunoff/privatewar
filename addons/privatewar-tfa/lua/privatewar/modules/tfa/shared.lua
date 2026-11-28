-- TFA integration module (T-3.7; changes/planned/tfa-integration.md; notes/33; 04-weapons.md d.2, d.4, d.6, d.7).
-- Shared. Ships in the separate addon privatewar-tfa and loads only with the gamemode (it lives under
-- lua/privatewar/, which only the gamemode's loader reads). Owns what is base-specific and not per weapon class:
-- the data tables and pure rules the tfa adapter uses (sh_rules.lua, sh_build.lua), the session state PW._Tfa and,
-- in init.lua and cl_init.lua, the customization lock and the session ConVar sets.
if not PW or PW.API ~= 1 then return end

MODULE.Name = "TFA integration"

-- 04-weapons.md d.7: the performance profile, a host setting (Host section of SETTINGS); sh_perf.lua.
MODULE.Settings = {
    perf = {
        scope = "server", type = "enum", default = "deck", options = { "deck", "off" },
        label = "TFA performance profile",
        description = "deck (recommended) trades TFA's visual effects for frame time on the Steam Deck: no scope " ..
            "background blur, half-resolution scope render targets, short-lived shell casings, no muzzle and " ..
            "ejection smoke, hitscan bullets without ricochets. off restores your own TFA settings and leaves them " ..
            "alone."
    }
}

local lib = (rawget(PW, "Tfa") or {}) --[[@as PW.TfaLib]]
PW.Tfa = lib

-- Modules load in id order, so weapons_core, which owns the shared ConVar helper PW.WeaponConVars, loads after this
-- module: include the helper here when it is not there yet (the file only defines functions, so a second include by
-- weapons_core is harmless).
if rawget(PW, "WeaponConVars") == nil then
    if SERVER then AddCSLuaFile("privatewar/modules/weapons_core/sh_convars.lua") end
    include("privatewar/modules/weapons_core/sh_convars.lua")
end

-- Section 5.1: TFA weapon types (lower case) to PW categories. Grenade, Melee and Weapon have none. SWEP.Type is
-- free text: the installed packs also use "Handgun", "Submachine Gun" and "Assault Rifle" (step 0 check).
lib.Categories = {
    ["pistol"] = "pistol", ["machine pistol"] = "pistol", ["revolver"] = "pistol", ["dual pistols"] = "pistol",
    ["dual revolvers"] = "pistol", ["dual guns"] = "pistol", ["handgun"] = "pistol",
    ["sub-machine gun"] = "smg", ["dual sub-machine guns"] = "smg", ["submachine gun"] = "smg",
    ["rifle"] = "ar", ["carbine"] = "ar", ["assault rifle"] = "ar",
    ["light machine gun"] = "lmg",
    ["shotgun"] = "shotgun",
    ["designated marksman rifle"] = "sniper", ["sniper rifle"] = "sniper",
    ["launcher"] = "special", ["bow"] = "special"
}

-- Section 5.2: the first option id that contains one of these substrings names its slot. Ammo is checked before
-- Magazine so that ammunition ids such as am_magnum are not named by their "mag" substring. The sight names and
-- "silencer" come from the installed packs' ids (step 0 check: iw3_att_reflex, iw3_att_acog, iw3_att_silencer).
lib.SlotNames = {
    { match = { "si_", "sight", "scope", "optic", "reflex", "acog", "eotech", "aimpoint", "holo" }, name = "Optic" },
    { match = { "br_", "supp", "silencer", "muzzle", "barrel" }, name = "Muzzle" },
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

-- Section 4 (stat-modifier hooks; 04-weapons.md d.6; notes/12 section 4): TFA stat paths to stat-mod keys. The
-- TFA_GetStat hook looks a path up here first and returns at once for every other path.
lib.StatPaths = {
    IronSightTime = "ads_time",
    ["Primary.KickUp"] = "recoil", ["Primary.KickDown"] = "recoil", ["Primary.KickHorizontal"] = "recoil",
    ["Primary.RecoilLUT_ViewPunchMult"] = "recoil", ["Primary.RecoilLUT_AnglePunchMult"] = "recoil",
    ["Primary.Spread"] = "spread", ["Primary.IronAccuracy"] = "spread",
    ProceduralReloadTime = "reload_time", ProceduralHolsterTime = "draw_time"
}

-- notes/12 section 4.2: the viewmodel activities whose animation rate (and so TFA's timing) a stat mod scales.
lib.AnimActs = {}
for key, names in pairs({
    reload_time = { "ACT_VM_RELOAD", "ACT_VM_RELOAD_EMPTY", "ACT_VM_RELOAD_SILENCED", "ACT_SHOTGUN_RELOAD_START",
        "ACT_SHOTGUN_RELOAD_FINISH" },
    draw_time = { "ACT_VM_DRAW", "ACT_VM_DRAW_EMPTY", "ACT_VM_DRAW_SILENCED", "ACT_VM_DRAW_DEPLOYED", "ACT_VM_HOLSTER",
        "ACT_VM_HOLSTER_EMPTY", "ACT_VM_HOLSTER_SILENCED" }
}) do
    for _, name in ipairs(names) do
        local act = rawget(_G, name)
        if isnumber(act) then lib.AnimActs[act --[[@as integer]]] = key --[[@as PW.StatModKey]] end
    end
end

function lib._AnimKey(act)
    if act == nil then return nil end
    return lib.AnimActs[act]
end

function lib._StatValue(value, mult)
    if not isnumber(value) or mult == 1 then return nil end
    return value * mult
end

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

-- Thin glue over TFA's tables, shared by the adapter's realms. weapons.Get copies the whole SWEP table with its
-- bases: the merged copy and the slots of a class are read once per revision. Callers only read the results.

function lib.Registry()
    local tfa = rawget(_G, "TFA") --[[@as TFALib?]]
    return tfa ~= nil and tfa.Attachments ~= nil and tfa.Attachments.Atts or {}
end

function lib.Stored(class)
    local stored = lib._Memo(PW._Tfa.memo, lib.Revision(), "stored:" .. class, function()
        return weapons.Get(class) or false
    end)
    return stored ~= false and stored --[[@as table<string, any>]] or nil
end

function lib.ClassSlots(class)
    local entry = lib._Memo(PW._Tfa.memo, lib.Revision(), "slots:" .. class, function()
        local stored = lib.Stored(class)
        local slots, skipped = lib._SlotsOf(stored ~= nil and stored.Attachments or nil, lib.Registry())
        return { slots = slots, skipped = skipped }
    end) --[[@as { slots: PW.TfaSlot[], skipped: integer }]]
    return entry.slots, entry.skipped
end

-- Stat modifiers (section 4), both realms for prediction. TFA_GetStat runs on every stat read, after TFA's cache:
-- one table lookup first, and nil (not the value) when nothing changes, so other addons' handlers still run.
PW.HookFor(MODULE, "TFA_GetStat", function(_, wep, path, value)
    local key = lib.StatPaths[path]
    if key == nil then return nil end
    return lib._StatValue(value, PW.GetStatMod(wep:GetOwner() --[[@as Player]], key))
end)

-- The animation rate of reloads, draws and holsters; TFA divides its activity lengths by the same rate, so timing
-- and animation scale together. Classified by the activity (or the sequence's activity), never by GetStatus: the
-- reload animation is sent before the status changes (notes/12 section 4.2).
PW.HookFor(MODULE, "TFA_AnimationRate", function(_, wep, ani, rate)
    if not isnumber(rate) then return nil end
    local key = lib._AnimKey(ani)
    local viewModel = (wep --[[@as PW.TfaWeapon]]).OwnerViewModel
    if key == nil and isnumber(ani) and IsValid(viewModel) then
        key = lib._AnimKey((viewModel --[[@as Entity]]):GetSequenceActivity(ani))
    end
    if key == nil then return nil end
    local mult = PW.GetStatMod(wep:GetOwner() --[[@as Player]], key)
    if mult == 1 or mult <= 0 then return nil end
    return rate / mult
end)

if SERVER then AddCSLuaFile("privatewar/modules/tfa/sh_rules.lua") end
include("privatewar/modules/tfa/sh_rules.lua")
if SERVER then AddCSLuaFile("privatewar/modules/tfa/sh_perf.lua") end
include("privatewar/modules/tfa/sh_perf.lua")
