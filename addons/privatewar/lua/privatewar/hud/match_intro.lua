-- The PREMATCH intro shares the ordinary HUD renderer, after the world-only color pass.
HUDELEMENT.Order = 85
HUDELEMENT.Phases = { "PREMATCH" }

---@return PW.MatchIntroCard?
local function card()
    local intro = PW.MatchIntro
    return intro ~= nil and intro.Card ~= nil and intro.Card() or nil
end

function HUDELEMENT:ShouldDraw()
    return card() ~= nil and PW.UI ~= nil
end

---@param model PW.MatchIntroCard
---@param x number
---@param y number
---@param ui PW.UILib
---@param hud PW.HudLib
local function drawMode(model, x, y, ui, hud)
    local font, style = ui.FontName("body"), ui.Style
    surface.SetFont(font)
    local name = model.mode
    local nameWidth = surface.GetTextSize(name)
    local badgeWidth = surface.GetTextSize(model.badge) + hud.S(18)
    local gap = hud.S(12)
    if model.badge == "" then badgeWidth, gap = 0, 0 end
    local left = x - (nameWidth + badgeWidth + gap) / 2
    if badgeWidth > 0 then
        draw.RoundedBox(0, left, y - hud.S(14), badgeWidth, hud.S(28), style.accent)
        draw.SimpleText(model.badge, font, left + badgeWidth / 2, y, style.bg_panel,
            TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    draw.SimpleText(name, font, left + badgeWidth + gap, y, style.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

function HUDELEMENT:Draw()
    local model, ui = card(), PW.UI
    if model == nil or ui == nil then return end
    local hud = assert(PW.HUD)
    local style = ui.Style
    local x, y = ScrW() / 2, hud.Y(240)
    local w, h = math.min(hud.S(640), ScrW() - hud.S(32)), hud.S(model.detail ~= nil and 176 or 140)
    draw.RoundedBox(0, x - w / 2, y, w, h, style.bg_panel)
    draw.RoundedBox(0, x - w / 2, y, w, hud.S(3), style.accent)
    draw.SimpleText(model.title, ui.FontName("h1"), x, y + hud.S(38), style.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    drawMode(model, x, y + hud.S(83), ui, hud)
    if model.detail ~= nil then
        draw.SimpleText(model.detail, ui.FontName("h2"), x, y + hud.S(119), style.accent,
            TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    draw.SimpleText(model.countdown, ui.FontName("h2"), x, y + h - hud.S(22), style.accent,
        TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end
