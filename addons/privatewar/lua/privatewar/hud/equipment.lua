-- Equipment (05-loadout.md d.11 and d.17): the two physical binds occupy fixed lines above the ammo panel.
-- Category/index and Restock deadlines come from the applied owner state, never from a class preview.
HUDELEMENT.Order = 30
HUDELEMENT.Phases = { "LIVE" }

local hud = PW.HUD --[[@as PW.HudLib]]

-- Design units (1920x1080): right edge, baseline of the lowest line, line height.
local right, bottom, lineHeight = 1880, 900, 30
local binds = { "lethal", "tactical" }

local fallback = Color(255, 255, 255)
local fallbackMuted = Color(150, 150, 150)
local fallbackSelected = Color(91, 227, 125)
local backdrop = Color(11, 15, 12, 230)

---@class PW.HudEquipmentLine
---@field id? string
---@field name string
---@field weapon? string
---@field infinite? boolean
---@field count integer
---@field key string
---@field seconds integer
---@field text string

---@type PW.HudEquipmentLine[]
local lines = { { name = "", count = 0, key = "", seconds = 0, text = "" },
    { name = "", count = 0, key = "", seconds = 0, text = "" } }
---@type Player?
local owner

---Display-only subset, with legacy fallback when the indexed readers are absent.
---@class PW.HudEquipmentSource
---@field Keys table<string, PW.EquipmentKey>
---@field Position? fun(ply: Player, position: integer): string?, integer?
---@field Item fun(ply: Player, slot: string, index?: integer): string?
---@field Count fun(ply: Player, slot: string, index?: integer): integer
---@field Capacity? fun(ply: Player, slot: string, index?: integer): integer
---@field Deadline? fun(ply: Player, slot: string, index?: integer): number?

---@type table<string, ConVar>
local keyVars = {}

---The key name a slot's ConVar holds ("" when the ConVar does not exist yet).
---@param name string
---@return string
local function keyOf(name)
    local var = keyVars[name]
    if var == nil then
        var = GetConVar(name)
        if var == nil then return "" end
        keyVars[name] = var
    end
    return var:GetString()
end

---@param token string
---@param default Color
---@return Color
local function colour(token, default)
    local ui = rawget(PW, "UI") --[[@as PW.UILib?]]
    if ui == nil then return default end
    local style = ui.Style --[[@as table<string, Color>?]]
    return style ~= nil and style[token] or default
end

---@return string
local function font()
    local ui = rawget(PW, "UI") --[[@as PW.UILib?]]
    if ui ~= nil then return ui.FontName("small") end
    return (hud.Font --[[@as fun(id: string, size: number, weight?: number): string]])("equipment", 22, 700)
end

---The d-pad glyph of a slot (ui_kit sh_gamepad.lua: the actions are named after the slots) when Button hints is
---gamepad, else nil.
---@param slot string
---@return string?
local function glyphOf(slot)
    local ui = rawget(PW, "UI") --[[@as PW.UILib?]]
    local pad = ui ~= nil and ui.Gamepad or nil
    if pad == nil or pad.HudGlyph == nil then return nil end
    return pad.HudGlyph(slot)
end

---@param id string
---@return PW.EquipmentItem?
local function definition(id)
    local registries = rawget(PW, "Registries") --[[@as table<string, PW.Registry>?]]
    local registry = registries ~= nil and registries.equipment or nil
    return (registry ~= nil and registry.Get(id) or nil) --[[@as PW.EquipmentItem?]]
end

---@param deadline number?
---@param now number
---@return integer
local function remaining(deadline, now)
    if deadline == nil or not (deadline > now and deadline < math.huge) then return 0 end
    return math.ceil(deadline - now)
end

---@param line PW.HudEquipmentLine
---@param id string
---@param count integer
---@param key string
---@param seconds integer
local function refresh(line, id, count, key, seconds)
    if line.id == id and line.count == count and line.key == key and line.seconds == seconds then return end
    if line.id ~= id then
        local def = definition(id)
        line.name = string.upper(def ~= nil and def.Name or id)
        line.weapon = def ~= nil and def.Weapon or nil
        line.infinite = def ~= nil and def.NativeInfinite == true
    end
    line.id, line.count, line.key, line.seconds = id, count, key, seconds
    local charges = line.infinite and " ∞" or (" x" .. count)
    line.text = "[" .. string.upper(key) .. "] " .. line.name .. charges
    if not line.infinite and seconds > 0 then line.text = line.text .. "  " .. seconds .. "s" end
end

---@param lib PW.HudEquipmentSource
---@param ply Player
---@param position integer
---@param now number
---@param active string?
local function drawPosition(lib, ply, position, now, active)
    local bind = binds[position] --[[@as string]]
    local line = lines[position] --[[@as PW.HudEquipmentLine]]
    ---@type string?, integer?
    local slot, index = bind, 1
    if lib.Position ~= nil then slot, index = lib.Position(ply, position) end
    local id = slot ~= nil and lib.Item(ply, slot, index) or nil
    if slot == nil or id == nil then
        line.id = nil
        return
    end
    local count = lib.Count(ply, slot, index)
    local key = lib.Keys[bind]
    local hint = glyphOf(bind) or (key ~= nil and keyOf(key.convar) or "")
    if hint == "" and key ~= nil then hint = key.default end
    local seconds = 0
    if lib.Deadline ~= nil and lib.Capacity ~= nil and count < lib.Capacity(ply, slot, index) then
        seconds = remaining(lib.Deadline(ply, slot, index), now)
    end
    refresh(line, id, count, hint, seconds)
    local tint = active ~= nil and active == line.weapon and colour("accent", fallbackSelected)
        or ((line.infinite or count > 0) and colour("text", fallback) or colour("text_muted", fallbackMuted))
    local y = bottom - (#binds - position) * lineHeight
    local face, x, baseline = font(), math.ceil(hud.X(right)), math.ceil(hud.Y(y))
    if draw.WordBox ~= nil then
        -- Zero border keeps the same anchors and draws a tight backdrop with the text's single measurement.
        draw.WordBox(0, x, baseline, line.text, face, backdrop, tint, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
    else
        draw.SimpleText(line.text, face, x, baseline, tint, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
    end
end

function HUDELEMENT:Draw()
    local lib = rawget(PW, "Equipment") --[[@as PW.HudEquipmentSource?]]
    local ply = LocalPlayer()
    local visible = lib ~= nil and IsValid(ply) and hud.PlayerVisible ~= nil and hud.PlayerVisible()
    local current = visible and ply or nil
    if current ~= owner then
        owner = current
        for _, line in ipairs(lines) do line.id = nil end
    end
    if lib == nil or current == nil then return end
    local activeWeapon, now = ply:GetActiveWeapon(), CurTime()
    local active = IsValid(activeWeapon) and activeWeapon:GetClass() or nil
    for position = 1, #binds do drawPosition(lib, ply, position, now, active) end
end
