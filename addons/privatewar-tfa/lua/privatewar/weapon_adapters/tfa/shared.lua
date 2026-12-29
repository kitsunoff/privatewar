-- TFA weapon adapter (T-3.7; changes/planned/tfa-integration.md section 4; notes/33; 04-weapons.md d.1, d.2, d.4,
-- d.6). Shared part: discovery, catalogue, stats, slots and options, option stats, state, bot fire info and input
-- rules. The server part (Validate, Apply, the lock, PrepareForBot, BotAction) is in init.lua. Pure rules live in
-- the module tfa (PW.Tfa); this file is the thin glue over TFA's public tables and weapon methods.
--
-- Priority 100: above the fallback sweps (-100); ARC9 claims are disjoint (weapons.IsBasedOn). Not implemented
-- (core defaults): PreviewBuildStats, GetIcon, IsSelectionCosmetic, SuppressDefaultAmmo (Give(class, true) gives no
-- TFA ammo, notes/33 section 11 item 4), IsHeadshot, GetDisplayName, InstallStatMods and RefreshStatMods (the global
-- TFA_GetStat and TFA_AnimationRate hooks of the module need no per-instance install, notes/12 section 4.1).
if not PW or PW.API ~= 1 then return end

ADAPTER.Priority = 100
ADAPTER.Short = "TFA"

if SERVER then AddCSLuaFile("privatewar/weapon_adapters/tfa/sh_potato.lua") end
include("privatewar/weapon_adapters/tfa/sh_potato.lua")

---@return boolean
function ADAPTER:IsAvailable()
    local tfa = rawget(_G, "TFA") --[[@as TFALib?]]
    return tfa ~= nil and tfa.Attachments ~= nil
end

---@param class string
---@param swep table?
---@return boolean
function ADAPTER:Claims(class, swep)
    return swep ~= nil and weapons.IsBasedOn(class, "tfa_gun_base")
end

---@return PW.WeaponInfo[]
function ADAPTER:ListWeapons()
    ---@type PW.WeaponInfo[]
    local result = {}
    for _, listed in ipairs(weapons.GetList() --[[@as table<string, any>[] ]]) do
        local class = listed.ClassName
        local candidate = isstring(class) and not string.EndsWith(class, "_base")
            and weapons.IsBasedOn(class, "tfa_gun_base")
        local stored = candidate and PW.Tfa.Stored(class) or nil
        if stored ~= nil and stored.Spawnable == true and stored.AdminOnly ~= true then
            result[#result + 1] = PW.Tfa._InfoFrom(stored)
        end
    end
    table.sort(result, function(a, b) return a.class < b.class end)
    return result
end

---@return number
local function rangeModifier()
    local convar = GetConVar("sv_tfa_range_modifier")
    return convar ~= nil and convar:GetFloat() or 0.5
end

---@param class string
---@return PW.Stats
function ADAPTER:GetBaseStats(class)
    local stored = PW.Tfa.Stored(class)
    if stored == nil then return {} end
    return PW.Tfa._StatsFrom(stored, rangeModifier())
end

local primaryPaths = { "Damage", "NumShots", "RPM", "Delay", "ClipSize", "KickUp", "KickDown", "KickHorizontal",
    "Spread", "RangeFalloffLUT", "Range", "RangeFalloff", "MinRangeStartFalloff", "MaxFalloff", "FalloffByMeter" }

---Live stats through TFA's stat pipeline. Without a valid owner TFA returns the weapon's own values without
---attachments (notes/33 section 1 item 6): documented, not worked around.
---@param wep Weapon
---@return PW.Stats
function ADAPTER:GetLiveStats(wep)
    local gun = wep --[[@as PW.TfaWeapon]]
    ---@type table<string, any>
    local primary = {}
    for _, name in ipairs(primaryPaths) do primary[name] = gun:GetStatL("Primary." .. name) end
    return PW.Tfa._StatsFrom({
        Primary = primary,
        IronSightTime = gun:GetStatL("IronSightTime"),
        RegularMoveSpeedMultiplier = gun:GetStatL("RegularMoveSpeedMultiplier")
    }, rangeModifier())
end

---@param class string
---@param _build PW.Build?
---@return PW.Slot[]
function ADAPTER:GetSlots(class, _build)
    ---@type PW.Slot[]
    local result = {}
    local slots = PW.Tfa.ClassSlots(class)
    for _, slot in ipairs(slots) do
        if not slot.hidden then
            result[#result + 1] = { id = slot.id, name = slot.name, cosmetic = slot.cosmetic, default = slot.default }
        end
    end
    return result
end

---@param class string
---@param slotId PW.SlotId
---@return PW.Option[]
function ADAPTER:GetOptions(class, slotId)
    local registry = PW.Tfa.Registry()
    ---@type PW.Option[]
    local result = {}
    local slots = PW.Tfa.ClassSlots(class)
    for _, slot in ipairs(slots) do
        if slot.id == slotId and not slot.hidden then
            for _, id in ipairs(slot.options) do
                local att = registry[id]
                local name = att ~= nil and att.Name or nil
                result[#result + 1] = { id = id, name = isstring(name) and name --[[@as string]] or id,
                    cosmetic = PW.Tfa._IsCosmeticAtt(att) }
            end
        end
    end
    return result
end

---T-11.7: the class's base values (stored fields with TFA's defaults), read once per memo revision.
---@param class string
---@return table<string, any>?
local function baseValues(class)
    local lib = PW.Tfa
    local base = lib._Memo(PW._Tfa.memo, lib.Revision(), "base:" .. class, function()
        local stored = lib.Stored(class)
        if stored == nil then return false end
        ---@type table<string, any>
        local primary = {}
        local source = (istable(stored.Primary) and stored.Primary or {}) --[[@as table<string, any>]]
        for key, value in pairs(source) do primary[key] = value end
        local regular = isnumber(stored.RegularMoveSpeedMultiplier) and stored.RegularMoveSpeedMultiplier or 1
        return setmetatable({
            Primary = primary,
            IronSightTime = isnumber(stored.IronSightTime) and stored.IronSightTime or 0.3,
            RegularMoveSpeedMultiplier = regular,
            AimingDownSightsSpeedMultiplier = isnumber(stored.AimingDownSightsSpeedMultiplier)
                and stored.AimingDownSightsSpeedMultiplier or 0.8 * regular
        }, { __index = stored })
    end)
    return base ~= false and base --[[@as table<string, any>]] or nil
end

---T-11.7 (docs/api/adapter.md "Option stats"): the stat changes of an option from its TFA attachment table, with the
---weapon's AttachmentTableOverride for that option first.
---@param class string
---@param _ PW.SlotId
---@param option PW.OptionId
---@return PW.OptionStats?
function ADAPTER:GetOptionStats(class, _, option)
    local stored = PW.Tfa.Stored(class)
    local overrides = stored ~= nil and stored.AttachmentTableOverride or nil
    local override = istable(overrides) and overrides[option] or nil
    return PW.Tfa._OptionStats(PW.Tfa.Registry()[option], baseValues(class), istable(override) and override or nil)
end

---T-11.7: the attachment set (count and CRC of the sorted ids), so a cache of option levels is redone when packs
---change.
---@return string
function ADAPTER:GetOptionSetKey()
    local lib = PW.Tfa
    return lib._Memo(PW._Tfa.memo, lib.Revision(), "optionsetkey", function()
        return lib._OptionSetKey(lib.Registry())
    end) --[[@as string]]
end

---Required: TFA overrides GetPrimaryAmmoType to return the ammo name (notes/33 section 2 and section 11 item 7).
---@param wep Weapon
---@return integer
function ADAPTER:GetAmmoType(wep)
    local ammo = wep:GetPrimaryAmmoType() --[[@as any]]
    if isstring(ammo) then return game.GetAmmoID(ammo) end
    return tonumber(ammo) or -1
end

---@param wep Weapon
---@return boolean
function ADAPTER:IsReloading(wep)
    local tfa = rawget(_G, "TFA") --[[@as TFALib]]
    return tfa.Enum.ReloadStatus[(wep --[[@as PW.TfaWeapon]]):GetStatus()] == true
end

---@param wep Weapon
---@return boolean
function ADAPTER:IsAiming(wep)
    return (wep --[[@as PW.TfaWeapon]]):GetIronSights() and true or false
end

---Capacity without the chamber round.
---@param wep Weapon
---@return integer clip, integer capacity
function ADAPTER:GetClip(wep)
    local capacity = tonumber((wep --[[@as PW.TfaWeapon]]):GetStatL("Primary.ClipSize")) or wep:GetMaxClip1()
    return wep:Clip1(), math.floor(capacity)
end

---The core rule plus TFA's jam and safety: a jammed bot reloads instead of pulling the trigger.
---@param wep Weapon
---@return boolean
function ADAPTER:CanFireNow(wep)
    local gun = wep --[[@as PW.TfaWeapon]]
    if wep:GetNextPrimaryFire() > CurTime() or wep:Clip1() == 0 then return false end
    if isfunction(gun.IsJammed) and gun:IsJammed() then return false end
    if isfunction(gun.IsSafety) and gun:IsSafety() then return false end
    return true
end

---@param wep Weapon
---@return PW.FireInfo
function ADAPTER:GetFireInfo(wep)
    local gun = wep --[[@as PW.TfaWeapon]]
    local modes = gun:GetStatL("FireModes")
    local name = istable(modes) and modes[gun:GetFireMode()] or nil
    local delay = tonumber(gun:GetFireDelay()) or 0
    local info = PW.Tfa._FireInfo(name, gun:GetMaxBurst(), delay > 0 and 60 / delay or nil)
    if gun:GetStatL("Primary.Projectile") then
        local speed = tonumber(gun:GetStatL("Primary.ProjectileVelocity"))
        if speed ~= nil and speed > 0 then info.projectileSpeed = speed end
    end
    return info
end

---notes/33 section 5: the kicks scaled by the part TFA does not apply statically; recoil deflects the server shot.
---@param wep Weapon
---@return PW.Recoil
function ADAPTER:GetRecoil(wep)
    local gun = wep --[[@as PW.TfaWeapon]]
    ---@param path string
    ---@return number
    local function stat(path)
        return tonumber(gun:GetStatL(path)) or 0
    end
    local dynamic = 1 - stat("Primary.StaticRecoilFactor")
    return {
        pitch = (stat("Primary.KickUp") + stat("Primary.KickDown")) / 2 * dynamic,
        yaw = stat("Primary.KickHorizontal") * dynamic,
        affectsBotAim = true
    }
end

---notes/33 section 8: reload on release of a tap unless legacy reloads are on; IN_USE combos are key binds.
---@param wep Weapon
---@return PW.InputRules
function ADAPTER:GetInputRules(wep)
    local legacy = GetConVar("sv_tfa_reloads_legacy")
    return PW.Tfa._InputRules((wep --[[@as PW.TfaWeapon]]):IsFireModeAutomatic() and true or false,
        legacy ~= nil and legacy:GetBool())
end

---sprint_to_fire is excluded: TFA has no stat or hook for it (04-weapons.md d.6; notes/12 section 4.2).
---@return table<string, boolean>
function ADAPTER:SupportedStatMods()
    return { reload_time = true, draw_time = true, ads_time = true, recoil = true, spread = true }
end
