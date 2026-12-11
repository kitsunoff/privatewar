SCREEN.Tab = "passes"
SCREEN.Root = true
SCREEN.Order = 10
SCREEN.Title = "Battle passes"
SCREEN.Hints = { { action = "accept", label = "Open pass" }, { action = "back", label = "Back" } }

local kit = PW.UI --[[@as PW.UILib]]

---@class PWPassesHome : Panel
---@field cards PWCardList

---@param view PWPassesHome
local function refresh(view)
    local passes = PW.Passes
    if passes == nil then return end
    ---@type PW.UICard[]
    local cards = {}
    for i, pass in ipairs(passes.Definitions()) do
        local state = passes.GetState(pass.id)
        local label = "CONNECTING"
        if state ~= nil then
            label = state.active and "ACTIVE" or "OWNED"
            if not state.owned then label = string.format("%d CR", pass.price) end
            if state.owned and state.xp >= pass.total then label = "COMPLETE" end
        end
        cards[i] = { id = pass.id, title = pass.name, text = pass.description, badge = label,
            timer = state ~= nil and string.format("%d / %d XP", state.xp, pass.total) or nil }
    end
    if kit.Store ~= nil then kit.Store.UpdateCards(view.cards, cards) else view.cards:SetCards(cards) end
end

function SCREEN:Build(ctx)
    local view = vgui.Create("Panel", ctx.parent) --[[@as PWPassesHome]]
    view:Dock(FILL)
    view.cards = vgui.Create("PWCardList", view) --[[@as PWCardList]]
    view.cards.OnSelect = function(_, id)
        local root = kit.CurrentRoot() --[[@as PWRoot?]]
        local passes = PW.Passes
        if root == nil or passes == nil then return end
        rawset(passes, "_SelectedPass", id)
        if assert(kit.Router).Push(root.model, "passes_track") then root:Rebuild() end
    end
    local panel = view --[[@as PANEL]]
    panel.PerformLayout = function(_, w, h)
        local pad = kit.Draw.Px(96)
        view.cards:SetPos(pad, kit.Draw.Px(16))
        view.cards:SetSize(math.max(1, w - pad * 2), math.max(1, h - kit.Draw.Px(32)))
    end
    hook.Add("PW_PassChanged", view, function() refresh(view) end)
    refresh(view)
    return view
end
