-- The kit's key/value and text card, shared by the hub, loadout and store views.
local lib = assert(PW.UI)
local paint = lib.Draw
local fontH2, fontBody = lib.FontName("h2"), lib.FontName("body")

-- PWInfoCard ------------------------------------------------------------------------------------------------------

---@class PWInfoCard : Panel
---@field _title string
---@field rows { [1]: string, [2]: string }[]
---@field text? string
---@field _lines string[]
---@field _keys string[] row keys cut to the room left of their values (layout time)
---@field chip? PWWarningChip
---@field _footnote? string
---@field _footnoteText string
local infoClass = {}

local infoHeader, infoRow = 56, 40

function infoClass:Init()
    self._title, self.rows, self._lines, self._keys = "", {}, {}, {}
    self._footnoteText = ""
end

---@param text string
function infoClass:SetTitle(text)
    self._title = string.upper(text)
end

---@param rows { [1]: string, [2]: string }[] key and value pairs
function infoClass:SetRows(rows)
    self.rows, self._keys = rows, {}
    self:InvalidateLayout()
end

---@param text? string free text under the rows
function infoClass:SetText(text)
    self.text = text
end

---@param text? string warning chip at the bottom (nil removes it)
function infoClass:SetWarning(text)
    if IsValid(self.chip) then (self.chip --[[@as Panel]]):Remove() end
    self.chip = nil
    if text == nil then return end
    self.chip = vgui.Create("PWWarningChip", self) --[[@as PWWarningChip]]
    self.chip:SetText(text)
end

---@param text? string
function infoClass:SetFootnote(text)
    self._footnote = text ~= "" and text or nil
    self:InvalidateLayout()
end

---@return number
function infoClass:FootnoteHeight()
    return self._footnote ~= nil and paint.Px(lib.Cards.FootnoteHeight) or 0
end

---Height for a width (wraps the free text; layout time).
---@param width number
---@return number
function infoClass:WantedHeight(width)
    local pad = paint.Px(20)
    self._lines = self.text ~= nil and paint.Wrap(self.text, fontBody, width - 2 * pad) or {}
    local height = paint.Px(infoHeader) + pad / 2 + #self.rows * paint.Px(infoRow)
    height = height + #self._lines * draw.GetFontHeight(fontBody)
    if self.chip ~= nil then height = height + self.chip:GetTall() + pad / 2 end
    return height + pad + self:FootnoteHeight()
end

---@param w number
---@param h number
function infoClass:PerformLayout(w, h)
    self:WantedHeight(w)
    local pad, gap = paint.Px(20), paint.Px(16)
    surface.SetFont(fontBody)
    for index, row in ipairs(self.rows) do
        local valueW = surface.GetTextSize(row[2])
        self._keys[index] = paint.Fit(row[1], fontBody, w - 2 * pad - valueW - gap)
    end
    self._footnoteText = paint.FitFootnote(self._footnote, w)
    if self.chip ~= nil then self.chip:SetPos(pad, h - pad - self.chip:GetTall() - self:FootnoteHeight()) end
end

---@param w number
---@param h number
function infoClass:Paint(w, h)
    local s = lib.Style --[[@as PW.UIStyle]]
    local pad, header = paint.Px(20), paint.Px(infoHeader)
    paint.Rect(0, 0, w, h, s.bg_panel)
    paint.Rect(0, 0, w, header, s.bg_raised)
    paint.Outline(0, 0, w, h, s.border)
    draw.SimpleText(self._title, fontH2, pad, header / 2, s.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    local y = header + pad / 2
    local rowH = paint.Px(infoRow)
    for index, row in ipairs(self.rows) do
        local key = self._keys[index] or row[1]
        draw.SimpleText(key, fontBody, pad, y + rowH / 2, s.text_muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(row[2], fontBody, w - pad, y + rowH / 2, s.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        y = y + rowH
    end
    local lineH = draw.GetFontHeight(fontBody)
    for index, line in ipairs(self._lines) do
        draw.SimpleText(line, fontBody, pad, y + (index - 1) * lineH, s.text_muted)
    end
    paint.Footnote(self._footnoteText, w, h)
end

vgui.Register("PWInfoCard", infoClass, "Panel")
