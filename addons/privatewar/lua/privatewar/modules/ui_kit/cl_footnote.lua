-- Shared painting of the card footnote; fitting runs at layout time, not while painting.
local ui = assert(PW.UI)
local paint = ui.Draw
local font = ui.FontName("small")
local muted = ui.Style.text_muted
local tint = Color(muted.r, muted.g, muted.b, muted.a * 0.62)

function paint.FitFootnote(text, w)
    if text == nil or text == "" then return "" end
    surface.SetFont(font)
    return ui._FitWeaponSource(text, w - paint.Px(48), surface.GetTextSize)
end

function paint.Footnote(text, w, h)
    if text == "" then return end
    draw.SimpleText(text, font, w - paint.Px(24), h - paint.Px(5), tint, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
end
