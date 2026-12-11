SCREEN.Tab = "passes"
SCREEN.Title = "Pass track"
SCREEN.Hints = { { action = "accept", label = "Select" }, { action = "back", label = "Back" } }

local kit = PW.UI --[[@as PW.UILib]]
local perPage = 4

---@class PWPassTrack : Panel
---@field id string
---@field info PWInfoCard
---@field buy PWButton
---@field activate PWButton
---@field previous PWButton
---@field next PWButton
---@field challenges PWCardList
---@field tiers PWInfoCard[]
---@field bars PWProgressBar[]
---@field page integer
---@field PWRefresh fun(self: PWPassTrack)

---@param reward PW.ChallengeReward
---@return string
local function rewardText(reward)
    ---@type string[]
    local parts = {}
    if (reward.xp or 0) > 0 then parts[#parts + 1] = string.format("%d XP", reward.xp) end
    if (reward.currency or 0) > 0 then parts[#parts + 1] = string.format("%d CR", reward.currency) end
    local unlocks = PW.Unlocks
    for _, item in ipairs(reward.items or {}) do
        parts[#parts + 1] = unlocks ~= nil and unlocks.Describe(item).name or item.id
    end
    return table.concat(parts, " · ")
end

---@param track PW.ChallengeWireState?
---@return PW.UICard[]
local function challengeCards(track)
    local ch = PW.Challenges --[[@as PW.ChallengesViewLib?]]
    if ch == nil or track == nil then return {} end
    ---@type table<string, integer[]>
    local targets = {}
    for _, entry in ipairs(track.week.items) do targets[entry.id] = entry.targets end
    local registry = PW.Registries.challenges
    local view = ch._BuildChallengeView(track.week, os.time(), {
        getProgress = function(id)
            local progress = track.items[id]
            if progress == nil then return nil end
            return { values = progress.p, targets = targets[id], done = progress.done == true }
        end,
        getTemplate = function(id) return registry ~= nil and registry.Get(id) --[[@as PW.Challenge?]] or nil end,
        describe = function(item)
            local unlocks = PW.Unlocks
            return unlocks ~= nil and unlocks.Describe(item).name or item.id
        end
    })
    ---@type PW.UICard[]
    local cards = {}
    for i, row in ipairs(view.rows) do
        local entry = track.week.items[i]
        local template = registry ~= nil and registry.Get(entry.template) or nil
        local passXP = template ~= nil and tonumber(template.PassXP) or nil
        local bonus = passXP ~= nil and string.format("%d PASS XP", passXP) or ""
        cards[i] = { id = row.id, title = row.name, text = row.description, badge = row.done and "COMPLETE" or nil,
            tags = row.reward == "" and bonus or row.reward .. (bonus ~= "" and " · " .. bonus or ""),
            timer = row.progressText }
    end
    return cards
end

---@param view PWPassTrack
---@param rows PW.PassTierView[]
local function showTiers(view, rows)
    local page = kit.Pager.State(#rows, perPage, (view.page - 1) * perPage + 1)
    view.page = page.page
    view.previous:SetLocked(page.atStart, "First tiers")
    view.next:SetLocked(page.atEnd, "Last tiers")
    for i, card in ipairs(view.tiers) do
        local index = page.first + i - 1
        local row, bar = rows[index], view.bars[i]
        card:SetVisible(row ~= nil)
        bar:SetVisible(row ~= nil)
        if row ~= nil then
            card:SetTitle(string.format("TIER %d%s", index, row.claimed and " · CLAIMED" or ""))
            card:SetText(rewardText(row.tier.reward))
            bar:SetProgress(row.into / row.tier.xp, string.format("%d / %d XP", row.into, row.tier.xp))
        end
    end
end

---@param view PWPassTrack
---@return PW.EconomyOffer?
local function offerOf(view)
    local economy = PW.Economy
    if economy == nil or not economy._Active() then return nil end
    return economy.GetOffer("passes:" .. view.id)
end

---@param view PWPassTrack
---@param state? PW.PassState
---@param pass PW.Pass
local function showActions(view, state, pass)
    local offer, store = offerOf(view), kit.Store
    view.buy:SetVisible(offer ~= nil and store ~= nil and state ~= nil and not state.owned)
    if offer ~= nil and store ~= nil then
        local facts = store.LiveFacts()
        local buy = store.BuyButton(offer, store.OfferState(offer, facts), facts.currency)
        view.buy:SetText(buy.label)
        view.buy:SetLocked(buy.locked, buy.reason)
    end
    view.activate:SetVisible(state ~= nil and state.owned and state.xp < pass.total)
    local active = state ~= nil and state.active
    view.activate:SetText(active and "ACTIVE" or "SET ACTIVE")
    view.activate:SetLocked(active, "Already active")
end

---@param view PWPassTrack
local function refresh(view)
    local passes = PW.Passes
    local pass = passes ~= nil and passes.GetDefinition(view.id) or nil
    if passes == nil or pass == nil then return end
    local state, unlocks = passes.GetState(view.id), PW.Unlocks
    local player = LocalPlayer()
    view.info:SetTitle(pass.name)
    view.info:SetText(pass.description)
    showActions(view, state, pass)
    showTiers(view, passes._TierRows(pass, state ~= nil and state.xp or 0, function(grant)
        return unlocks ~= nil and IsValid(player) and unlocks.HasClaim(player, grant)
    end))
    local cards = challengeCards(state ~= nil and state.track or nil)
    if kit.Store ~= nil then kit.Store.UpdateCards(view.challenges, cards) else view.challenges:SetCards(cards) end
end

---@param view PWPassTrack
---@param w number
---@param h number
local function layout(view, w, h)
    local px = kit.Draw.Px
    local pad, gap, actionW = px(96), px(16), px(210)
    view.info:SetPos(pad, gap)
    view.info:SetSize(math.max(1, w - 2 * pad - actionW - gap), px(100))
    for _, action in ipairs({ view.buy, view.activate }) do
        action:SetPos(w - pad - actionW, gap)
        action:SetSize(actionW, px(64))
    end
    local tierW = math.max(1, math.floor((w - 2 * pad - (perPage - 1) * gap) / perPage))
    for i, card in ipairs(view.tiers) do
        local x = pad + (tierW + gap) * (i - 1)
        card:SetPos(x, px(128))
        card:SetSize(tierW, px(116))
        view.bars[i]:SetPos(x, px(246))
        view.bars[i]:SetSize(tierW, px(34))
    end
    view.previous:SetPos(pad, px(296))
    view.next:SetPos(pad + gap + actionW, px(296))
    view.previous:SetSize(actionW, px(58))
    view.next:SetSize(actionW, px(58))
    view.challenges:SetPos(pad, px(376))
    view.challenges:SetSize(math.max(1, w - 2 * pad), math.max(1, h - px(392)))
end

---@param view PWPassTrack
local function buttons(view)
    view.previous:SetText("PREVIOUS TIERS")
    view.next:SetText("NEXT TIERS")
    view.previous.DoClick = function() view.page = view.page - 1 refresh(view) end
    view.next.DoClick = function() view.page = view.page + 1 refresh(view) end
    local function onConfirmed()
        if IsValid(view) then refresh(view) end
    end
    view.buy.DoClick = function()
        local offer, store = offerOf(view), kit.Store
        if offer ~= nil and store ~= nil and store.OfferState(offer, store.LiveFacts()) == "buyable" then
            store.ConfirmBuy(offer, onConfirmed)
        end
    end
    view.activate.DoClick = function()
        local passes = PW.Passes
        if passes ~= nil then passes.Choose(view.id) end
    end
    for _, control in ipairs({ view.previous, view.next, view.buy, view.activate }) do
        kit.Focusable(control, "pass_actions").axis = "horizontal"
    end
end

function SCREEN:Build(ctx)
    local passes = PW.Passes
    local id = passes ~= nil and rawget(passes, "_SelectedPass") --[[@as string?]] or nil
    if passes == nil or id == nil or passes.GetDefinition(id) == nil then return nil end
    local view = vgui.Create("Panel", ctx.parent) --[[@as PWPassTrack]]
    view:Dock(FILL)
    view.id, view.page, view.tiers, view.bars = id, 1, {}, {}
    view.info = vgui.Create("PWInfoCard", view) --[[@as PWInfoCard]]
    view.previous = vgui.Create("PWButton", view) --[[@as PWButton]]
    view.next = vgui.Create("PWButton", view) --[[@as PWButton]]
    view.buy = vgui.Create("PWButton", view) --[[@as PWButton]]
    view.activate = vgui.Create("PWButton", view) --[[@as PWButton]]
    view.challenges = vgui.Create("PWCardList", view) --[[@as PWCardList]]
    for i = 1, perPage do
        view.tiers[i] = vgui.Create("PWInfoCard", view) --[[@as PWInfoCard]]
        view.bars[i] = vgui.Create("PWProgressBar", view) --[[@as PWProgressBar]]
    end
    buttons(view)
    local panel = view --[[@as PANEL]]
    panel.PerformLayout = function(_, w, h) layout(view, w, h) end
    panel.Think = function() if kit.Store ~= nil then kit.Store.Tick() end end
    view.PWRefresh = function() refresh(view) end
    hook.Add("PW_PassChanged", view, function(_, changed) if changed == id then refresh(view) end end)
    refresh(view)
    return view
end
