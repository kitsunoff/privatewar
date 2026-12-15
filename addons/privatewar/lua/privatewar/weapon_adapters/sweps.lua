-- Fallback weapon adapter (T-3.2; 04-weapons.md d.1; docs/api/adapter.md "Fallback adapter"). An ordinary entity of
-- the kind weapon_adapters that serves plain Lua SWEPs and the HL2 engine weapons, so the game works with no weapon
-- base installed.
--
-- Decisions of the lane agent:
--   1. Priority -100: below the default 0 of an adapter that sets none, so any adapter that claims a class wins.
--   2. Claims: any class with a SWEP table, and the fixed HL2 classes below (engine weapons are not Lua SWEPs:
--      weapons.GetStored returns nil for them, notes/08 section 5).
--   3. ListWeapons: spawnable, not admin-only Lua SWEPs that are not a base (a class used as the Base of another
--      SWEP, or named like "*_base"), plus the HL2 list.
--   4. Stats: Primary.* for SWEPs (PW.Adapters._StatsFromPrimary); fixed gameplay values for HL2 weapons.
-- Every other method is answered by PW.Adapters.Defaults.

ADAPTER.Priority = -100
ADAPTER.Short = "SWEP"

if SERVER then AddCSLuaFile("privatewar/modules/weapons_core/sh_hl2.lua") end
local hl2 = include("privatewar/modules/weapons_core/sh_hl2.lua") --[[@as PW.StockHL2Weapons]]

---@return boolean
function ADAPTER:IsAvailable() return true end

---@param class string
---@param swep table?
---@return boolean
function ADAPTER:Claims(class, swep)
    return swep ~= nil or hl2[class] ~= nil
end

---@param swep table<string, any>
---@return PW.WeaponKind
local function kindOf(swep)
    local holdType = swep.HoldType
    if holdType == "melee" or holdType == "melee2" or holdType == "knife" or holdType == "fist" then return "melee" end
    if holdType == "grenade" then return "throwable" end
    if holdType == "rpg" then return "launcher" end
    local primary = swep.Primary --[[@as any]]
    if istable(primary) and (isnumber(primary.Damage) or isnumber(primary.ClipSize)) then return "gun" end
    return "other"
end

---GMod slots are 0-based: pistols sit in slot 1; melee, grenades and utility go to equipment.
---@param swep table<string, any>
---@param kind PW.WeaponKind
---@return integer
local function slotOf(swep, kind)
    if kind == "melee" or kind == "throwable" or kind == "other" then return 3 end
    if swep.Slot == 1 then return 2 end
    return 1
end

---The classes that are used as the Base of another SWEP in the list.
---@param list table<string, any>[]
---@return table<string, true>
local function baseClasses(list)
    ---@type table<string, true>
    local bases = {}
    for _, swep in ipairs(list) do
        if isstring(swep.Base) then bases[swep.Base] = true end
    end
    return bases
end

---@param swep table<string, any>
---@param bases table<string, true>
---@return boolean
local function isCandidate(swep, bases)
    local class = swep.ClassName
    if not isstring(class) or swep.Spawnable ~= true or swep.AdminOnly == true then return false end
    return not bases[class] and not string.EndsWith(class, "_base") and class ~= "weapon_base"
end

---Pure over plain data: the catalogue candidates among a list of SWEP tables (weapons.GetList()), then the HL2 list.
---@param list table<string, any>[]
---@return PW.WeaponInfo[]
function ADAPTER:_ListFrom(list)
    ---@type PW.WeaponInfo[]
    local result = {}
    local bases = baseClasses(list)
    for _, swep in ipairs(list) do
        if isCandidate(swep, bases) then
            local kind = kindOf(swep)
            local printName = swep.PrintName
            result[#result + 1] = {
                class = swep.ClassName,
                name = isstring(printName) and printName or swep.ClassName,
                kind = kind,
                slot = slotOf(swep, kind)
            }
        end
    end
    local classes = table.GetKeys(hl2) --[[@as string[] ]]
    table.sort(classes)
    for _, class in ipairs(classes) do
        local info = hl2[class]
        result[#result + 1] = {
            class = class, name = info.name, kind = info.kind, category = info.category, slot = info.slot
        }
    end
    return result
end

---@return PW.WeaponInfo[]
function ADAPTER:ListWeapons()
    return self:_ListFrom(weapons.GetList() --[[@as table<string, any>[] ]])
end

---Pure over plain data: the stats of a class given its SWEP table (nil for an engine weapon).
---@param class string
---@param swep table<string, any>?
---@return PW.Stats
function ADAPTER:_StatsOf(class, swep)
    if swep == nil then
        local info = hl2[class]
        return info ~= nil and table.Copy(info.stats) or {}
    end
    local primary = swep.Primary --[[@as table?]]
    return PW.Adapters._StatsFromPrimary(istable(primary) and primary or nil)
end

---@param class string
---@return PW.Stats
function ADAPTER:GetBaseStats(class)
    return self:_StatsOf(class, weapons.GetStored(class))
end
