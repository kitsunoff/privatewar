---@param count? integer
---@param description? string
local function fixture(count, description)
    ---@type PW.PassTier[]
    local tiers = {
        { id = "first", xp = 100, reward = { xp = 30 } },
        { id = "middle", xp = 50, reward = { xp = 50 } },
        { id = "last", xp = 150, reward = { xp = 100 } }
    }
    for i = 4, count or 3 do tiers[i] = { id = "extra_" .. i, xp = 100, reward = { xp = 100 } } end
    return assert(assert(PW.Passes)._Compile("track", { Name = "Fixture", Description = description or "Fixture",
        Price = description and 10 or 0, Tiers = tiers }, function() return true end))
end

---@return PW.UIPassTrackLib
local function rules()
    return assert(rawget(assert(PW.UI), "PassTrack"), "The shared pass track view model is loaded")
end

---@param getState fun(): PW.PassState?
---@param definition? PW.Pass
---@param setup? fun(env: table<string, any>)
---@return table<string, any>, table<string, fun(...)>, table<string, any>
local function buildTrack(getState, definition, setup)
    local source = assert(CompileFile("privatewar/screens/passes_track.lua"))
    local screen, lib, pass = {}, assert(PW.UI), definition or fixture()
    local noop = function() end
    ---@type table<string, fun(...)>
    local handlers = {}
    ---@type table<string, any>
    local classes = {}
    local buttonId = 0
    ---@param kind string
    ---@param parent? table<string, any>
    ---@return table<string, any>
    local function panel(kind, parent)
        ---@type table<string, any>
        local control = { visible = true, kind = kind, children = {}, parent = parent, x = 0, y = 0, w = 0, h = 0 }
        if parent then table.insert(parent.children, control) end
        if kind == "PWButton" then
            buttonId = buttonId + 1
            ---@type PW.UIFocusSpec
            local spec = { id = "button:" .. buttonId, group = "buttons" }
            control._pwFocus = spec
        end
        control.SetVisible = function(_, visible) control.visible = visible end
        control.IsVisible = function() return control.visible end
        control.IsEnabled = function() return true end
        control.GetChildren = function() return control.children end
        control.GetParent = function() return control.parent end
        control.GetSize = function() return control.w, control.h end
        control.SetSize = function(_, w, h) control.w, control.h = w, h end
        control.SetWide = function(_, w) control.w = w end
        control.SetPos = function(_, x, y) control.x, control.y = x, y end
        control.LocalToScreen = function(_, x, y)
            if control.parent then return control.parent:LocalToScreen(x + control.x, y + control.y) end
            return x + control.x, y + control.y
        end
        control.WantedHeight = function() return 100 + (control.text and #control.text or 0) end
        control.SetText = function(_, text) control.text = text end
        control.SetProgress = function(_, fraction, label) control.fraction, control.label = fraction, label end
        control.SetPreview = function(_, descriptor, name) control.preview, control.caption = descriptor, name end
        for _, method in ipairs({ "Dock", "SetOverlap", "SetTitle", "SetRows", "SetLocked", "InvalidateLayout" }) do
            control[method] = noop
        end
        if kind == "DHorizontalScroller" then
            local canvas = panel("Canvas", control)
            ---@type table<string, any>[]
            local children = canvas.children
            ---@param tile table<string, any>
            control.AddPanel = function(_, tile)
                table.RemoveByValue(control.children, tile)
                tile.parent, tile.x, tile.h = canvas, #children * (tile.w + 14), 158
                table.insert(children, tile)
            end
            control.ScrollToChild = function(_, child)
                local last = children[#children]
                canvas.x = -math.Clamp(child.x + child.w / 2 - control.w / 2, 0, last.x + last.w - control.w)
            end
        end
        return setmetatable(control, { __index = classes[kind] })
    end
    local api = setmetatable({
        _SelectedPass = pass.id,
        GetDefinition = function() return pass end,
        GetState = getState,
        Choose = function() error("Browsing the track must not choose an active pass") end
    }, { __index = assert(PW.Passes) })
    local root = nil --[[@as table<string, any>?]]
    local ui = setmetatable({ Focusable = function(control, group, id)
        control._pwFocus = { group = group, id = id }
        return control._pwFocus
    end, FindRoot = function() return root end,
        Draw = { Px = function(n) return n end, Fit = function(s) return s end },
        FontName = function() return "test" end, Activate = function(control) control:DoClick() end,
        Store = { UpdateCards = noop, LiveFacts = function() return { currency = 10 } end,
            OfferState = function() return "buyable" end, BuyButton = function() return { label = "BUY" } end }
    }, { __index = lib })
    local economy = pass.price > 0 and { _Active = function() return true end, GetOffer = function() return {} end }
        or nil
    local env = setmetatable({ SCREEN = screen, PW = { Passes = api, UI = ui, Economy = economy },
        vgui = { Create = panel, Register = function(name, class) classes[name] = class end },
        hook = { Remove = noop, Add = function(event, owner, fn)
            handlers[event] = function(...) fn(owner, ...) end
        end }, concommand = { Add = noop }, LocalPlayer = function() return nil end,
        IsValid = function(value) return type(value) == "table" end,
        Material = function() return { IsError = function() return false end,
            Width = function() return 16 end, Height = function() return 16 end } end
    }, { __index = _G })
    if setup then setup(env) end
    setfenv(assert(CompileFile("privatewar/modules/ui_kit/cl_root.lua")), env)()
    setfenv(source, env)()
    local build = assert(rawget(screen, "Build")) --[[@as fun(self: table, ctx: table): table<string, any>]]
    root = panel("PWRoot")
    root.hintBar, root.view = { SetReason = noop }, build(screen, { parent = root })
    return root.view, handlers, root
end

return {
    groupName = "PW pass track preview",
    cases = {
        {
            name = "Shared server loader can register the pass track before any client drawing tools exist",
            func = function()
                local screen = {}
                local env = setmetatable({ SCREEN = screen, PW = { UI = {} }, SERVER = true, CLIENT = false },
                    { __index = _G })
                setfenv(assert(CompileFile("privatewar/screens/passes_track.lua")), env)()
                expect(rawget(screen, "Tab")).to.equal("passes")
                expect(type(rawget(screen, "Build"))).to.equal("function")
            end
        },
        {
            name = "First unclaimed tier is the default while actual progress follows XP, not selection",
            func = function()
                local rows = assert(PW.Passes)._TierRows(fixture(), 135, function(id) return id:EndsWith(":first") end)
                local selected, nextTier = rules().Indices(rows)
                expect(selected).to.equal(2)
                expect(nextTier).to.equal(2)
                selected, nextTier = rules().Indices(rows, "last")
                expect(selected).to.equal(3)
                expect(nextTier).to.equal(2)
                rows[2].into = 50 -- reached, but its receipt has not arrived yet
                selected, nextTier = rules().Indices(rows)
                expect(selected).to.equal(2)
                expect(nextTier).to.equal(3)
            end
        },
        {
            name = "Complete, empty and re-ordered tiers are handled without losing a selected stable ID",
            func = function()
                local rows = assert(PW.Passes)._TierRows(fixture(), 300, function() return true end)
                local selected, nextTier = rules().Indices(rows)
                expect(selected).to.equal(3)
                expect(nextTier).to.beNil()
                rows[1], rows[3] = rows[3], rows[1]
                selected = rules().Indices(rows, "last")
                expect(selected).to.equal(1)
                expect(rules().Indices({})).to.beNil()
            end
        },
        {
            name = "Model is the principal visual and the calling card remains selectable",
            func = function()
                local reward = { items = { { kind = "cards", id = "art" }, { kind = "models", id = "operator" } } }
                local visuals = rules().Visuals(reward, function(item)
                    return { type = item.kind == "models" and "model" or "material", path = item.id }, item.id
                end)
                expect(#visuals).to.equal(2)
                expect(visuals[1].preview.path).to.equal("operator")
                expect(visuals[2].preview.path).to.equal("art")
                visuals = rules().Visuals(reward, function(item) return nil, item.id end)
                expect(visuals[1].name).to.equal("art")
                expect(visuals[1].preview.type).to.equal("material")
            end
        },
        {
            name = "Mounted unprecached operators are principal previews without implying override-owned rewards",
            func = function()
                local path, entitled = "models/player/fixture.mdl", false
                local pass = fixture()
                pass.tiers[1].reward = { items = { { kind = "models", id = "fixture" } } }
                ---@type PW.PassState
                local state = { id = "track", xp = 0, owned = true, active = true, save = false }
                local view, handlers = buildTrack(function() return state end, pass, function(env)
                    env.PW.Registries = { models = { Get = function()
                        return { Model = path, IsValid = function() return true end }
                    end } }
                    env.PW.UI.Store.Preview = assert(assert(PW.UI).Store).Preview
                    env.PW.Unlocks = {
                        Describe = function() return { kind = "models", id = "fixture", name = "Model" } end,
                        IsUnlocked = function() return true, "unlockall" end,
                        IsEntitled = function() return entitled end,
                        HasClaim = function() return false end
                    }
                    env.LocalPlayer = function() return {} end
                    env.file = { Exists = function(name, realm) return name == path and realm == "GAME" end }
                    env.util = { IsValidModel = function() return false end }
                end)
                expect(view.preview.preview.type).to.equal("model")
                expect(view.preview.preview.path).to.equal(path)
                expect(view.detail.text).to.equal("Model")
                entitled = true
                handlers.PW_PassChanged("track")
                expect(view.detail.text).to.equal("Model (owned)")
            end
        },
        {
            name = "Crossfire milestone previews require both registry enablement and a locally mounted model",
            func = function()
                local path = "models/player/fixture.mdl"
                for _, facts in ipairs({ { true, true }, { true, false }, { false, true } }) do
                    local enabled, mounted = facts[1], facts[2]
                    local pass = fixture(nil, "Paid Crossfire fixture")
                    pass.tiers[1].milestoneModel = { id = "fixture", name = "Model" }
                    ---@type PW.PassState
                    local state = { id = "track", xp = 0, owned = true, active = true, save = false }
                    local view = buildTrack(function() return state end, pass, function(env)
                        env.PW.Registries = { models = { Get = function()
                            return { Model = path, IsValid = function() return enabled end }
                        end } }
                        env.PW.UI.Store.Preview = assert(assert(PW.UI).Store).Preview
                        env.file = { Exists = function(name, realm)
                            return mounted and name == path and realm == "GAME"
                        end }
                    end)
                    view.alternate:DoClick()
                    expect(view.preview.preview.type).to.equal(enabled and mounted and "model" or "material")
                    expect(view.preview.preview.path).to.equal(enabled and mounted and path or "icon16/user.png")
                end
            end
        },
        {
            name = "Only opt-in operator previews load a mounted model without server precaching",
            func = function()
                local path = "models/player/fixture.mdl"
                local lib = assert(assert(PW.UI).Operator)
                ---@type table<string, any>
                local operator = {}
                local env = setmetatable({ PW = { UI = { Operator = lib } }, vgui = { Register = function(_, class)
                    operator = class
                end }, util = { IsValidModel = function() return false end },
                    file = { Exists = function(name, realm) return name == path and realm == "GAME" end }
                }, { __index = _G })
                setfenv(assert(CompileFile("privatewar/modules/ui_kit/cl_operator.lua")), env)()
                local selected = ""
                local panel = { SetModel = function(_, model) selected = model --[[@as string]] end }
                expect(operator.SetOperatorModel(panel, path, true)).to.beFalse()
                expect(selected).to.equal(path)
                expect(operator.SetOperatorModel(panel, path)).to.beTrue()
                expect(selected).to.equal(lib.FallbackModel)
                expect(operator.SetOperatorModel(panel, "models/error.mdl", true)).to.beTrue()
            end
        },
        {
            name = "Pass preview hides a valid replacement model instead of mislabeling it as the reward",
            func = function()
                ---@type table<string, any>
                local previewClass = {}
                local kit = assert(PW.UI)
                local env = setmetatable({ PW = { UI = { Draw = {}, FontName = kit.FontName,
                    Store = { NewPurchase = assert(kit.Store).NewPurchase } } }, hook = { Add = function() end },
                    IsValid = function(value) return value ~= nil end, vgui = { Register = function(name, class)
                        if name == "PWStorePreview" then previewClass = class end
                    end }
                }, { __index = _G })
                setfenv(assert(CompileFile("privatewar/modules/ui_kit/cl_store.lua")), env)()
                local shown, fallback, rendered = true, true, "models/player/kleiner.mdl"
                ---@type table<string, any>
                local panel = { operator = {
                    SetVisible = function(_, visible) shown = visible end,
                    SetOperatorModel = function() return fallback end,
                    GetEntity = function() return { GetModel = function() return rendered end } end
                } }
                local invalid = { type = "model", path = "models/error.mdl" }
                previewClass.SetPreview(panel, invalid, "Reward", "Operator", true)
                expect(shown).to.beFalse()
                expect(panel.preview).to.beNil()
                fallback, rendered = false, "models/player/internal_header_name.mdl"
                local item = { type = "model", path = "Models/Player/Combine_Super_Soldier.mdl" }
                previewClass.SetPreview(panel, item, "Reward", "Operator", true)
                expect(shown).to.beTrue()
                expect(panel.preview == item).to.beTrue()
            end
        },
        {
            name = "Aspect fit retains the entire calling card in wide and height-limited viewports",
            func = function()
                local w, h = rules().Fit(640, 250, 4)
                expect(w).to.equal(640)
                expect(h).to.equal(160)
                w, h = rules().Fit(500, 100, 4)
                expect(w).to.equal(400)
                expect(h).to.equal(100)
            end
        },
        {
            name = "Live track screen refreshes XP without replacing focusable tiles or the focused preview",
            func = function()
                ---@type PW.PassState
                local state = { id = "track", xp = 0, owned = true, active = true, save = false }
                local ready = false
                local view, handlers = buildTrack(function() return ready and state or nil end)
                expect(view.bar.label).to.equal("WAITING FOR PASS PROGRESS")
                expect(view.selected).to.beNil()
                ready = true
                handlers.PW_PassChanged("track")
                expect(view.bar.label).to.equal("NEXT TIER 1  ·  0 / 100 PASS XP")
                local tile = view.tiers[3] --[[@as table<string, any>]]
                tile:PWOnFocus("key")
                expect(view.preview.caption).to.equal("100 XP")
                expect(view.bar.fraction).to.equal(0)
                state.xp = 125
                handlers.PW_PassChanged("track")
                expect(view.bar.label).to.equal("NEXT TIER 2  ·  25 / 50 PASS XP")
                expect(view.bar.fraction).to.equal(0.5)
                expect(view.tiers[3] == tile).to.beTrue()
                expect(view.preview.caption).to.equal("100 XP")
                expect(view.buy.visible).to.beFalse()
                expect(view.activate.visible).to.beFalse()
            end
        },
        {
            name = "Native root starts a complete long track on its visible final tile, even with late owner data",
            func = function()
                local pass = fixture(12)
                ---@type PW.PassState
                local state = { id = "track", xp = pass.total, owned = true, active = false, save = false }
                for _, initial in ipairs({ true, false }) do
                    local ready = initial
                    local view, handlers, root = buildTrack(function() return ready and state or nil end, pass)
                    view:PerformLayout(1280, 540)
                    root:RefreshFocus()
                    if not ready then
                        expect(root.focusPanel).to.beNil()
                        ready = true
                        handlers.PW_PassChanged("track")
                        view:PerformLayout(1280, 540)
                        root:Think()
                    end
                    local final = view.tiers[12] --[[@as table<string, any>]]
                    local first = view.tiers[1] --[[@as table<string, any>]]
                    local railX = view.rail:LocalToScreen(0, 0) --[[@as number]]
                    local finalX = final:LocalToScreen(0, 0) --[[@as number]]
                    expect(finalX >= railX).to.beTrue()
                    expect(finalX + final.w <= railX + view.rail.w).to.beTrue()
                    expect(first:LocalToScreen(0, 0) < railX).to.beTrue()
                    expect(root.focusPanel == final).to.beTrue()
                    root:ActFocus("accept")
                    root:ActFocus("right")
                    expect(view.selected).to.equal("extra_12")
                    expect(root.focusPanel == final).to.beTrue()
                    root:ActFocus("left")
                    expect(view.selected).to.equal("extra_11")
                    expect(root.focusPanel == view.tiers[11]).to.beTrue()
                    handlers.PW_PassChanged("track")
                    view:PerformLayout(1280, 540)
                    root:RefreshFocus()
                    expect(root.focusPanel == view.tiers[11]).to.beTrue()
                    expect(view.selected).to.equal("extra_11")
                end
            end
        },
        {
            name = "Long third-party description cannot displace buy or challenge actions below the next-tier bar",
            func = function()
                local pass = fixture(3, string.rep("Long description for an installed pass. ", 50))
                ---@type PW.PassState
                local state = { id = "track", xp = 0, owned = false, active = false, save = false }
                local view, _, root = buildTrack(function() return state end, pass)
                for _, height in ipairs({ 520, 600 }) do
                    -- Reserve the second action as for an optional challenge list.
                    view.challengeToggle:SetVisible(true)
                    view:PerformLayout(1280, height)
                    root.focusId, root.focusModel = nil, nil
                    root:RefreshFocus()
                    expect(view.buy.visible).to.beTrue()
                    expect(view.info.y + view.info.h < view.buy.y).to.beTrue()
                    expect(view.buy.y + view.buy.h < view.challengeToggle.y).to.beTrue()
                    expect(view.challengeToggle.y + view.challengeToggle.h < view.bar.y).to.beTrue()
                    root:ActFocus("up")
                    expect(root.focusPanel == view.challengeToggle).to.beTrue()
                    root:ActFocus("up")
                    expect(root.focusPanel == view.buy).to.beTrue()
                end
            end
        }
    }
}
