-- MW Base integration module (T-3.8; changes/planned/mwbase-integration.md; notes/29; 04-weapons.md d.2, d.4, d.6,
-- d.7). Shared. Ships in the separate addon privatewar-mwbase and loads only with the gamemode (it lives under
-- lua/privatewar/, which only the gamemode's loader reads). Owns what is base-specific and not per weapon class: the
-- pure helpers the mwbase adapter uses (catalogue info, stats, slots, options), the session state PW._MwBase, the
-- stat-modifier listener on MW Base's build hook and, in init.lua and cl_init.lua, the customization lock, the HUD
-- set and the performance profile (sh_perf.lua).
if not PW or PW.API ~= 1 then return end

MODULE.Name = "MW Base integration"

-- 04-weapons.md d.7: the performance profile, a host setting (Host section of SETTINGS); sh_perf.lua.
MODULE.Settings = {
    perf = {
        scope = "server", type = "enum", default = "deck", options = { "deck", "off" },
        label = "MW Base performance profile",
        description = "deck (recommended) trades MW Base's effects for frame time on the Steam Deck: no reverb " ..
            "traces (guns always use the outdoor sound layer), no ricochet bullets, no shell casings from other " ..
            "players, no blur or explosion debris, debug overlays off. off restores your own MW Base settings and " ..
            "leaves MW Base alone."
    }
}

local module = MODULE
local lib = (rawget(PW, "MwBase") or {}) --[[@as PW.MwBaseLib]]
PW.MwBase = lib

-- Modules load in id order, so weapons_core, which owns the shared ConVar helper PW.WeaponConVars, loads after this
-- module: include the helper here when it is not there yet (the file only defines functions, so a second include by
-- weapons_core is harmless).
if rawget(PW, "WeaponConVars") == nil then
    if SERVER then AddCSLuaFile("privatewar/modules/weapons_core/sh_convars.lua") end
    include("privatewar/modules/weapons_core/sh_convars.lua")
end

-- Section 5: lower-case SubCategory to PW category. The installed packs also use "Specials" (a minigun), which has
-- no entry and so no category (notes/29 "Installed version check").
lib.Categories = {
    ["assault rifles"] = "ar", ["submachine guns"] = "smg", ["shotguns"] = "shotgun", ["sniper rifles"] = "sniper",
    ["marksman rifles"] = "sniper", ["light machine guns"] = "lmg", ["lightmachine guns"] = "lmg",
    ["pistols"] = "pistol", ["launchers"] = "special"
}

-- Section 6.1: session sets, restored on ShutDown. The lock closes MW Base's own menu and its mgbase_customize_att
-- receiver (04-weapons.md d.2); a host limit above 0 would silently revert gamemode builds. 09-hud.md d.1: MW Base's
-- firemode HUD and control tips are hidden, its crosshair stays.
lib.LockConVars = { mgbase_sv_customization = "0", mgbase_sv_customization_limit = "0" }
lib.ClientHudConVars = { mgbase_hud_firemode = "0", mgbase_hud_controls = "0" }

-- notes/12 section 3.3: the animations whose Fps a stat mod divides (MW Base derives every timer from Length / (Fps /
-- 30)). Lower-case names; a trailing "*" matches by prefix (every reload variant a pack names).
lib.StatAnims = {
    reload_time = { "reload*" },
    draw_time = { "draw", "equip", "holster" },
    ads_time = { "ads_in", "ads_out" },
    sprint_to_fire = { "sprint_out", "super_sprint_out" }
}

-- The session state of this realm, kept across a reload.
local kept = rawget(PW, "_MwBase") --[[@as PW.MwBaseStore?]]
if kept == nil then
    PW._MwBase = { lock = { on = false, saved = {} }, hud = { on = false, saved = {} },
        perf = { on = false, saved = {} }, memo = { values = {} } }
end
-- The memo starts empty on every load: a reload may change how its values are computed.
PW._MwBase.memo = { revision = nil, values = {} }

---@param value any
---@return number?
local function num(value)
    if isnumber(value) then return value --[[@as number]] end
    return nil
end

---@param value any
---@return table<any, any>?
local function tbl(value)
    if istable(value) then return value --[[@as table<any, any>]] end
    return nil
end

---@param value any
---@return number?
local function positive(value)
    if isnumber(value) and value > 0 and value < math.huge then return value --[[@as number]] end
    return nil
end

---@param list any
---@return number?
local function mean2(list)
    local values = tbl(list)
    if values == nil or not isnumber(values[1]) or not isnumber(values[2]) then return nil end
    return (values[1] + values[2]) / 2
end

function lib._Memo(memo, revision, key, compute)
    if memo.revision ~= revision then
        memo.revision = revision
        memo.values = {}
    end
    local value = memo.values[key]
    if value == nil then
        value = compute()
        memo.values[key] = value
    end
    return value
end

function lib._InfoFrom(swep)
    local sub = string.lower(isstring(swep.SubCategory) and swep.SubCategory or "")
    ---@type PW.WeaponKind
    local kind = "gun"
    if swep.UseLauncherLogic == true or istable(swep.Explosive) then
        kind = "launcher"
    elseif sub == "melee" then
        kind = "melee"
    end
    local category = lib.Categories[sub]
    local slot = 1
    if kind == "melee" then slot = 3 elseif category == "pistol" then slot = 2 end
    return {
        class = swep.ClassName,
        name = isstring(swep.PrintName) and swep.PrintName or swep.ClassName,
        kind = kind,
        category = category,
        slot = slot
    }
end

function lib._AnimLength(animations, name)
    if not istable(animations) then return nil end
    local wanted = string.lower(name)
    ---@type table<string, any>?
    local anim = nil
    for key, value in pairs(animations --[[@as table<any, any>]]) do
        if anim == nil and isstring(key) and string.lower(key) == wanted and istable(value) then anim = value end
    end
    if anim == nil then return nil end
    local fps, length = anim.Fps, anim.Length
    -- MW Base merges a Base animation: the base's fields under the animation's own.
    local base = isstring(anim.Base) and tbl((animations --[[@as table<any, any>]])[anim.Base]) or nil
    if base ~= nil then
        if fps == nil then fps = base.Fps end
        if length == nil then length = base.Length end
    end
    if positive(fps) == nil or not isnumber(length) then return nil end
    return length / (fps / 30)
end

---Near range in metres (no fall-off start reads as 0) and far range, from a Bullet table.
---@param bullet table<any, any>?
---@return number? near, number? far
local function rangesOf(bullet)
    if bullet == nil then return nil, nil end
    local start = bullet.DropOffStartRange
    local near = start == nil and 0 or num(start)
    local effective = num(bullet.EffectiveRange)
    return near, (near ~= nil and effective ~= nil) and near + effective or nil
end

function lib._StatsFrom(t)
    local bullet, primary, cone = tbl(t.Bullet), tbl(t.Primary), tbl(t.Cone)
    local damage = bullet ~= nil and tbl(bullet.Damage) or nil
    local recoil = tbl(t.Recoil)
    local near, far = rangesOf(bullet)
    local clip = primary ~= nil and num(primary.ClipSize) or nil
    local pellets = bullet ~= nil and num(bullet.NumBullets) or nil
    return {
        damageNear = damage ~= nil and num(damage[1]) or nil,
        damageFar = damage ~= nil and num(damage[2]) or nil,
        rangeNear = near,
        rangeFar = far,
        rpm = primary ~= nil and num(primary.RPM) or nil,
        magazine = clip ~= nil and math.floor(clip) or nil,
        adsTime = lib._AnimLength(t.Animations, "Ads_In"),
        pellets = pellets ~= nil and math.floor(pellets) or nil,
        recoil = recoil ~= nil and mean2(recoil.Vertical) or nil,
        spread = cone ~= nil and num(cone.Hip) or nil,
        sprintToFire = lib._AnimLength(t.Animations, "Sprint_Out")
    }
end

-- Section 5 (T-11.7): the value behind each ratio field of PW.OptionStats, read from a weapon table.
---@type table<string, fun(t: table<string, any>): number?>
local optionReaders = {
    damage = function(t) local bullet = tbl(t.Bullet) return bullet ~= nil and mean2(bullet.Damage) or nil end,
    range = function(t)
        local _, far = rangesOf(tbl(t.Bullet))
        return far
    end,
    rpm = function(t) local primary = tbl(t.Primary) return primary ~= nil and num(primary.RPM) or nil end,
    recoil = function(t) local recoil = tbl(t.Recoil) return recoil ~= nil and mean2(recoil.Vertical) or nil end,
    adsTime = function(t) return lib._AnimLength(t.Animations, "Ads_In") end,
    sprintToFire = function(t) return lib._AnimLength(t.Animations, "Sprint_Out") end,
    reloadTime = function(t) return lib._AnimLength(t.Animations, "Reload") end
}

---changed / base when both are positive numbers, else nil.
---@param old any
---@param new any
---@return number?
local function ratio(old, new)
    local a, b = positive(old), positive(new)
    if a == nil or b == nil then return nil end
    return b / a
end

---The spread ratio: Cone.Hip with share 1, Cone.Ads with share 0.5 (the ARC9 product rule).
---@param base table<string, any>
---@param changed table<string, any>
---@return number?
local function spreadRatio(base, changed)
    local a, b = tbl(base.Cone), tbl(changed.Cone)
    if a == nil or b == nil then return nil end
    local hip, ads = ratio(a.Hip, b.Hip), ratio(a.Ads, b.Ads)
    if hip == nil and ads == nil then return nil end
    return (hip or 1) * (ads or 1) ^ 0.5
end

function lib._OptionStats(base, changed)
    ---@type table<string, number>
    local result = {}
    for field, read in pairs(optionReaders) do
        local value = ratio(read(base), read(changed))
        if value ~= nil and math.abs(value - 1) > 1e-9 then result[field] = value end
    end
    local spread = spreadRatio(base, changed)
    if spread ~= nil and math.abs(spread - 1) > 1e-9 then result.spread = spread end
    local oldPrimary, newPrimary = tbl(base.Primary), tbl(changed.Primary)
    local oldClip = oldPrimary ~= nil and num(oldPrimary.ClipSize) or nil
    local newClip = newPrimary ~= nil and num(newPrimary.ClipSize) or nil
    if oldClip ~= nil and newClip ~= nil and newClip ~= oldClip then result.magazineAdd = newClip - oldClip end
    if next(result) == nil then return nil end
    return result --[[@as PW.OptionStats]]
end

function lib._FireKind(flags, primary)
    if flags.lowered then return "safe" end
    local burst = primary ~= nil and num(primary.BurstRounds) or nil
    if burst ~= nil and burst > 1 then return "burst" end
    if primary ~= nil and primary.Automatic == true then return "auto" end
    return "semi"
end

function lib._BotRules(swep)
    local primary = tbl(swep.Primary) or {}
    local burst = num(primary.BurstRounds) or 1
    return {
        releaseBetweenShots = primary.Automatic ~= true or burst > 1,
        reloadTap = false,
        reloadTapMax = 0.3,
        forbidWithAttack = IN_USE,
        forbidWithReload = IN_USE,
        noSprintWhileFiring = true,
        sprintToFire = lib._AnimLength(swep.Animations, "Sprint_Out") or 0.25,
        reselectEveryTick = true
    }
end

if SERVER then AddCSLuaFile("privatewar/modules/mwbase/sh_rules.lua") end
include("privatewar/modules/mwbase/sh_rules.lua")

-- The hands guard's pure rules; the glue is in cl_init.lua.
if SERVER then AddCSLuaFile("privatewar/modules/mwbase/sh_hands.lua") end
include("privatewar/modules/mwbase/sh_hands.lua")

-- Thin glue over MW Base's tables, shared by the adapter's realms.

function lib.Registry()
    return rawget(_G, "MW_ATTS") --[[@as table<string, MwAttachment>?]] or {}
end

-- weapons.GetList copies the whole weapon list, so the revision is computed at most once per tick.
local revisionTick, revisionValue = -1, "none"

function lib.Revision()
    local atts = rawget(_G, "MW_ATTS") --[[@as table<string, MwAttachment>?]]
    if atts == nil then return "none" end
    local tick = engine.TickCount()
    if tick ~= revisionTick then
        revisionTick = tick
        revisionValue = tostring(atts) .. ":" .. table.Count(atts) .. ":" .. #weapons.GetList()
    end
    return revisionValue
end

-- weapons.Get copies the whole SWEP table with its bases (large for MW Base): read once per revision.
function lib.Stored(class)
    local stored = lib._Memo(PW._MwBase.memo, lib.Revision(), "stored:" .. class, function()
        return weapons.Get(class) or false
    end)
    return stored ~= false and stored --[[@as table<string, any>]] or nil
end

function lib.Customization(class)
    local stored = weapons.GetStored(class) --[[@as table<string, any>?]]
    local customization = stored ~= nil and stored.Customization or nil
    return istable(customization) and customization --[[@as table<any, any>]] or nil
end

-- Stat modifiers (04-weapons.md d.6; notes/12 section 3), both realms for prediction. Every build starts from the
-- class values (MW Base copies the class table and its Animations back first), so scaling after each build is
-- idempotent and removal is a rebuild with multipliers of 1. Only hook.Add listeners run on this hook (MW Base calls
-- it with a nil gamemode table), hence a named listener that checks the module itself.
local statKeys = { "reload_time", "draw_time", "ads_time", "sprint_to_fire", "recoil", "spread" }

---@param wep Weapon
hook.Add("OnBuildCustomizedGun", "PW.MwBase.StatMods", function(wep)
    if not module:IsValid() or not IsValid(wep) then return end
    local owner = wep:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end
    ---@type table<string, number>
    local mults = {}
    local any = false
    for _, key in ipairs(statKeys) do
        local mult = PW.GetStatMod(owner --[[@as Player]], key --[[@as PW.StatModKey]])
        if mult ~= 1 then
            mults[key] = mult
            any = true
        end
    end
    if any then lib._ScaleStats(wep:GetTable() --[[@as table<string, any>]], mults) end
end)

-- Weapons whose stat-mod rebuild waits for the end of a reload (a rebuild resets the reload's timers). Weak keys: a
-- removed weapon leaves on its own.
---@type table<PW.MwBaseWeapon, boolean>
local pending = setmetatable({}, { __mode = "k" })

function lib.DeferRefresh(wep)
    wep.pwMwStatModsPending = true
    pending[wep] = true
end

function lib.RetryPending()
    if next(pending) == nil then return end
    for wep in pairs(pending) do
        if not IsValid(wep) then
            pending[wep] = nil
        elseif not wep:HasFlag("Reloading") then
            pending[wep] = nil
            wep.pwMwStatModsPending = nil
            wep:BuildCustomizedGun()
        end
    end
end

-- The performance profile (04-weapons.md d.7); its Think also runs RetryPending (InstallRealm).
if SERVER then AddCSLuaFile("privatewar/modules/mwbase/sh_perf.lua") end
include("privatewar/modules/mwbase/sh_perf.lua")
