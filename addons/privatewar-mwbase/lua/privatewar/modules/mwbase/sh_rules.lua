-- MW Base integration, pure slot, option and stat-modifier rules (T-3.8; changes/planned/mwbase-integration.md
-- section 5; notes/12 section 3.3; notes/29 section 2.3). Shared and pure over plain tables: a class's Customization
-- table (slot number to attachment classes, index 1 is the slot default) and MW Base's attachment registry (MW_ATTS).
-- Included by shared.lua.

local lib = PW.MwBase

-- MW Base's slot for attachment conversions (SLOT_CONVERSIONS); never an offered slot.
local slotConversions = -999

function lib._SlotOf(customization, slotId)
    if not istable(customization) then return nil end
    local slot = tonumber(slotId)
    if slot == nil or slot ~= math.floor(slot) or slot == slotConversions then return nil end
    if not istable((customization --[[@as table<any, any>]])[slot]) then return nil end
    return slot --[[@as integer]]
end

---@param list string[]
---@param option string
---@return integer?
local function indexOf(list, option)
    for index, value in ipairs(list) do
        if value == option then return index end
    end
    return nil
end

---@param options string[]
---@param atts table<string, MwAttachment>
---@return boolean
local function allCosmetic(options, atts)
    if #options == 0 then return false end
    for _, id in ipairs(options) do
        local att = atts[id]
        if att == nil or att.CosmeticChange ~= true then return false end
    end
    return true
end

function lib._SlotsFrom(customization, atts)
    ---@type integer[]
    local numbers = {}
    for key in pairs(customization or {}) do
        if lib._SlotOf(customization, key) ~= nil and isnumber(key) then numbers[#numbers + 1] = key end
    end
    table.sort(numbers)
    ---@type PW.Slot[]
    local result = {}
    for _, slot in ipairs(numbers) do
        local options = (customization --[[@as table<integer, string[]>]])[slot]
        local first = options[1]
        local att = isstring(first) and atts[first] or nil
        local category = att ~= nil and att.Category or nil
        result[#result + 1] = {
            id = tostring(slot),
            name = isstring(category) and category or ("Slot " .. slot),
            cosmetic = allCosmetic(options, atts),
            default = isstring(first) and first or nil
        }
    end
    return result
end

function lib._OptionsFrom(customization, slotId, atts, withIcons)
    local slot = lib._SlotOf(customization, slotId)
    ---@type PW.Option[]
    local result = {}
    if slot == nil then return result end
    local options = (customization --[[@as table<integer, string[]>]])[slot]
    for index = 2, #options do
        local id = options[index]
        local att = isstring(id) and atts[id] or nil
        if att ~= nil then
            local icon = att.Icon
            result[#result + 1] = {
                id = id,
                name = isstring(att.Name) and att.Name or id,
                cosmetic = att.CosmeticChange == true,
                icon = (withIcons and type(icon) == "IMaterial") and icon or nil
            }
        end
    end
    return result
end

function lib._IsCosmetic(customization, atts, slotId, option)
    if not istable(customization) then return nil end
    local slot = lib._SlotOf(customization, slotId)
    if slot == nil or indexOf((customization --[[@as table<integer, string[]>]])[slot], option) == nil then
        return false
    end
    local att = atts[option]
    return att ~= nil and att.CosmeticChange == true
end

function lib._Validate(customization, atts, build)
    ---@type PW.Build
    local clean = {}
    ---@type table<PW.SlotId, string>
    local rejected = {}
    for id, option in pairs(build) do
        local slot = lib._SlotOf(customization, id)
        if slot == nil then
            rejected[id] = "unknown_slot"
        elseif option == false then
            clean[id] = false
        elseif not isstring(option) or atts[option] == nil then
            rejected[id] = "unknown_option"
        else
            local index = indexOf((customization --[[@as table<integer, string[]>]])[slot], option)
            if index == nil or index < 2 then rejected[id] = "wrong_slot" else clean[id] = option end
        end
    end
    return clean, rejected
end

function lib._OptionSetKey(atts)
    ---@type string[]
    local names = {}
    for name in pairs(atts) do names[#names + 1] = tostring(name) end
    table.sort(names)
    return #names .. ":" .. util.CRC(table.concat(names, "\n"))
end

---Whether a lower-case animation name matches one of the names of a stat key ("x*" matches by prefix).
---@param name string
---@param names string[]
---@return boolean
local function animMatches(name, names)
    for _, wanted in ipairs(names) do
        if string.EndsWith(wanted, "*") then
            if string.StartsWith(name, string.sub(wanted, 1, -2)) then return true end
        elseif name == wanted then
            return true
        end
    end
    return false
end

---@param list any
---@param mult number
local function scalePair(list, mult)
    if not istable(list) then return end
    local pair = list --[[@as table<integer, any>]]
    for i = 1, 2 do
        local value = pair[i]
        if isnumber(value) then pair[i] = value * mult end
    end
end

---@param t table<string, any>
---@param mult number
local function scaleCone(t, mult)
    if not istable(t.Cone) then return end
    local cone = t.Cone --[[@as table<string, any>]]
    for _, field in ipairs({ "Hip", "Ads", "TacStance", "Increase" }) do
        local value = cone[field]
        if isnumber(value) then cone[field] = value * mult end
    end
end

---Divides the Fps of every animation whose lower-case name matches names.
---@param animations table<any, any>
---@param names string[]
---@param mult number
local function scaleAnims(animations, names, mult)
    for name, value in pairs(animations) do
        local anim = istable(value) and value --[[@as table<string, any>]] or nil
        if isstring(name) and anim ~= nil and isnumber(anim.Fps) and animMatches(string.lower(name), names) then
            anim.Fps = anim.Fps / mult
        end
    end
end

function lib._ScaleStats(t, mults)
    local animations = t.Animations
    for key, names in pairs(lib.StatAnims) do
        local mult = mults[key]
        if mult ~= nil and mult > 0 and mult ~= 1 and istable(animations) then
            scaleAnims(animations --[[@as table<any, any>]], names, mult)
        end
    end
    local recoil, spread = mults.recoil, mults.spread
    if recoil ~= nil and recoil > 0 and recoil ~= 1 and istable(t.Recoil) then
        scalePair(t.Recoil.Vertical, recoil)
        scalePair(t.Recoil.Horizontal, recoil)
    end
    if spread ~= nil and spread > 0 and spread ~= 1 then scaleCone(t, spread) end
end
