SCREEN.Tab = "passes"
SCREEN.Title = "Pass track"
SCREEN.Hints = { { action = "accept", label = "Select" }, { action = "back", label = "Back" } }

local kit = PW.UI --[[@as PW.UILib]]

---@class PWPassRail : Panel
---@field AddPanel fun(self: PWPassRail, panel: Panel)
---@field SetOverlap fun(self: PWPassRail, overlap: number)
---@field ScrollToChild fun(self: PWPassRail, panel: Panel)

---@class PWPassTrack : Panel
---@field id string
---@field passName string
---@field info PWInfoCard
---@field detail PWInfoCard
---@field preview PWStorePreview
---@field buy PWButton
---@field activate PWButton
---@field alternate PWButton
---@field challengeToggle PWButton
---@field challenges PWCardList
---@field rail PWPassRail
---@field bar PWProgressBar
---@field tiers PWButton[]
---@field visuals PW.UIPassVisual[][]
---@field rows PW.PassTierView[]
---@field selected? string
---@field nextTier? integer
---@field variant integer
---@field showingChallenges? boolean
---@field economy? boolean
---@field PWRefresh fun(self: PWPassTrack)

---@param reward PW.ChallengeReward
---@param economy boolean?
local function rewardText(reward, economy)
    ---@type string[]
    local parts = {}
    if (reward.xp or 0) > 0 then parts[#parts + 1] = string.format("%d account XP", reward.xp) end
    if (reward.currency or 0) > 0 then
        parts[#parts + 1] = string.format("%d CR%s", reward.currency, economy and "" or " (economy off)")
    end
    local unlocks, player = PW.Unlocks, LocalPlayer()
    for _, item in ipairs(reward.items or {}) do
        local desc = unlocks and unlocks.Describe(item)
        local owned = desc and unlocks and IsValid(player) and unlocks.IsEntitled(player, desc.kind, desc.id)
        parts[#parts + 1] = (desc and desc.name or item.id) .. (owned and " (owned)" or "")
    end
    if economy and (reward.duplicateCurrency or 0) > 0 and #(reward.items or {}) > 0 then
        parts[#parts + 1] = string.format("%d CR per duplicate or unavailable item", reward.duplicateCurrency)
    end
    return table.concat(parts, " · ")
end

---@param item PW.UnlockItem
---@return PW.UIStorePreview?, string
local function resolve(item)
    local registry = PW.Registries[item.kind]
    local entity = registry and registry.Get(item.id)
    local preview = entity and entity:IsValid() and kit.Store and kit.Store.Preview(item.kind, entity) or nil
    if preview and ((preview.type == "model" and not file.Exists(preview.path, "GAME"))
        or (preview.type == "material" and Material(preview.path, "smooth"):IsError())) then preview = nil end
    return preview, PW.Unlocks and PW.Unlocks.Describe(item).name or item.id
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

local track = kit.PassTrack
---@param view PWPassTrack
---@param index integer
local function inspect(view, index)
    local row, visuals = view.rows[index], view.visuals[index]
    if row == nil or visuals == nil then return end
    if view.selected ~= row.tier.id then view.variant = 1 end
    view.selected = row.tier.id
    local visual = visuals[view.variant]
    local status = row.claimed and "CLAIMED" or (row.into == row.tier.xp and "REACHED"
        or (index == view.nextTier and "NEXT TIER" or "LOCKED"))
    view.preview:SetPreview(visual.preview, visual.name, visual.kind, true)
    view.detail:SetTitle(string.format("TIER %d · %s", index, status))
    ---@type { [1]: string, [2]: string }[]
    local details = { { visual.kind, visual.name }, { "Tier cost", string.format("%d pass XP", row.tier.xp) } }
    local milestone, passes, unlocks = row.tier.milestoneModel, PW.Passes, PW.Unlocks
    if milestone ~= nil and passes ~= nil and unlocks ~= nil then
        local item = unlocks.Describe({ kind = "models", id = milestone.id })
        local player, state = LocalPlayer(), passes.GetState(view.id)
        local earned = IsValid(player) and unlocks.IsEntitled(player, "models", milestone.id)
        local label = track.MilestoneStatus(item.valid, earned, row.into == row.tier.xp, state ~= nil and state.owned)
        details[#details + 1] = { milestone.name, label }
    end
    view.detail:SetRows(details)
    view.detail:SetText(rewardText(row.tier.reward, view.economy))
    view.alternate:SetText(string.format("SWITCH PREVIEW  ·  %d / %d", view.variant, #visuals))
    view.alternate:SetVisible(not view.showingChallenges and #visuals > 1)
    view:InvalidateLayout()
end

---@param view PWPassTrack
local function showMode(view)
    view.challenges:SetVisible(view.showingChallenges == true)
    view.preview:SetVisible(not view.showingChallenges)
    view.detail:SetVisible(not view.showingChallenges)
    view.challengeToggle:SetText(view.showingChallenges and "BACK TO REWARDS" or "PASS CHALLENGES")
    local index = track.Indices(view.rows, view.selected)
    if index then inspect(view, index) end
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
    view.activate:SetVisible(state ~= nil and state.owned and not state.active and state.xp < pass.total)
end

---@param view PWPassTrack
local function refresh(view)
    local passes = PW.Passes
    local pass = passes ~= nil and passes.GetDefinition(view.id) or nil
    if passes == nil or pass == nil then return end
    local state, unlocks = passes.GetState(view.id), PW.Unlocks
    local player = LocalPlayer()
    local economy = PW.Economy
    view.economy = economy ~= nil and economy._Active()
    local status = state and (not state.owned and "Not owned" or
        (state.xp >= pass.total and "Complete" or (state.active and "Active" or "Owned")))
    view.info:SetRows({ { "Status", status or "Loading" } })
    showActions(view, state, pass)
    view.rows = passes._TierRows(pass, state and state.xp or 0, function(grant)
        return unlocks ~= nil and IsValid(player) and unlocks.HasClaim(player, grant)
    end)
    local _, nextTier = track.Indices(view.rows, view.selected)
    view.nextTier = nextTier
    local nextRow = nextTier and view.rows[nextTier]
    if not state then view.bar:SetProgress(0, "WAITING FOR PASS PROGRESS")
    elseif nextRow then
        view.bar:SetProgress(nextRow.into / nextRow.tier.xp,
            string.format("NEXT TIER %d  ·  %d / %d PASS XP", nextTier, nextRow.into, nextRow.tier.xp))
    else view.bar:SetProgress(1, "PASS COMPLETE") end
    local cards = challengeCards(state and state.track)
    view.challengeToggle:SetVisible(#cards > 0)
    if #cards == 0 then view.showingChallenges = false end
    if kit.Store ~= nil then kit.Store.UpdateCards(view.challenges, cards) else view.challenges:SetCards(cards) end
    local waitingForDefault = state == nil and view.selected == nil
    showMode(view)
    if waitingForDefault then view.selected = nil end
end

---@param panel Panel
---@param x number
---@param y number
---@param w number
---@param h number
local function box(panel, x, y, w, h)
    panel:SetPos(x, y)
    panel:SetSize(math.max(1, w), math.max(1, h))
end

---@param view PWPassTrack
---@param w number
---@param h number
local function layout(view, w, h)
    local paint = kit.Draw
    local px = paint.Px
    local pad, gap, railH, barH, btnH = px(96), px(16), px(158), px(44), px(54)
    local width, barY = w - 2 * pad, h - px(36) - railH - barH - gap
    local left, right, x = math.floor(width * 0.22), math.floor(width * 0.25), pad + gap
    local heroH, rightX = barY - 2 * gap, w - pad - right
    local actions, available = { view.buy, view.activate, view.challengeToggle }, heroH
    for _, action in ipairs(actions) do
        if action:IsVisible() then available = available - gap - btnH end
    end
    view.info:SetTitle(paint.Fit(view.passName, kit.FontName("h2"), left - 2 * px(20)))
    local y = gap + math.min(available, view.info:WantedHeight(left))
    box(view.info, pad, gap, left, y - gap)
    for _, action in ipairs(actions) do
        if action:IsVisible() then
            box(action, pad, y + gap, left, btnH)
            y = y + gap + btnH
        end
    end
    box(view.preview, x + left, gap, width - left - right - 2 * gap, heroH)
    box(view.challenges, x + left, gap, width - left - gap, heroH)
    local detailH = math.min(view.detail:WantedHeight(right), heroH - (view.alternate:IsVisible() and btnH + gap or 0))
    box(view.detail, rightX, gap, right, detailH)
    box(view.alternate, rightX, 2 * gap + detailH, right, btnH)
    box(view.bar, pad, barY, width, barH)
    box(view.rail, pad, barY + barH + gap, width, railH)
end

---@param view PWPassTrack
local function buttons(view)
    view.activate:SetText("SET ACTIVE")
    view.challengeToggle.DoClick = function() view.showingChallenges = not view.showingChallenges showMode(view) end
    view.alternate.DoClick = function()
        local index = track.Indices(view.rows, view.selected)
        if index then view.variant = view.variant % #view.visuals[index] + 1 inspect(view, index) end
    end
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
end

---@param view PWPassTrack
---@param tier PW.PassTier
---@param index integer
local function addTier(view, tier, index)
    local paint = kit.Draw
    local px, font = paint.Px, kit.FontName("small")
    local visuals = track.Visuals(tier.reward, resolve, tier.milestoneModel)
    local image = visuals[1].preview
    local material = Material(image.type == "model" and "icon16/user.png" or image.path, "smooth")
    local size = material:Width() <= 32 and 0.4 or 0.9
    local aspect = math.max(1, material:Width()) / math.max(1, material:Height())
    local label = string.format("TIER %d", index)
    local tile = vgui.Create("PWButton", view.rail) --[[@as PWButton]]
    tile:SetWide(px(180))
    kit.Focusable(tile, "pass_tiers", "pass-tier:" .. tier.id).axis = "horizontal"
    tile.DoClick = function() inspect(view, index) end
    tile.PWOnFocus = function(_, source)
        if source ~= "auto" then inspect(view, index) end
    end
    (tile --[[@as PANEL]]).Paint = function(_, w, h)
        local s, row = kit.Style, view.rows[index]
        local selected, focused = view.selected == tier.id, kit.IsFocused(tile)
        local nextTier = view.nextTier == index
        paint.Rect(0, 0, w, h, selected and s.bg_selected or (focused and s.bg_hover or s.bg_panel))
        paint.Outline(0, 0, w, h, focused and s.text or (selected and s.accent or s.border_strong))
        draw.SimpleText(label, font, px(12), px(10), s.text)
        if not material:IsError() then
            local iw, ih = track.Fit(w * 0.85, h * size * 0.65, aspect)
            surface.SetMaterial(material)
            surface.SetDrawColor(255, 255, 255, 255)
            surface.DrawTexturedRect((w - iw) / 2, (h - ih) / 2, iw, ih)
        end
        if row and row.claimed then
            draw.SimpleText("✓", font, w - px(12), h - px(32), s.accent, TEXT_ALIGN_RIGHT)
        elseif nextTier then
            draw.SimpleText("NEXT TIER", font, px(12), h - px(32), s.accent)
        elseif row and row.into < row.tier.xp then
            paint.Lock(w - px(28), h - px(28), px(16), s.text_muted)
        end
    end
    view.visuals[index], view.tiers[index] = visuals, tile
    view.rail:AddPanel(tile)
end

function SCREEN:Build(ctx)
    local passes = PW.Passes
    local id = passes ~= nil and rawget(passes, "_SelectedPass") --[[@as string?]] or nil
    local pass = id and passes and passes.GetDefinition(id)
    if id == nil or pass == nil then return nil end
    local view = vgui.Create("Panel", ctx.parent) --[[@as PWPassTrack]]
    view:Dock(FILL)
    view.id, view.variant, view.tiers, view.visuals = id, 1, {}, {}
    view.info = vgui.Create("PWInfoCard", view) --[[@as PWInfoCard]]
    view.passName = string.upper(pass.name)
    view.info:SetText(pass.description)
    view.detail = vgui.Create("PWInfoCard", view) --[[@as PWInfoCard]]
    view.preview = vgui.Create("PWStorePreview", view) --[[@as PWStorePreview]]
    view.buy = vgui.Create("PWButton", view) --[[@as PWButton]]
    view.activate = vgui.Create("PWButton", view) --[[@as PWButton]]
    view.alternate = vgui.Create("PWButton", view) --[[@as PWButton]]
    view.challengeToggle = vgui.Create("PWButton", view) --[[@as PWButton]]
    view.challenges = vgui.Create("PWCardList", view) --[[@as PWCardList]]
    view.bar = vgui.Create("PWProgressBar", view) --[[@as PWProgressBar]]
    view.rail = vgui.Create("DHorizontalScroller", view) --[[@as PWPassRail]]
    view.rail:SetOverlap(-kit.Draw.Px(14))
    for i, tier in ipairs(pass.tiers) do addTier(view, tier, i) end
    buttons(view)
    local panel, initial = view --[[@as PANEL]], true
    local function firstTier()
        local index = view.selected and track.Indices(view.rows, view.selected)
        return index and view.tiers[index]
    end
    view.PWInitialFocus = firstTier
    panel.PerformLayout = function(_, w, h)
        layout(view, w, h)
        if initial and w > 1 and h > 1 then
            local tile = firstTier()
            if tile == nil then return end
            initial = false
            view.rail:ScrollToChild(tile)
            local root = kit.FindRoot(view) --[[@as PWRoot?]]
            if root and root.focusId == nil then root.focusDirty = 1 end
        end
    end
    panel.Think = function() if kit.Store ~= nil then kit.Store.Tick() end end
    view.PWRefresh = function() refresh(view) end
    hook.Add("PW_PassChanged", view, function(_, changed) if changed == id then refresh(view) end end)
    if pass.hasMilestoneModels then
        hook.Add("PW_UnlockGranted", view, function() refresh(view) end)
        hook.Add("PW_UnlockRevoked", view, function() refresh(view) end)
    end
    refresh(view)
    return view
end
