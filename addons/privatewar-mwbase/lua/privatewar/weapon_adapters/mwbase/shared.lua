-- MW Base weapon adapter (T-3.8; changes/planned/mwbase-integration.md section 5; notes/29; 04-weapons.md d.1, d.2,
-- d.4, d.6). Shared part: discovery, catalogue, stats, slots and options, option stats, state, bot fire info and
-- input rules, stat modifiers. The server part (Validate, Apply, the lock, PrepareForBot, BotAction, IsHeadshot) is in
-- init.lua. Pure rules live in the module mwbase (PW.MwBase); this file is the thin glue over MW Base's public tables
-- and weapon methods.
--
-- Priority 100 (same as ARC9 and TFA); claims are disjoint (weapons.IsBasedOn). Not implemented (core defaults):
-- GetIcon, SuppressDefaultAmmo (Primary.DefaultClip is already 0), GetAmmoType, GetDisplayName.
if not PW or PW.API ~= 1 then return end

ADAPTER.Priority = 100
ADAPTER.Short = "MW"

if SERVER then AddCSLuaFile("privatewar/weapon_adapters/mwbase/sh_potato.lua") end
include("privatewar/weapon_adapters/mwbase/sh_potato.lua")

---@return boolean
function ADAPTER:IsAvailable()
    return rawget(_G, "MW_ATTS") ~= nil and weapons.GetStored("mg_base") ~= nil
end

---@param class string
---@param swep table?
---@return boolean
function ADAPTER:Claims(class, swep)
    return swep ~= nil and class ~= "mg_base" and weapons.IsBasedOn(class, "mg_base")
end

---@return PW.WeaponInfo[]
function ADAPTER:ListWeapons()
    ---@type PW.WeaponInfo[]
    local result = {}
    for _, listed in ipairs(weapons.GetList() --[[@as table<string, any>[] ]]) do
        local class = listed.ClassName
        if isstring(class) and class ~= "mg_base" and weapons.IsBasedOn(class, "mg_base") and listed.Spawnable == true
            and listed.AdminOnly ~= true and istable(listed.Customization) then
            result[#result + 1] = PW.MwBase._InfoFrom(listed)
        end
    end
    table.sort(result, function(a, b) return a.class < b.class end)
    return result
end

---A copy of a cached list of flat records, so a caller that changes its list leaves the cache as it was.
---@param list table[]
---@return table[]
local function copyList(list)
    ---@type table[]
    local result = {}
    for i, entry in ipairs(list) do
        ---@type table<any, any>
        local copy = {}
        for key, value in pairs(entry --[[@as table<any, any>]]) do copy[key] = value end
        result[i] = copy
    end
    return result
end

---@param key string
---@param compute fun(): any
---@return any
local function memo(key, compute)
    local lib = PW.MwBase
    return lib._Memo(PW._MwBase.memo, lib.Revision(), key, compute)
end

---@param class string
---@return PW.Stats
function ADAPTER:GetBaseStats(class)
    local stats = memo("stats:" .. class, function()
        local stored = PW.MwBase.Stored(class)
        return stored ~= nil and PW.MwBase._StatsFrom(stored) or {}
    end) --[[@as PW.Stats]]
    return copyList({ stats })[1] --[[@as PW.Stats]]
end

---@param wep Weapon
---@return PW.Stats
function ADAPTER:GetLiveStats(wep)
    return PW.MwBase._StatsFrom(wep:GetTable() --[[@as table<string, any>]])
end

---@param list any
---@param value any
---@return boolean
local function contains(list, value)
    return istable(list) and value ~= nil and table.HasValue(list --[[@as table]], value)
end

-- A blocker may cause a live slot to revert to stock. Either direction makes the preview unsafe.
---@param selected table<string, MwAttachment>
---@return boolean
local function conflict(selected)
    for id, a in pairs(selected) do
        for other, b in pairs(selected) do
            if id ~= other and (contains(a.ExcludedAttachments, other) or contains(a.ExcludedCategories, b.Category)
                or contains(b.ExcludedByAttachments, id) or contains(b.ExcludedByCategories, a.Category)) then
                return true
            end
        end
    end
    return false
end

-- Static attachment stage only (notes/29 section 2.3); no entities, owner, perks or firemode hooks.
function PW.MwBase._PreviewStats(base, customization, atts, build)
    local lib = PW.MwBase
    local clean, rejected = lib._Validate(customization, atts, build)
    if next(rejected) ~= nil then return nil end
    ---@type table<string, MwAttachment>
    local selected = {}
    ---@type string[]
    local ordered = {}
    local slots = lib._SlotsFrom(customization, atts)
    for _, slot in ipairs(slots) do
        local id = slot.default
        if id == nil or not istable(atts[id]) or selected[id] ~= nil then return nil end
        selected[id] = atts[id]
        ordered[#ordered + 1] = id
    end
    if conflict(selected) then return nil end

    -- Apply starts at stock and attempts picks in numeric slot order, without retrying a reverted pick.
    -- Decline the whole preview if any step might revert a slot, even if the final pair is compatible.
    for i, slot in ipairs(slots) do
        local id = clean[slot.id]
        clean[slot.id] = nil
        if id then
            if not istable(atts[id]) or selected[id] ~= nil then return nil end
            selected[ordered[i]] = nil
            selected[id] = atts[id]
            ordered[i] = id
            if conflict(selected) then return nil end
        end
    end
    if next(clean) ~= nil then return nil end
    local changed = table.Copy(base) --[[@as table<string, any>]]
    for _, id in ipairs(ordered) do
        local att = selected[id]
        if att.Stats ~= nil and (not isfunction(att.Stats) or not pcall(att.Stats, table.Copy(att), changed)) then
            return nil
        end
    end
    return lib._StatsFrom(changed)
end

---@param class string
---@param build PW.Build
---@return PW.Stats?
function ADAPTER:PreviewBuildStats(class, build)
    local lib = PW.MwBase
    local base, slots = lib.Stored(class), lib.Customization(class)
    if base == nil or slots == nil then return nil end
    local ok, stats = pcall(lib._PreviewStats, base, slots, lib.Registry(), build)
    return ok and stats or nil
end

---@param class string
---@param _build PW.Build?
---@return PW.Slot[]
function ADAPTER:GetSlots(class, _build)
    return copyList(memo("slots:" .. class, function()
        return PW.MwBase._SlotsFrom(PW.MwBase.Customization(class), PW.MwBase.Registry())
    end) --[[@as PW.Slot[] ]])
end

---@param class string
---@param id PW.SlotId
---@return PW.Option[]
function ADAPTER:GetOptions(class, id)
    return copyList(memo("options:" .. class .. "|" .. tostring(id), function()
        return PW.MwBase._OptionsFrom(PW.MwBase.Customization(class), id, PW.MwBase.Registry(), CLIENT)
    end) --[[@as PW.Option[] ]])
end

---@param class string
---@param id PW.SlotId
---@param option PW.OptionId
---@return boolean?
function ADAPTER:IsSelectionCosmetic(class, id, option)
    if not self:IsAvailable() then return nil end
    return PW.MwBase._IsCosmetic(PW.MwBase.Customization(class), PW.MwBase.Registry(), id, option)
end

---T-11.7: the option's stat changes, from its Stats function run on a copy of the class table (MW Base attachments
---change stats in code, not in data). nil when it fails or changes nothing numeric.
---@param class string
---@param _ PW.SlotId
---@param option PW.OptionId
---@return PW.OptionStats?
function ADAPTER:GetOptionStats(class, _, option)
    local stats = memo("optionstats:" .. class .. "|" .. tostring(option), function()
        local base = PW.MwBase.Stored(class)
        local att = PW.MwBase.Registry()[option]
        if base == nil or att == nil or not isfunction(att.Stats) then return false end
        local changed = table.Copy(base) --[[@as table<string, any>]]
        local ok = pcall(att.Stats, att, changed)
        return ok and PW.MwBase._OptionStats(base, changed) or false
    end)
    return stats ~= false and stats --[[@as PW.OptionStats]] or nil
end

---T-11.7: the attachment set (names and count), so a cache of option levels is redone when packs change.
---@return string
function ADAPTER:GetOptionSetKey()
    return memo("optionsetkey", function()
        return PW.MwBase._OptionSetKey(PW.MwBase.Registry())
    end) --[[@as string]]
end

---@param wep Weapon
---@return boolean
function ADAPTER:IsReloading(wep)
    return (wep --[[@as PW.MwBaseWeapon]]):HasFlag("Reloading") and true or false
end

---@param wep Weapon
---@return boolean
function ADAPTER:IsAiming(wep)
    return (wep --[[@as PW.MwBaseWeapon]]):HasFlag("Aiming") and true or false
end

---MW Base fills ClipSize (not the chambered round) at spawn.
---@param wep Weapon
---@return integer clip, integer capacity
function ADAPTER:GetClip(wep)
    return wep:Clip1(), wep:GetMaxClip1()
end

---@param wep Weapon
---@return boolean
function ADAPTER:CanFireNow(wep)
    local gun = wep --[[@as PW.MwBaseWeapon]]
    return gun:Clip1() ~= 0 and CurTime() > gun:GetNextPrimaryFire() and gun:HasFlag("Rechambered")
        and not gun:HasFlag("Lowered")
end

---@param wep Weapon
---@return PW.FireInfo
function ADAPTER:GetFireInfo(wep)
    local gun = wep --[[@as PW.MwBaseWeapon]]
    local primary = istable(gun.Primary) and gun.Primary or {}
    local projectile = istable(gun.Projectile) and gun.Projectile or nil
    local speed = projectile ~= nil and projectile.Speed or nil
    local gravity = projectile ~= nil and projectile.Gravity or nil
    return {
        kind = PW.MwBase._FireKind({ lowered = gun:HasFlag("Lowered") }, primary),
        burst = math.max(1, tonumber(primary.BurstRounds) or 1),
        rpm = tonumber(primary.RPM) or 600,
        adsKey = gun.UseLauncherLogic == true and IN_ATTACK or IN_ATTACK2,
        projectileSpeed = isnumber(speed) and speed or nil,
        projectileGravity = isnumber(gravity) and gravity or nil
    }
end

---@param wep Weapon
---@return PW.InputRules
function ADAPTER:GetInputRules(wep)
    return PW.MwBase._BotRules(wep:GetTable() --[[@as table<string, any>]])
end

---@return table<string, boolean>
function ADAPTER:SupportedStatMods()
    return { reload_time = true, draw_time = true, ads_time = true, sprint_to_fire = true, recoil = true,
        spread = true }
end

---The global OnBuildCustomizedGun listener PW.MwBase.StatMods does the work: nothing to install per weapon.
---@param _wep Weapon
function ADAPTER:InstallStatMods(_wep)
end

---A rebuild applies the owner's current multipliers; never mid-reload (it would reset the reload's timers), so a
---reloading weapon is rebuilt by the module once the reload ends.
---@param wep Weapon
function ADAPTER:RefreshStatMods(wep)
    local gun = wep --[[@as PW.MwBaseWeapon]]
    if not IsValid(gun) or not isfunction(gun.BuildCustomizedGun) then return end
    if gun:HasFlag("Reloading") then
        PW.MwBase.DeferRefresh(gun)
        return
    end
    gun:BuildCustomizedGun()
end
