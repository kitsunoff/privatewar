local passId = "vanilla"
local eliteKey = "models:combine_elite"
local tierIds = { "route_kanal", "rations", "city_escape", "ravenholm", "resupply", "coast_road",
    "nova_prospekt", "resistance_cache", "city_uprising", "citadel" }
local cardIds = { [1] = "vanilla_route_kanal", [4] = "vanilla_ravenholm", [7] = "vanilla_nova_prospekt",
    [10] = "vanilla_citadel" }

return {
    groupName = "PW Vanilla Pass core content",
    cases = {
        {
            name = "The shipped free pass opens the hub tab and keeps its ten stable rising thresholds",
            func = function()
                local passes, router = assert(PW.Passes), assert(PW.UI.Router)
                local pass = assert(passes.GetDefinition(passId))
                expect(pass.name).to.equal("Vanilla Pass")
                expect(pass.price).to.equal(0)
                expect(pass.total).to.equal(86000)
                expect(#pass.tiers).to.equal(#tierIds)
                local screen = { ClassName = "passes_home", Tab = "passes", Root = true,
                    Build = function() return {} end } --[[@as PW.Screen]]
                local view = router.New({ screen })
                expect(view.tabs[4].id).to.equal("passes")
                expect(view.tabs[4].locked).to.beFalse()

                local ply = {} --[[@as Player]]
                local economy, unlocks = assert(PW.Economy), assert(PW.Unlocks)
                stub(economy, "_Active").with(function() return true end)
                stub(unlocks, "IsEntitled").with(function() return false end)
                expect(passes.IsOwned(ply, pass)).to.beTrue()
                local priorCost, threshold = 0, 0
                local owns = function(id) return id == passId and passes.IsOwned(ply, pass) end
                for i, tier in ipairs(pass.tiers) do
                    expect(tier.id).to.equal(tierIds[i])
                    expect(tier.xp > priorCost).to.beTrue()
                    priorCost = tier.xp
                    threshold = threshold + tier.xp
                    local routed = passes._RouteXP(passes.Definitions(), {}, threshold, nil, owns)
                    expect(routed[passId]).to.equal(threshold)
                    local rows = passes._TierRows(pass, threshold, function(key)
                        return key == "pass:vanilla:" .. tierIds[i]
                    end)
                    expect(rows[i].claimed).to.beTrue()
                    expect(rows[i].into).to.equal(tier.xp)
                    if rows[i + 1] ~= nil then expect(rows[i + 1].into).to.equal(0) end
                end
            end
        },
        {
            name = "Vanilla yields only on overflow and preserves the last pack's purchase and XP routes",
            func = function()
                local passes, economy = assert(PW.Passes), assert(PW.Economy)
                local registry = PW.Registries.passes
                local vanilla = assert(registry.Get(passId))
                local limit = passes.MaxInstalledPasses
                local paidId = "fixture_" .. limit
                ---@type PW.Entity[], PW.Entity[]
                local fixtures, enabled = {}, {}
                for i = limit, 1, -1 do
                    local id = "fixture_" .. i
                    local fixture = { ClassName = id, Name = id, Description = id, Order = 2 * i - 5,
                        Price = i == limit and 300 or 0, Tiers = { { id = "first", xp = 100, reward = { xp = 10 } } } }
                    fixtures[i] = fixture --[[@as PW.Entity]]
                    enabled[#enabled + 1] = fixtures[i]
                end
                stub(registry, "GetEnabledList").with(function() return enabled end)
                local entitled = false
                local ply = {} --[[@as Player]]
                stub(economy, "_Active").with(function() return true end)
                stub(assert(PW.Unlocks), "IsEntitled").with(function(_, kind, id)
                    return entitled and kind == "passes" and id == paidId
                end)
                ---@param id string
                local function owns(id)
                    local pass = passes.GetDefinition(id)
                    return pass ~= nil and passes.IsOwned(ply, pass)
                end

                local function paidPath()
                    entitled = false
                    local definitions = passes.Definitions()
                    local beforePurchase = passes._RouteXP(definitions, {}, 1, paidId, owns)
                    assert(beforePurchase[paidId] == nil)
                    ---@type PW.EconomyContext
                    local ctx = { catalogue = economy._LiveCatalogue(), offered = {}, currency = 300,
                        unlocked = function() return false end, owned = function() return false end }
                    local quote = assert(economy._Quote(ctx, "passes:" .. paidId))
                    entitled = true
                    local routed = passes._RouteXP(definitions, {}, 1, paidId, owns)
                    return { quote.price, quote.grants[1], routed[paidId] }
                end

                local before = passes.Definitions()
                expect(#before).to.equal(limit)
                expect(before[limit].id).to.equal(paidId)
                local paidBefore = paidPath()
                expect(paidBefore).to.deepEqual({ 300, "passes:" .. paidId, 1 })
                enabled[#enabled + 1] = vanilla
                expect(passes.Definitions()).to.deepEqual(before)
                expect(paidPath()).to.deepEqual(paidBefore)
                expect(passes.GetDefinition(passId)).to.beNil()

                table.remove(enabled, 1)
                local exactlyFull = passes.Definitions()
                expect(#exactlyFull).to.equal(limit)
                expect(exactlyFull[3].id).to.equal(passId)
                expect(exactlyFull[limit].id).to.equal(fixtures[limit - 1].ClassName)
                enabled = { fixtures[3], vanilla, fixtures[1] }
                local mixed = passes.Definitions()
                expect(#mixed).to.equal(3)
                expect({ mixed[1].id, mixed[2].id, mixed[3].id }).to.deepEqual({ fixtures[1].ClassName,
                    passId, fixtures[3].ClassName })
            end
        },
        {
            name = "Shipped tiers grant cards and XP; the CR and Combine Elite bonuses respect the economy",
            func = function()
                local passes, p, u = assert(PW.Passes), assert(PW.Progression), assert(PW.Unlocks)
                local pass = assert(passes.GetDefinition(passId))
                local elite = assert(p._RegistryLookup("models", "combine_elite"))
                expect(elite.Model).to.equal("models/player/combine_super_soldier.mdl")
                expect(elite.Price).to.equal(2000)
                expect(elite.Unlock).to.beNil()

                for _, scenario in ipairs({ "new", "purchased", "economy_off" }) do
                    local enabled = scenario ~= "economy_off"
                    local ply = { IsValid = function() return true end, IsPlayer = function() return true end,
                        IsBot = function() return false end } --[[@as Player]]
                    local store = p._NewStore({ read = function(key)
                        if key == "progression.xpscale" then return 1 end
                    end,
                        publish = function() end, notify = function() end, ownedActive = function() return enabled end,
                        canPayPassTier = function() return true end })
                    assert(u._OnUpload(store, ply, { grants = {}, claims = {} }))
                    assert(u._AcceptPassReceiptsUpload(store, ply, {}))
                    if scenario == "purchased" then p._StateOf(store, ply).owned = { [eliteKey] = true } end

                    local previous = PW._Progression
                    PW._Progression = store
                    local ok, err = pcall(function()
                        local open, why = u.IsUnlocked(ply, "models", "combine_elite")
                        expect(open).to.equal(scenario ~= "new")
                        expect(why).to.equal(scenario == "new" and "price" or (enabled and "purchase" or "default"))
                        expect(u.IsEntitled(ply, "models", "combine_elite") == true).to.equal(scenario == "purchased")
                        for i, tier in ipairs(pass.tiers) do
                            local key = "pass:vanilla:" .. tier.id
                            ---@type string[]
                            local expectedItems = {}
                            local card = cardIds[i]
                            if card ~= nil then
                                local entry = assert(p._RegistryLookup("cards", card))
                                expect(entry.Price).to.beNil()
                                expect(file.Exists("materials/" .. entry.Material, "GAME")).to.beTrue()
                                expect({ u.IsUnlocked(ply, "cards", card) }).to.deepEqual({ false, "grant_only" })
                                expectedItems[1] = "cards:" .. card
                            end
                            if i == #tierIds and scenario == "new" then expectedItems[2] = eliteKey end
                            local quote = function() return passes._QuoteTierReward(u, ply, tier.reward, key) end
                            expect(quote().items).to.deepEqual(expectedItems)
                            local before = p._GetState(store, ply)
                            local xp, cr = before.xp, before.currency
                            expect((tier.reward.xp or 0) > 0).to.beTrue()
                            expect({ u._GrantPassTier(store, ply, quote) }).to.deepEqual({ 0, "receiptpending" })
                            local offer = assert(store.passReceiptOffers[ply])
                            expect(u._AckPassTier(store, ply, offer.nonce, key, offer.deadline - 1)).to.beTrue()
                            local after = p._GetState(store, ply)
                            expect(after.xp - xp).to.equal(tier.reward.xp)
                            expect(after.currency - cr).to.equal(enabled and (tier.reward.currency or 0) or 0)
                            for _, item in ipairs(expectedItems) do
                                expect(assert(after.grants)[item].grant).to.equal(key)
                            end
                            if card ~= nil then
                                expect({ u.IsUnlocked(ply, "cards", card) }).to.deepEqual({ true, "grant" })
                            end
                            expect({ u._GrantPassTier(store, ply, quote) }).to.deepEqual({ 0, "claimed" })
                        end
                        local final = p._GetState(store, ply)
                        expect(final.xp).to.equal(8850)
                        expect(final.currency).to.equal(enabled and 950 or 0)
                        expect((final.grants or {})[eliteKey] ~= nil).to.equal(scenario == "new")
                        expect(u.IsEntitled(ply, "models", "combine_elite") == true).to.equal(enabled)
                    end)
                    PW._Progression = previous
                    assert(ok, scenario .. ": " .. tostring(err))
                end
            end
        }
    }
}
