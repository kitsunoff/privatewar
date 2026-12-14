local packId = "pack1_crossfire"
local arctic = "models/sirgibs/ragdolls/css/terror_arctic_player.mdl"
local arcticId = "pack1_operator_arctic"

local function absent()
    return not file.Exists("privatewar/passes/" .. packId .. ".lua", "LUA")
end

---@return PW.PassDefinition
local function fixture()
    return { ClassName = packId, Name = "Milestone fixture", Description = "A paid pass", Price = 9, Tiers = {
        { id = "t01", xp = 10, reward = { xp = 3 } },
        { id = "t02", xp = 20, reward = { currency = 2 }, milestoneModel = { id = arcticId, name = "Arctic" } }
    } } --[[@as PW.PassDefinition]]
end

return {
    groupName = "PW Crossfire operators and model milestones",
    cases = {
        {
            name = "Milestone models are separate from stable tier claims and cannot be repeated under another tier",
            func = function()
                local passes = assert(PW.Passes)
                local def = fixture()
                local pass = assert(passes._Compile(packId, def, function() return true end))
                expect(pass.tiers[2].reward).to.deepEqual({ currency = 2 })
                expect(pass.tiers[2].milestoneModel).to.deepEqual({ id = arcticId, name = "Arctic" })
                local rows = passes._TierRows(pass, 30, function(key) return key == "pass:" .. packId .. ":t02" end)
                expect(rows[2].claimed).to.beTrue()
                def.Tiers[1].milestoneModel = def.Tiers[2].milestoneModel
                expect(passes._Compile(packId, def, function() return true end)).to.beNil()
            end
        },
        {
            name = "Inactive and completed owners recover deferred model milestones without touching legacy receipts",
            func = function()
                local passes, unlocks, economy = assert(PW.Passes), assert(PW.Unlocks), assert(PW.Economy)
                local pass = assert(passes._Compile(packId, fixture(), function() return true end))
                local ready, paid, mounted, full, earned, charges = false, false, false, true, false, 0
                local ply = {} --[[@as Player]]
                local progressionEnabled, getModule = true, PW.Modules.Get
                stub(PW.Modules, "Get").with(function(id)
                    if id == "progression" and not progressionEnabled then return nil end
                    return getModule(id)
                end)
                stub(economy, "_Active").with(function() return true end)
                stub(unlocks, "IsReady").with(function() return ready end)
                stub(unlocks, "IsUnlocked").with(function() error("must not consult unlock overrides") end)
                stub(unlocks, "HasClaim").with(function() return true end)
                stub(unlocks, "IsEntitled").with(function(_, kind) return kind == "passes" and paid or
                    kind == "models" and earned end)
                stub(unlocks, "Describe").with(function()
                    return { kind = "models", id = arcticId, key = "models:" .. arcticId,
                        name = "Arctic", valid = mounted }
                end)
                stub(unlocks, "Grant").with(function(_, items, opts)
                    expect(items).to.deepEqual({ "models:" .. arcticId })
                    expect(opts).to.deepEqual({ source = "pass" })
                    charges = charges + 1
                    if full then return 0, "full" end
                    earned = true
                    return 1
                end)
                local store = assert(PW.Progression)._NewStore()
                local function settle(xp) passes._SettleMilestoneModels(pass, xp, ply, unlocks, store) end
                settle(30)
                ready = true
                settle(30)
                paid = true
                settle(29)
                settle(30)
                expect(charges).to.equal(0)
                mounted, progressionEnabled = true, false
                settle(30)
                expect(charges).to.equal(0)
                progressionEnabled = true
                settle(30)
                expect(earned).to.beFalse()
                full = false
                settle(30)
                settle(100)
                expect(earned).to.beTrue()
                expect(charges).to.equal(2)
            end
        },
        {
            name = "A future card reserves the last grant slot both before and during its ACK",
            func = function()
                local passes, unlocks, progression = assert(PW.Passes), assert(PW.Unlocks), assert(PW.Progression)
                local ply = { IsValid = function() return true end, IsPlayer = function() return true end,
                    IsBot = function() return false end } --[[@as Player]]
                local def = fixture()
                def.Tiers[1].milestoneModel, def.Tiers[2].milestoneModel = def.Tiers[2].milestoneModel, nil
                def.Tiers[2].reward = { xp = 20, currency = 150, duplicateCurrency = 25,
                    items = { { kind = "cards", id = "legacy" } } }
                local pass = assert(passes._Compile(packId, def, function() return true end))
                local first, claim = "pass:" .. packId .. ":t01", "pass:" .. packId .. ":t02"
                local card, model = "cards:legacy", "models:" .. arcticId
                ---@type table<string, boolean>
                local roster = {}
                for i = 1, unlocks.MaxGrants - 1 do roster["cards:fixture_" .. i] = true end
                ---@type PW.ProgressionDelta[]
                local deltas = {}
                local store = progression._NewStore({ read = function() end, ownedActive = function() return true end,
                    publish = function() end, notify = function() end, canPayPassTier = function() return true end,
                    sendDelta = function(_, delta) deltas[#deltas + 1] = delta end })
                assert(unlocks._OnUpload(store, ply, { grants = roster, claims = {} }))
                assert(unlocks._AcceptPassReceiptsUpload(store, ply, { [first] = true }))
                local state = progression._StateOf(store, ply)
                stub(assert(PW.Economy), "_Active").with(function() return true end)
                stub(unlocks, "IsReady").with(function() return true end)
                stub(unlocks, "HasClaim").with(function(_, key)
                    return not string.StartsWith(key, "pass:" .. packId .. ":") or store.passReceipts[ply][key] == true
                end)
                stub(unlocks, "IsUnlocked").with(function() return false end)
                stub(unlocks, "IsEntitled").with(function(_, kind, id)
                    return kind == "passes" or (state.grants or {})[kind .. ":" .. id] ~= nil
                end)
                stub(unlocks, "Describe").with(function(item)
                    if unlocks.KeyOf(item) == card then
                        return { valid = true, key = card, kind = "cards", id = "legacy", name = "Legacy" }
                    end
                    return { valid = true, key = model, kind = "models", id = arcticId, name = "Arctic" }
                end)
                stub(unlocks, "_Known").with(function(key) return key == card or key == model end)
                stub(unlocks, "Grant").with(function(owner, items, opts)
                    return unlocks._Grant(store, owner, items, opts)
                end)
                ---@type PW.PassServerPlayer
                local profile = { file = { v = 1, passes = {} }, xp = { [packId] = 10 }, dirty = {}, claims = {} }
                local function reconcile() passes._ReconcileRewards(ply, pass, profile, unlocks, store) end
                reconcile()
                expect(#deltas).to.equal(0)
                expect(store.passReceiptOffers[ply]).to.beNil()
                profile.xp[packId] = 30
                reconcile()
                local offer = assert(store.passReceiptOffers[ply])
                reconcile()
                expect(#deltas).to.equal(0)
                expect(unlocks._AckPassTier(store, ply, offer.nonce, claim, offer.deadline - 1)).to.beTrue()
                expect(deltas[1].xp).to.equal(20)
                expect(deltas[1].earned).to.equal(150)
                expect(assert(deltas[1].granted)[card].grant).to.equal(claim)
                reconcile()
                expect(#deltas).to.equal(1)
                expect((state.grants or {})[model]).to.beNil()
                expect(unlocks._Revoke(store, ply, { "cards:fixture_1" }, { source = "fixture" })).to.equal(1)
                local foreign = "pass:another_track:t01"
                expect(unlocks._OfferPassTier(store, ply, foreign, function() return 0 end)).to.equal("receiptpending")
                local other = assert(store.passReceiptOffers[ply])
                reconcile()
                expect(#deltas).to.equal(2)
                expect(unlocks._AckPassTier(store, ply, other.nonce, foreign, other.deadline - 1)).to.beTrue()
                reconcile()
                expect(assert(deltas[3].granted)[model].source).to.equal("pass")
                expect(deltas[3].xp).to.equal(0)
                expect(deltas[3].earned).to.equal(0)
                expect(next(deltas[3].claims or {})).to.beNil()
            end
        },
        {
            name = "Crossfire cannot displace Route Kanal on the owned inactive Vanilla Pass",
            skip = absent,
            func = function()
                local passes, unlocks, progression = assert(PW.Passes), assert(PW.Unlocks), assert(PW.Progression)
                local crossfire, vanilla = assert(passes.GetDefinition(packId)), assert(passes.GetDefinition("vanilla"))
                local ply = { IsValid = function() return true end, IsPlayer = function() return true end,
                    IsBot = function() return false end } --[[@as Player]]
                ---@type table<string, boolean>, table<string, boolean>
                local roster, oldReceipts = {}, {}
                for i = 1, unlocks.MaxGrants - 1 do roster["cards:fixture_" .. i] = true end
                for _, tier in ipairs(crossfire.tiers) do oldReceipts["pass:" .. packId .. ":" .. tier.id] = true end
                ---@type PW.ProgressionDelta[]
                local deltas = {}
                local store = progression._NewStore({ read = function() end, ownedActive = function() return true end,
                    publish = function() end, notify = function() end, canPayPassTier = function() return true end,
                    sendDelta = function(_, delta) deltas[#deltas + 1] = delta end })
                assert(unlocks._OnUpload(store, ply, { grants = roster, claims = {} }))
                assert(unlocks._AcceptPassReceiptsUpload(store, ply, oldReceipts))
                local state = progression._StateOf(store, ply)
                state.owned = { ["passes:" .. packId] = true }
                local card, model = "cards:vanilla_route_kanal", "models:" .. arcticId
                local claim = "pass:vanilla:route_kanal"
                stub(assert(PW.Economy), "_Active").with(function() return true end)
                stub(unlocks, "IsReady").with(function() return true end)
                stub(unlocks, "HasClaim").with(function(_, key) return store.passReceipts[ply][key] == true end)
                stub(unlocks, "IsUnlocked").with(function() return false end)
                ---@param kind string
                ---@param id string
                local function entitled(_, kind, id)
                    local key = kind .. ":" .. id
                    return (state.owned or {})[key] == true or (state.grants or {})[key] ~= nil
                end
                stub(unlocks, "IsEntitled").with(entitled)
                local describe = unlocks.Describe
                stub(unlocks, "Describe").with(function(item)
                    if unlocks.KeyOf(item) ~= model then return describe(item) end
                    return { key = model, kind = "models", id = arcticId, name = "Arctic", valid = true }
                end)
                stub(unlocks, "_Known").with(function(key) return key == card or key == model end)
                stub(unlocks, "Grant").with(function(owner, items, opts)
                    return unlocks._Grant(store, owner, items, opts)
                end)
                local arcticXP = 0
                for i = 1, 4 do arcticXP = arcticXP + crossfire.tiers[i].xp end
                ---@type PW.PassServerPlayer
                local profile = { file = { v = 1, passes = {} }, active = packId, xp = { [packId] = arcticXP },
                    dirty = {}, claims = {} }
                expect(passes.IsOwned(ply, vanilla)).to.beTrue()
                expect(passes.IsOwned(ply, crossfire)).to.beTrue()
                passes._ReconcileRewards(ply, crossfire, profile, unlocks, store)
                expect(#deltas).to.equal(0)
                expect((state.grants or {})[model]).to.beNil()
                profile.xp[vanilla.id] = vanilla.tiers[1].xp
                passes._ReconcileRewards(ply, vanilla, profile, unlocks, store)
                local offer = assert(store.passReceiptOffers[ply])
                expect(unlocks._AckPassTier(store, ply, offer.nonce, claim, offer.deadline - 1)).to.beTrue()
                expect(deltas[1].xp).to.equal(vanilla.tiers[1].reward.xp)
                expect(assert(deltas[1].granted)[card].grant).to.equal(claim)
                expect((state.grants or {})[model]).to.beNil()
            end
        },
        {
            name = "Later receipt errors do not suppress an earlier reached bonus when capacity is available",
            func = function()
                local passes, unlocks = assert(PW.Passes), assert(PW.Unlocks)
                local ply = {} --[[@as Player]]
                local def = fixture()
                def.Tiers[1].milestoneModel, def.Tiers[2].milestoneModel = def.Tiers[2].milestoneModel, nil
                local pass = assert(passes._Compile(packId, def, function() return true end))
                local store = assert(PW.Progression)._NewStore()
                local reason, grants, mounted, entitled = "", 0, false, false
                stub(assert(PW.Economy), "_Active").with(function() return true end)
                stub(unlocks, "IsReady").with(function() return true end)
                stub(unlocks, "HasClaim").with(function(_, key) return key == "pass:" .. packId .. ":t01" end)
                stub(unlocks, "IsEntitled").with(function(_, kind) return kind == "passes" or entitled end)
                stub(unlocks, "Describe").with(function()
                    return { kind = "models", id = arcticId, key = "models:" .. arcticId,
                        name = "Arctic", valid = mounted }
                end)
                stub(unlocks, "Grant").with(function() grants, entitled = grants + 1, true return 1 end)
                stub(unlocks, "_GrantPassTier").with(function() return 0, reason end)
                for _, failure in ipairs({ "receiptfull", "receipttimeout", "badreward" }) do
                    reason, mounted, entitled = failure, false, false
                    ---@type PW.PassServerPlayer
                    local profile = { file = { v = 1, passes = {} }, xp = { [packId] = 30 }, dirty = {}, claims = {} }
                    local before = grants
                    passes._ReconcileRewards(ply, pass, profile, unlocks, store)
                    expect(assert(profile.badReward)[packId]).to.beTrue()
                    expect(grants).to.equal(before)
                    mounted = true
                    passes._ReconcileRewards(ply, pass, profile, unlocks, store)
                    passes._ReconcileRewards(ply, pass, profile, unlocks, store)
                    expect(grants).to.equal(before + 1)
                end
            end
        },
        {
            name = "Reserve counts a repeated ordinary reward once but never grants an overlapping model early",
            func = function()
                local passes, unlocks, progression = assert(PW.Passes), assert(PW.Unlocks), assert(PW.Progression)
                local ply = {} --[[@as Player]]
                local store, def, earned = progression._NewStore(), fixture(), false
                def.Tiers[1].milestoneModel, def.Tiers[2].milestoneModel = def.Tiers[2].milestoneModel, nil
                ---@type table<string, PW.UnlockGrantMeta>
                local existing = {}
                for i = 1, unlocks.MaxGrants - 2 do existing["cards:fixture_" .. i] = { source = "fixture", at = 0 } end
                progression._StateOf(store, ply).grants = existing
                stub(assert(PW.Economy), "_Active").with(function() return true end)
                stub(unlocks, "IsReady").with(function() return true end)
                stub(unlocks, "HasClaim").with(function(_, key)
                    return not string.StartsWith(key, "pass:" .. packId .. ":") or key == "pass:" .. packId .. ":t01"
                end)
                stub(unlocks, "IsEntitled").with(function(_, kind) return kind == "passes" or earned end)
                stub(unlocks, "Describe").with(function()
                    return { kind = "models", id = arcticId, key = "models:" .. arcticId,
                        name = "Arctic", valid = true }
                end)
                stub(unlocks, "Grant").with(function() earned = true return 1 end)
                local function settle()
                    local pass = assert(passes._Compile(packId, def, function() return true end))
                    passes._SettleMilestoneModels(pass, 10, ply, unlocks, store)
                end
                def.Tiers[2].reward.items = { { kind = "models", id = arcticId } }
                settle()
                expect(earned).to.beFalse()
                def.Tiers[2].reward.items = { { kind = "cards", id = "legacy" } }
                def.Tiers[3] = { id = "t03", xp = 30, reward = def.Tiers[2].reward }
                settle()
                expect(earned).to.beTrue()
            end
        },
        {
            name = "Model milestone presentation reports local absence and never assumes host availability",
            func = function()
                local track = assert(PW.UI).PassTrack
                expect(track.MilestoneStatus(false, false, true, true)).to.equal("UNAVAILABLE LOCALLY")
                expect(track.MilestoneStatus(true, false, true, false)).to.equal("LOCKED")
                expect(track.MilestoneStatus(true, false, false, true)).to.equal("LOCKED")
                expect(track.MilestoneStatus(true, false, true, true)).to.equal("TIER REACHED · REQUIRES HOST CONTENT")
                expect(track.MilestoneStatus(true, true, true, true)).to.equal("OWNED")
            end
        },
        {
            name = "Six milestones retain the original curve and grant-only model files never become store offers",
            skip = absent,
            func = function()
                local pass = assert(assert(PW.Passes).GetDefinition(packId))
                local economy = assert(PW.Economy)
                local tiers = { [4] = "arctic", [8] = "seb", [12] = "guerilla",
                    [16] = "swat", [20] = "leet", [24] = "phoenix" }
                local paths = { arctic = arctic, seb = "models/css_seb_swat/css_seb.mdl",
                    swat = "models/css_seb_swat/css_swat.mdl",
                    guerilla = "models/sirgibs/ragdolls/css/terror_guerilla_player.mdl",
                    leet = "models/sirgibs/ragdolls/css/terror_leet_player.mdl",
                    phoenix = "models/sirgibs/ragdolls/css/terror_phoenix_player.mdl" }
                expect(pass.total).to.equal(222000)
                expect(#pass.tiers).to.equal(24)
                for i, tier in ipairs(pass.tiers) do
                    local suffix, model = tiers[i], tier.milestoneModel
                    if suffix == nil then
                        expect(model).to.beNil()
                    else
                        local id = "pack1_operator_" .. suffix
                        expect(assert(model).id).to.equal(id)
                        expect(economy.GetOffer("models:" .. id)).to.beNil()
                        local loadModel = assert(CompileFile("privatewar/models/" .. id .. ".lua"))
                        local env = { MODEL = { ClassName = id, Name = "", Model = "" } --[[@as PW.PlayerModel]] }
                        setfenv(loadModel, setmetatable(env, { __index = _G }))
                        loadModel()
                        local path = assert(paths[suffix])
                        expect(env.MODEL.Model).to.equal(path)
                        expect(env.MODEL.Price).to.beNil()
                        local unlock = { level = false, reward = "pass", hint = "Earned at Crossfire Pass tier " .. i }
                        expect(env.MODEL.Unlock).to.deepEqual(unlock)
                        local registered = PW.Registries.models.Get(id) --[[@as PW.PlayerModel?]]
                        if file.Exists(path, "GAME") and util.IsValidModel(path) then
                            local entry = assert(registered)
                            expect(entry.Model).to.equal(path)
                            expect(entry.Price).to.beNil()
                            expect(entry.Unlock).to.deepEqual(unlock)
                        else
                            expect(registered).to.beNil()
                        end
                    end
                end
            end
        },
        {
            name = "Operator enum reads do not emit lifecycle notifications or consult the active mode",
            skip = absent,
            func = function()
                local ops = assert(PW.Operators)
                stub(player_manager, "AllValidModels").with(function()
                    return { CSS_Arctic_Enhanced = arctic, kleiner = ops.FallbackPath, unrelated = arctic .. ".other" }
                end)
                local notifications, activeCalls = 0, 0
                stub(PW, "Notify").with(function() notifications = notifications + 1 end)
                local function modeCallback() activeCalls = activeCalls + 1 end
                local mode = { PW_ReserveOperatorPaths = modeCallback, _PW_ReserveOperatorPaths = modeCallback }
                local current = PW.ActiveMode
                PW.ActiveMode = mode --[[@as PW.Mode]]
                local ok, options = pcall(function()
                    local entity = assert(PW.Modules.Get("operators"))
                    local schema = PW.Settings._Schema(entity, "modules", function() end)
                    return PW.Settings._Options(assert(schema.model))
                end)
                PW.ActiveMode = current
                if not ok then error(tostring(options)) end
                expect(notifications).to.equal(0)
                expect(activeCalls).to.equal(0)
                expect(table.HasValue(assert(options), "CSS_Arctic_Enhanced")).to.beFalse()
                expect(table.HasValue(assert(options), "kleiner")).to.beTrue()
                expect(table.HasValue(assert(options), "unrelated")).to.beTrue()
            end
        },
        {
            name = "Only the installed Crossfire provider reserves all six aliases regardless of model availability",
            skip = absent,
            func = function()
                local ops = assert(PW.Operators)
                local terror = "models/sirgibs/ragdolls/css/terror_"
                local aliases = {
                    CSS_Arctic_Enhanced = arctic:upper():gsub("/", "\\"),
                    CSS_Guerilla_Enhanced = terror .. "guerilla_player.mdl",
                    CSS_Leet_Enhanced = terror .. "leet_player.mdl",
                    CSS_Phoenix_Enhanced = terror .. "phoenix_player.mdl",
                    Css_enhanced_seb = "models/css_seb_swat/css_seb.mdl",
                    Css_enhanced_swat = "models/css_seb_swat/css_swat.mdl"
                }
                local near = terror .. "arctic_player_variant.mdl"
                stub(player_manager, "AllValidModels").with(function()
                    local stock = table.Copy(aliases)
                    stock.variant, stock.kleiner = near, ops.FallbackPath
                    return stock
                end)
                local registry = assert(PW.Registries.models)
                stub(registry, "GetEnabledList").with(function() return {} end)
                local disabled = false
                stub(registry, "GetList").with(function()
                    if not disabled then return {} end
                    -- Present in the full list but not enabled, unlike the absent case.
                    return { { ClassName = arcticId, Model = arctic, Name = "Arctic" } }
                end)
                local input = ops.LiveInput()
                expect(input.economy).to.deepEqual({})
                expect(input.stock).to.deepEqual({ variant = near, kleiner = ops.FallbackPath })
                disabled = true
                input = ops.LiveInput()
                expect(input.economy).to.deepEqual({})
                expect(input.stock).to.deepEqual({ variant = near, kleiner = ops.FallbackPath })
                local entity = assert(PW.Modules.Get("operators"))
                local schema = PW.Settings._Schema(entity, "modules", function() end)
                local options = assert(PW.Settings._Options(assert(schema.model)))
                expect(table.HasValue(options, "models:" .. arcticId)).to.beTrue()
                expect(table.HasValue(options, "CSS_Arctic_Enhanced")).to.beFalse()
                local dispatch = hook.Call
                stub(hook, "Call").with(function(name, mode, ...)
                    if name == "_PW_ReserveOperatorPaths" then return end
                    return dispatch(name, mode, ...)
                end)
                local stock = assert(ops.LiveInput().stock)
                for name, path in pairs(aliases) do expect(stock[name]).to.equal(path) end
                expect(stock.variant).to.equal(near)
                expect(stock.kleiner).to.equal(ops.FallbackPath)
            end
        },
        {
            name = "Unmounted pack bodies are rejected and their stock aliases cannot equip them by name or auto",
            skip = absent,
            func = function()
                local ops = assert(PW.Operators)
                stub(file, "Exists").with(function() return false end)
                expect(PW.Ask("PW_PreRegister", "models", arcticId, { Model = arctic })).to.beFalse()
                stub(player_manager, "AllValidModels").with(function()
                    return { CSS_Arctic_Enhanced = arctic:upper():gsub("/", "\\"), kleiner = ops.FallbackPath }
                end)
                local live = ops.LiveInput()
                expect(assert(live.stock).CSS_Arctic_Enhanced).to.beNil()
                local list = ops.List({ stock = live.stock })
                local chosen, reason = ops.Resolve(list, "CSS_Arctic_Enhanced", "CSS_Arctic_Enhanced")
                expect(reason).to.equal("unknown")
                expect(assert(chosen).path).to.equal(ops.FallbackPath)
            end
        },
        {
            name = "Body admission validates the native model without an alias and only humans need a grant",
            skip = absent,
            func = function()
                local ops, modelKey = assert(PW.Operators), "models:" .. arcticId
                local validAsset, owned = false, false
                stub(file, "Exists").with(function(path, realm) return path == arctic and realm == "GAME" end)
                stub(util, "IsValidModel").with(function(path) return path == arctic and validAsset end)
                stub(player_manager, "AllValidModels").with(function() return {} end)
                local definition = { Model = arctic }
                expect(PW.Ask("PW_PreRegister", "models", arcticId, definition)).to.beFalse()
                validAsset = true
                expect(PW.Ask("PW_PreRegister", "models", arcticId, definition)).to.beNil()
                local function list()
                    return ops.List({ economy = { { id = arcticId, name = "Arctic", path = arctic } },
                        unlocked = function() return owned end })
                end
                local _, reason = ops.Resolve(list(), modelKey, nil)
                expect(reason).to.equal("locked")
                expect(assert(ops.BotPick(list(), function() return 0 end)).path).to.equal(arctic)
                owned = true
                expect(assert(ops.Resolve(list(), modelKey, nil)).path).to.equal(arctic)
            end
        }
    }
}
