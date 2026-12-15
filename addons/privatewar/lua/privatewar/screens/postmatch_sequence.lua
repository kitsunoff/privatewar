SCREEN.Tab = "summary"
SCREEN.Title = "Match progression"
SCREEN.Hints = {
    { action = "accept", label = "Advance" }, { action = "back", label = "Overview" },
    { action = "up", label = "Scroll" }
}

---@class PWPostmatchSequenceView : Panel
---@field main Panel
---@field detail DScrollPanel
---@field unlock Panel
---@field card PWInfoCard
---@field frame? PW.UIPostmatchSequenceFrame
---@field sources PW.UIPostmatchLine[]
---@field shown? PW.UIPostmatchSequenceStage
---@field shownLines? PW.UIPostmatchLine[]
---@field nameOf fun(class: string): string
---@field names string[]
---@field OnAction fun(self: PWPostmatchSequenceView, action: string)
---@field OnAccept fun(self: PWPostmatchSequenceView, focused: string)

local kit = PW.UI --[[@as PW.UILib]]
local pm = kit.Postmatch --[[@as PW.UIPostmatchLib]]
local px = kit.Draw.Px

---@param view PWPostmatchSequenceView
---@param frame PW.UIPostmatchSequenceFrame
local function updateStage(view, frame)
    view.shown, view.names = frame.stage, {}
    local kind = frame.stage.kind
    local weekly = kind == "weekly"
    view.main:SetVisible(not weekly)
    view.detail:SetVisible(kind ~= "weapons")
    local rect = pm._SequenceLayout(view:GetWide(), view:GetTall(), px)
    local detail, primary = rect.detail, rect.primary
    local x = weekly and primary.x or detail.x
    view.detail:SetPos(x, detail.y)
    view.detail:SetSize(detail.x + detail.w - x, detail.h)
    if kind == "weapons" then
        local fitWidth = math.max(0, view.main:GetWide() - px(190))
        for index, bar in ipairs(frame.stage.bars) do
            if bar.class ~= nil then
                view.names[index] = kit.Draw.Fit(view.nameOf(bar.class), kit.FontName("body"), fitWidth)
            end
        end
        return
    end
    local lines = weekly and frame.stage.lines or view.sources
    view.shownLines = lines
    ---@type { [1]: string, [2]: string }[]
    local rows = {}
    for index, line in ipairs(lines) do rows[index] = { line.name, line.text } end
    view.card:SetTitle(kind == "weekly" and pm._SequenceLabels.weekly or pm._SequenceLabels.xp)
    view.card:SetRows(rows)
    view.card:SetTall(view.card:WantedHeight(math.max(0, view.detail:GetWide() - px(24))))
end

---@param w number
---@param h number
local function box(w, h)
    local s = kit.Style
    kit.Draw.Rect(0, 0, w, h, s.bg_panel)
    kit.Draw.Outline(0, 0, w, h, s.border)
end

---@param frame PW.UIPostmatchSequenceFrame
---@param bar PW.UIPostmatchSequenceBar
---@param index integer
---@return integer?, number
local function barFrame(frame, bar, index)
    local active = frame.cue
    if active ~= nil and active.bar == index then
        local step = active.step
        return step.level, Lerp(frame.progress, step.from, step.to)
    end
    local last = frame.done or (active ~= nil and active.bar > index)
    local step = last and bar.steps[#bar.steps] or bar.steps[1]
    if step == nil then return nil, 0 end
    return step.level, last and step.to or step.from
end

---@param x number
---@param y number
---@param w number
---@param h number
---@param fraction number
local function fillBar(x, y, w, h, fraction)
    local s = kit.Style
    kit.Draw.Rect(x, y, w, h, s.bg_hover)
    kit.Draw.Rect(x, y, math.floor(w * fraction), h, s.accent)
end

---@param frame PW.UIPostmatchSequenceFrame
---@param w number
---@param y number
local function paintUnlock(frame, w, y)
    local active = frame.cue
    local card = active ~= nil and active.card or nil
    if card == nil then return end
    local s = kit.Style
    local slide = 1 - math.min(1, frame.progress * 4)
    local pad, h = px(28), px(144)
    local x = pad + math.floor(px(16) * slide)
    local width = math.max(0, w - pad - x)
    kit.Draw.Rect(x, y, width, h, s.bg_raised)
    kit.Draw.Outline(x, y, width, h, s.accent, px(2))
    kit.Draw.Rect(x + px(16), y + px(32), px(72), px(72), s.bg_selected)
    local letter = string.upper(string.match(card.name, "[%w]") or "?")
    draw.SimpleText(letter, kit.FontName("h1"), x + px(52), y + px(68), s.accent, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    local textX = x + px(110)
    local name = kit.Draw.Fit(card.name, kit.FontName("h2"), math.max(0, width - px(128)))
    draw.SimpleText(pm._SequenceLabels.unlocked, kit.FontName("small"), textX, y + px(20), s.accent)
    draw.SimpleText(name, kit.FontName("h2"), textX, y + px(48), s.text)
    draw.SimpleText(card.text, kit.FontName("body"), textX, y + px(92), s.text_muted)
end

---@param frame PW.UIPostmatchSequenceFrame
---@param w number
local function paintPlayer(frame, w)
    local bar = frame.stage.bars[1]
    local level, fraction = barFrame(frame, bar, 1)
    local s, pad = kit.Style, px(28)
    if level ~= nil then
        draw.SimpleText("LVL " .. level, kit.FontName("title"), pad, px(76), s.text)
        if frame.cue ~= nil and frame.cue.levelUp then
            kit.Draw.Badge(pm._SequenceLabels.levelUp, kit.FontName("small"), w - pad, px(104), s.accent, s.on_accent)
        end
        fillBar(pad, px(160), math.max(0, w - pad * 2), px(20), fraction)
    end
    paintUnlock(frame, w, px(212))
end

---@param view PWPostmatchSequenceView
---@param frame PW.UIPostmatchSequenceFrame
---@param w number
---@param h number
local function paintWeapons(view, frame, w, h)
    local s, pad = kit.Style, px(28)
    local rows = math.min(px(76), math.max(0, h - px(80)) / #frame.stage.bars)
    for index, bar in ipairs(frame.stage.bars) do
        local level, fraction = barFrame(frame, bar, index)
        local y = px(70) + (index - 1) * rows
        draw.SimpleText(view.names[index] or "", kit.FontName("body"), pad, y, s.text)
        if level ~= nil then
            draw.SimpleText("LVL " .. level, kit.FontName("body"), w - pad, y, s.accent, TEXT_ALIGN_RIGHT)
        end
        fillBar(pad, y + math.min(px(36), rows * 0.7), math.max(0, w - pad * 2), px(8), fraction)
    end
end

---@param view PWPostmatchSequenceView
---@param w number
---@param h number
local function layout(view, w, h)
    local rect = pm._SequenceLayout(w, h, px)
    local a, b = rect.primary, rect.detail
    view.main:SetPos(a.x, a.y)
    view.main:SetSize(a.w, a.h)
    view.detail:SetPos(b.x, b.y)
    view.detail:SetSize(b.w, b.h)
    view.unlock:SetPos(b.x, b.y)
    view.unlock:SetSize(b.w, b.h)
    if view.frame ~= nil then updateStage(view, view.frame) end
end

---@param view PWPostmatchSequenceView
---@param unlock Panel
local function painters(view, unlock)
    local main = view.main --[[@as PANEL]]
    main.Paint = function(_, w, h)
        local frame = view.frame
        if frame == nil then return end
        box(w, h)
        draw.SimpleText(pm._SequenceLabels[frame.stage.kind], kit.FontName("h2"), px(28), px(22), kit.Style.text)
        if frame.stage.kind == "player" then paintPlayer(frame, w) end
        if frame.stage.kind == "weapons" then paintWeapons(view, frame, w, h) end
    end
    local card = unlock --[[@as PANEL]]
    card.Paint = function(_, w)
        local frame = view.frame
        if frame == nil or frame.stage.kind ~= "weapons" then return end
        if frame.cue ~= nil and frame.cue.levelUp then
            draw.SimpleText(pm._SequenceLabels.levelUp, kit.FontName("h2"), px(28), px(22), kit.Style.accent)
        end
        paintUnlock(frame, w, px(72))
    end
end

function SCREEN:Build(ctx)
    local sequence, sources, nameOf = pm._SequenceView()
    if sequence == nil or nameOf == nil then return nil end
    for _, id in ipairs({ "title", "h1", "h2", "body", "small" }) do kit.Font(id) end
    local view = vgui.Create("Panel", ctx.parent) --[[@as PWPostmatchSequenceView]]
    view:SetName("PWPostmatchSequence")
    view:Dock(FILL)
    view.main = vgui.Create("Panel", view) --[[@as Panel]]
    view.detail = vgui.Create("DScrollPanel", view) --[[@as DScrollPanel]]
    view.unlock = vgui.Create("Panel", view) --[[@as Panel]]
    view.unlock:SetMouseInputEnabled(false)
    view.card = vgui.Create("PWInfoCard", view.detail) --[[@as PWInfoCard]]
    view.card:Dock(TOP)
    view.sources, view.names, view.nameOf = sources or {}, {}, nameOf
    painters(view, view.unlock)
    local root = ctx.root --[[@as PWRoot]]
    local panel = view --[[@as PANEL]]
    panel.PerformLayout = function(_, w, h) layout(view, w, h) end
    panel.Think = function()
        local frame = pm._StepAt(sequence, RealTime())
        if frame == nil then
            if PW.Phase.GetPhase() == "POSTMATCH" and kit.Router.Pop(ctx.router) then root:Rebuild() end
            return
        end
        view.frame = frame
        if frame.stage ~= view.shown or (frame.stage.kind == "weekly" and frame.stage.lines ~= view.shownLines) then
            updateStage(view, frame)
        end
    end
    -- With the SUMMARY tab focused, PWRoot sends Accept here instead of calling OnAction.
    view.OnAccept = function() pm._SequenceAction(sequence, "accept", RealTime()) end
    view.OnAction = function(_, action)
        if action == "up" or action == "down" then
            local scroll = view.detail:GetVBar()
            scroll:SetScroll(scroll:GetScroll() + (action == "up" and -1 or 1) * px(120))
        end
        pm._SequenceAction(sequence, action, RealTime())
    end
    return view
end
