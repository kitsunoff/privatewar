-- TFA integration, pure rules (T-3.7; changes/planned/tfa-integration.md section 5; notes/33 sections 2 and 3).
-- Shared, plain data in and out: the weapon type and its PW category, static stats, attachment slots and their
-- names, cosmetic options, the effective build, static validation, the lock answer, fire info, input rules, the clip
-- after Apply, the read-back of a build and the option stats of the unlock levels. The glue (the adapter and the
-- module's init.lua and cl_init.lua) reads TFA's tables and weapon methods and passes plain values here.

local lib = PW.Tfa

local metresPerUnit = 0.0254

---@param value any
---@return number?
local function positive(value)
    if isnumber(value) and value > 0 and value < math.huge then return value --[[@as number]] end
    return nil
end

---@param value any
---@return number?
local function finite(value)
    if isnumber(value) and value == value and value > -math.huge and value < math.huge then
        return value --[[@as number]]
    end
    return nil
end

---@param swep table<string, any>
---@return table<string, any>
local function primaryOf(swep)
    local primary = swep.Primary
    return istable(primary) and primary --[[@as table<string, any>]] or {}
end

---@param primary table<string, any>
---@return string
local function ammoOf(primary)
    return string.lower(tostring(primary.Ammo or ""))
end

---@param primary table<string, any>
---@return number?
local function rpmOf(primary)
    local delay = positive(primary.Delay)
    return positive(primary.RPM) or (delay ~= nil and 60 / delay or nil)
end

-- notes/33 section 2: TFA's own weapon type autodetection order, mirrored from the documented rule list over the
-- stored fields only (an instance's GetType may also see values autodetected at Initialize).
function lib._TypeOf(swep)
    if isstring(swep.Type) and swep.Type ~= "" then return swep.Type --[[@as string]] end
    local primary = primaryOf(swep)
    local ammo, hold = ammoOf(primary), string.lower(tostring(swep.HoldType or ""))
    local rpm, auto = rpmOf(primary) or 600, primary.Automatic == true
    if primary.Projectile ~= nil and primary.Projectile ~= "" then
        return swep.IsGrenade == true and "Grenade" or "Launcher"
    end
    if ammo == "buckshot" then return "Shotgun" end
    if ammo == "pistol" then return auto and "Sub-Machine Gun" or "Pistol" end
    if ammo == "357" then return "Revolver" end
    local scoped = swep.Scoped == true or swep.Scoped_3D == true
    if (scoped and rpm < 600) or ammo == "sniperpenetratedround" then
        return (rpm <= 100 or ammo == "sniperpenetratedround") and "Sniper Rifle" or "Designated Marksman Rifle"
    end
    if hold == "pistol" or hold == "revolver" then return auto and "Machine Pistol" or "Pistol" end
    if hold == "duel" then return "Dual Pistols" end
    if ammo == "ar2" then
        if (positive(primary.ClipSize) or 0) >= 60 then return "Light Machine Gun" end
        return hold == "smg" and "Carbine" or "Rifle"
    end
    if ammo == "smg1" or hold == "smg" then return "Sub-Machine Gun" end
    if swep.IsMelee == true then return "Melee" end
    if swep.IsBow == true then return "Bow" end
    return "Weapon"
end

function lib._CategoryOf(typeName)
    return lib.Categories[string.lower(tostring(typeName))]
end

function lib._InfoFrom(swep)
    local typeName = lib._TypeOf(swep)
    local kind = "gun"
    if swep.IsGrenade == true then
        kind = "throwable"
    elseif swep.IsMelee == true then
        kind = "melee"
    elseif string.lower(typeName) == "launcher" then
        kind = "launcher"
    end
    local category = (kind == "gun" or kind == "launcher") and lib._CategoryOf(typeName) or nil
    local slot = 1
    if kind == "melee" or kind == "throwable" then
        slot = 3
    elseif category == "pistol" then
        slot = 2
    end
    local class = tostring(swep.ClassName)
    return {
        class = class,
        name = isstring(swep.PrintName) and swep.PrintName --[[@as string]] or class,
        kind = kind --[[@as PW.WeaponKind]],
        category = category,
        slot = slot
    }
end

---@param lut table<string, any>
---@return number? near, number? far, number? farDamage
local function lutRange(lut)
    local points = istable(lut.lut) and lut.lut --[[@as table<integer, table<string, any>>]] or {}
    local units = string.lower(tostring(lut.units or "meters"))
    local scale = (units == "inches" or units == "inch" or units == "hammer" or units == "hu") and metresPerUnit or 1
    local near, far, lowest = nil, nil, nil
    for index, point in ipairs(points) do
        local range, damage = finite(point.range), finite(point.damage)
        if range ~= nil and damage ~= nil then
            if damage >= 0.99 then
                near = range * scale
            elseif index == 1 and near == nil then
                near = 0
            end
            if lowest == nil or damage < lowest then far, lowest = range * scale, damage end
        end
    end
    if far == nil then return nil, nil, nil end
    return near or 0, far, lowest
end

function lib._RangeOf(primary, rangeModifier)
    if istable(primary.RangeFalloffLUT) then
        return lutRange(primary.RangeFalloffLUT --[[@as table<string, any>]])
    end
    local range, falloff = positive(primary.Range), finite(primary.RangeFalloff)
    if range ~= nil and falloff ~= nil then
        return range * falloff * metresPerUnit, range * metresPerUnit, 1 - (finite(rangeModifier) or 0.5)
    end
    local start, maxFalloff, perMetre = finite(primary.MinRangeStartFalloff), finite(primary.MaxFalloff),
        positive(primary.FalloffByMeter)
    if start ~= nil and maxFalloff ~= nil and perMetre ~= nil then
        local damage = positive(primary.Damage)
        local fraction = damage ~= nil and math.max(0, 1 - maxFalloff / damage) or nil
        return start, start + maxFalloff / perMetre, fraction
    end
    return nil, nil, nil
end

function lib._StatsFrom(swep, rangeModifier)
    local primary = primaryOf(swep)
    local pellets = math.max(1, math.floor(finite(primary.NumShots) or 1))
    local damage = finite(primary.Damage)
    local damageNear = (damage ~= nil and damage > 0.01) and damage * pellets or nil
    local rangeNear, rangeFar, farDamage = lib._RangeOf(primary, rangeModifier)
    local up, down, side = finite(primary.KickUp), finite(primary.KickDown), finite(primary.KickHorizontal)
    local clip = positive(primary.ClipSize)
    return {
        damageNear = damageNear,
        damageFar = (damageNear ~= nil and farDamage ~= nil) and damageNear * farDamage or nil,
        rangeNear = rangeNear,
        rangeFar = rangeFar,
        rpm = rpmOf(primary),
        magazine = clip ~= nil and math.floor(clip) or nil,
        adsTime = positive(swep.IronSightTime) or 0.3,
        moveMult = positive(swep.RegularMoveSpeedMultiplier) or 1,
        pellets = pellets,
        recoil = (up ~= nil and down ~= nil and side ~= nil) and (up + down) / 2 + side / 2 or nil,
        spread = finite(primary.Spread),
        sprintToFire = nil
    }
end

---@param lower string a lower-case option id
---@return string?
local function nameOf(lower)
    for _, rule in ipairs(lib.SlotNames) do
        for _, part in ipairs(rule.match) do
            if string.find(lower, part, 1, true) then return rule.name end
        end
    end
    return nil
end

function lib._SlotName(ids, cat)
    for _, id in ipairs(ids) do
        local name = nameOf(string.lower(id))
        if name ~= nil then return name end
    end
    return "Slot " .. tostring(cat)
end

function lib._IsCosmeticAtt(att)
    local tbl = istable(att) and att.WeaponTable or nil
    if not istable(tbl) or next(tbl) == nil then return false end
    for key in pairs(tbl --[[@as table<string, any>]]) do
        if not lib.VisualKeys[key] and not lib.ElementKeys[key] then return false end
    end
    return true
end

---The class pre-selection of a category (sel as id or as index into atts), else its default field.
---@param data table<string, any>
---@param registry table<string, table>
---@return string?
local function defaultOf(data, registry)
    local atts = istable(data.atts) and data.atts --[[@as string[] ]] or {}
    local sel = data.sel
    local chosen = isnumber(sel) and atts[sel] or sel
    if isstring(chosen) and chosen ~= "" and registry[chosen] ~= nil then return chosen --[[@as string]] end
    local fallback = data.default
    if isstring(fallback) and fallback ~= "" and registry[fallback] ~= nil then return fallback --[[@as string]] end
    return nil
end

---The registered options of a category in pack order and whether every one of them is cosmetic.
---@param data table<string, any>
---@param registry table<string, table>
---@return string[] options, boolean cosmetic
local function optionsOf(data, registry)
    ---@type string[]
    local options = {}
    local cosmetic = true
    local atts = (istable(data.atts) and data.atts or {}) --[[@as any[] ]]
    for _, id in ipairs(atts) do
        if isstring(id) and registry[id] ~= nil then
            options[#options + 1] = id
            cosmetic = cosmetic and lib._IsCosmeticAtt(registry[id])
        end
    end
    return options, cosmetic
end

function lib._SlotsOf(attachments, registry)
    ---@type PW.TfaSlot[]
    local slots = {}
    local skipped = 0
    for cat, data in pairs(attachments or {}) do
        local numeric = isnumber(cat) and cat >= 1 and cat <= 255 and cat == math.floor(cat)
        local options, cosmetic = optionsOf(istable(data) and data or {}, registry)
        if not numeric then
            -- The merged copy of weapons.Get keeps the inheritance link BaseClass in Attachments: not a category.
            if cat ~= "BaseClass" then skipped = skipped + 1 end
        elseif #options > 0 then
            slots[#slots + 1] = { id = tostring(cat), cat = cat --[[@as integer]], options = options,
                name = lib._SlotName(options, cat), cosmetic = cosmetic, hidden = data.hidden == true,
                default = defaultOf(data --[[@as table<string, any>]], registry) }
        end
    end
    table.sort(slots, function(a, b) return a.cat < b.cat end)
    return slots, skipped
end

function lib._EffectiveBuild(slots, build)
    ---@type table<integer, string|false>
    local result = {}
    for _, slot in ipairs(slots) do
        ---@type string|false|nil
        local wanted = nil
        if not slot.hidden then wanted = build[slot.id] end
        if wanted == nil then wanted = slot.default end
        result[slot.cat] = isstring(wanted) and wanted --[[@as string]] or false
    end
    return result
end

function lib._LockAnswer(locked, applying, pending)
    if locked and not applying and not pending then return false end
    return nil
end

function lib._FireInfo(modeName, maxBurst, rpm)
    local name = string.lower(tostring(modeName or ""))
    local kind, burst = "semi", 1
    if string.find(name, "safe", 1, true) then
        kind = "safe"
    elseif string.find(name, "auto", 1, true) then
        kind = "auto"
    elseif string.find(name, "burst", 1, true) then
        kind = "burst"
        burst = math.max(2, math.floor(positive(maxBurst) or tonumber(string.match(name, "%d+")) or 3))
    end
    return { kind = kind, burst = burst, rpm = positive(rpm) or 600, adsKey = IN_ATTACK2 }
end

function lib._InputRules(automatic, legacyReloads)
    return {
        releaseBetweenShots = not automatic,
        reloadTap = not legacyReloads,
        reloadTapMax = 0.3,
        forbidWithAttack = IN_USE,
        forbidWithReload = IN_USE,
        noSprintWhileFiring = true,
        sprintToFire = 0.31,
        reselectEveryTick = true
    }
end

function lib._ClipAfterApply(clip, oldCapacity, newCapacity)
    if clip == oldCapacity or clip > newCapacity then return newCapacity end
    return clip
end

function lib._ReadBuild(attachments, build)
    ---@type PW.Build
    local result = {}
    for id in pairs(build) do
        ---@type table<string, any>
        local data = {}
        local found = attachments ~= nil and attachments[tonumber(id) or -1] or nil
        if istable(found) then data = found --[[@as table<string, any>]] end
        local sel = data.sel
        local atts = (istable(data.atts) and data.atts or {}) --[[@as any[] ]]
        local chosen = isnumber(sel) and atts[sel] or sel
        result[id] = (isstring(chosen) and chosen ~= "") and chosen --[[@as string]] or false
    end
    return result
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

if SERVER then AddCSLuaFile("privatewar/modules/tfa/sh_build.lua") end
include("privatewar/modules/tfa/sh_build.lua")
