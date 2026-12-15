-- Draw after streaks (31) and challenge toasts (32) to use both elements' current-frame bounds.
HUDELEMENT.Order = 33
HUDELEMENT.Phases = { "LIVE" }
local hud = assert(PW.HUD)
local palette = { text = Color(232, 237, 233), bg_panel = Color(11, 15, 12, 184),
    bg_raised = Color(20, 27, 22, 217), accent = Color(91, 227, 125) }
local nameFont = CLIENT and hud.Font("perk_name", 22, 600) or ""
local badgeFont = CLIENT and hud.Font("perk_badge", 24, 800) or ""
local streaks = hud.Streaks
local width, size = 318, 40
---@type PW.PerkCardTiming
local timing = { duration = 3, stagger = 0.08, fade = 0.4 }

---@type PW.SpawnPerks?
local current
---@type PW.PerkCardRow[]
local rows = {}
---@type table<string, IMaterial|false>
local icons = {}
---@type string[]
local names = {}
---@type string[]
local overflowNames = {}
---@type number[]
local offsets = {}
local screenW, screenH, wasVisible = 0, 0, false
local elapsed = 0

---@param path string
---@return boolean
local function validIcon(path)
    if icons[path] == nil then
        local mat = Material(path, "smooth")
        icons[path] = not mat:IsError() and mat or false
    end
    return icons[path] ~= false
end

---@param lib PW.LoadoutLib
---@param kind string
---@param ids string[]
---@return table<string, PW.PerkCardDef>
local function definitions(lib, kind, ids)
    ---@type table<string, PW.PerkCardDef>
    local out = {}
    for _, id in ipairs(ids) do out[id] = lib._RegistryLookup(kind, id) --[[@as PW.PerkCardDef?]] end
    return out
end

---@param text string
---@return number
local function measure(text)
    local w = surface.GetTextSize(text)
    return w
end

---@param lib PW.LoadoutLib
---@param snapshot PW.SpawnPerks
local function rebuild(lib, snapshot)
    icons = {}
    rows = hud._PerkCardRows(snapshot.perks, snapshot.wildcards, {
        perks = definitions(lib, "perks", snapshot.perks),
        wildcards = definitions(lib, "wildcards", snapshot.wildcards), validIcon = validIcon
    })
    for count = 1, #rows do
        overflowNames[count] = overflowNames[count] or string.format("%d more", count)
        offsets[count] = 0
    end
    screenW, screenH = 0, 0
end

PW.HookFor(HUDELEMENT, "Think", function()
    if not CLIENT then return end
    local lib = PW.Loadout
    local snapshot = lib ~= nil and lib._GetSpawnPerks ~= nil and lib._GetSpawnPerks() or nil
    local visible = hud.PlayerVisible()
    if snapshot ~= current then
        current, wasVisible = snapshot, visible
        if lib ~= nil and snapshot ~= nil then rebuild(lib, snapshot) end
    elseif wasVisible and not visible then
        -- The same snapshot must never reappear in a subsequent life.
        rows, wasVisible = {}, false
    else
        wasVisible = visible
    end
    if current == nil or #rows == 0 or (screenW == ScrW() and screenH == ScrH()) then return end
    screenW, screenH = ScrW(), ScrH()
    hud.Refresh()
    surface.SetFont(nameFont)
    local room = hud.S(width - size - 24)
    for i, row in ipairs(rows) do names[i] = hud._FitText(row.name, room, measure) end
end)

function HUDELEMENT:ShouldDraw()
    local snapshot = current
    if snapshot == nil or not hud.PlayerVisible() or snapshot.phaseSeq ~= PW.Phase._GetSeq() then return false end
    elapsed = CurTime() - snapshot.at
    local duration = PW.Setting("hud.perkcardstime")
    timing.duration = type(duration) == "number" and duration or 3
    return hud._PerkCardVisible(PW.Phase.GetPhase(), PW.Setting("hud.perkcards") ~= false, #rows, elapsed,
        timing.duration)
end

---@param color Color
---@param alpha number
local function tint(color, alpha)
    surface.SetDrawColor(color.r, color.g, color.b, color.a * alpha)
end

---@param text string
---@param font string
---@param x number
---@param y number centre in pixels
---@param color Color
---@param alpha number
local function textAt(text, font, x, y, color, alpha)
    surface.SetFont(font)
    surface.SetTextColor(color.r, color.g, color.b, color.a * alpha)
    surface.SetTextPos(x, y - draw.GetFontHeight(font) / 2)
    surface.DrawText(text)
end

---@param index integer
---@param x number
---@param y number
---@param side number
---@param span number
---@param style PW.UIStyle
---@param alpha number
---@param overflow? string
local function paintRow(index, x, y, side, span, style, alpha, overflow)
    local row = rows[index]
    local badge = overflow ~= nil and "+" or row.badge
    local cy, pad = y + side / 2, hud.S(10)
    tint(style.bg_panel, alpha)
    surface.DrawRect(x + side, y, span - side, side)
    tint(style.bg_raised, alpha)
    surface.DrawRect(x, y, side, side)
    local mat = overflow == nil and row.icon ~= nil and icons[row.icon] or nil
    if mat then
        surface.SetMaterial(mat)
        surface.SetDrawColor(255, 255, 255, 255 * alpha)
        local inset = hud.S(4)
        surface.DrawTexturedRect(x + inset, y + inset, side - inset * 2, side - inset * 2)
    elseif badge ~= nil then
        surface.SetFont(badgeFont)
        textAt(badge, badgeFont, x + (side - measure(badge)) / 2, cy, style.accent, alpha)
    end
    textAt(overflow or names[index], nameFont, x + side + pad, cy, style.text, alpha)
end

function HUDELEMENT:Draw()
    local style = (PW.UI ~= nil and PW.UI.Style or palette) --[[@as PW.UIStyle]]
    local stock = hud._StreakSquareTop(math.floor(hud.Y(streaks.bottom)), math.floor(hud.S(streaks.size)),
        math.floor(hud.S(streaks.gap)), streaks.max)
    ---@type integer?, number?
    local paintedFrame, paintedTop
    if hud._GetStreakColumn ~= nil then paintedFrame, paintedTop = hud._GetStreakColumn() end
    local frame = FrameNumber()
    local bottom = hud._PerkCardBottom(stock, hud.S(10), frame, paintedFrame, paintedTop)
    local scale, side, span = hud.S(1), hud.S(size), hud.S(width)
    local right = math.floor(hud.X(streaks.right))
    local x = right - span
    local toast = hud._GetChallengeToastBounds ~= nil and hud._GetChallengeToastBounds() or nil
    local room = hud._PerkCardRoom(bottom, x, right, scale, frame, toast)
    local count, hidden, height = hud._PerkCardSlots(rows, room, side, scale, offsets)
    local top = bottom - height
    for i = 1, count do
        local alpha = hud._PerkCardAlpha(elapsed, i - 1, timing, count)
        local overflow = i == count and hidden > 0 and overflowNames[hidden] or nil
        if alpha > 0 then paintRow(i, x, top + offsets[i] - side, side, span, style, alpha, overflow) end
    end
end
