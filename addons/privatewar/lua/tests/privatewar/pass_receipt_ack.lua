local p, u = assert(PW.Progression), assert(PW.Unlocks)
local id = "pass:field:t1"
local reward = { source = "pass", grant = id, xp = 20, currency = 150 }

---@return Player
local function human()
    return { IsValid = function() return true end, IsPlayer = function() return true end,
        IsBot = function() return false end } --[[@as Player]]
end

---@param store PW.ProgressionStore
---@param ply Player
---@param receipts table<string, boolean>
local function ready(store, ply, receipts)
    assert(u._OnUpload(store, ply, { grants = {}, claims = {} }))
    assert(u._AcceptPassReceiptsUpload(store, ply, receipts))
end

---@param balances PW.ProgressionDelta[]
---@param eligible? fun(): boolean
---@return PW.ProgressionStore
local function boot(balances, eligible)
    return p._NewStore({ read = function(key)
        if key == "progression.unlockall" then return false end
    end, publish = function() end,
        ownedActive = function() return true end, notify = function() end,
        canPayPassTier = eligible or function() return true end,
        sendDelta = function(_, delta) balances[#balances + 1] = delta end })
end

return {
    groupName = "PW pass receipt durability handshake",
    cases = {
        {
            name = "The fixed receipt offer envelope rejects short, trailing, malformed and zero-nonce messages",
            func = function()
                local claim = "pass:" .. string.rep("a", u.MaxGrantIdLength - 7) .. ":a"
                local bits = (5 + #claim) * 8
                local nonce = 5
                local uint = function() return nonce end
                local text = function() return claim end
                expect(bits).to.equal(u.PassOfferMaxBytes * 8)
                expect({ u._ReadPassOffer(bits, uint, text) }).to.deepEqual({ 5, claim })
                expect(u._ReadPassOffer(bits - 8, uint, text) == nil).to.beTrue()
                expect(u._ReadPassOffer(bits + 8, uint, text) == nil).to.beTrue()
                nonce = 0
                expect(u._ReadPassOffer(bits, uint, text) == nil).to.beTrue()
                nonce = 5
                expect(u._ReadPassOffer(bits, uint, function() return "not_a_receipt" end) == nil).to.beTrue()
            end
        },
        {
            name = "Tier XP, CR and items remain unavailable until durable receipt ACK",
            func = function()
                local ply = human()
                ---@type PW.ProgressionDelta[]
                local deltas = {}
                local store = boot(deltas)
                ready(store, ply, {})
                stub(u, "_Known").with(function(key) return key == "cards:handshake_fixture" end)
                local items = { "cards:handshake_fixture" }
                expect({ u._Grant(store, ply, items, reward) }).to.deepEqual({ 0, "receiptpending" })
                local offer = assert(store.passReceiptOffers[ply])
                local economy = assert(PW.Economy)
                local shop = economy._NewStore({ progression = store, notify = function() end,
                    catalogue = function() return { passes = { sale = { Name = "Fixture", Price = 100 } } } end })
                expect({ u._Grant(store, ply, {}, { source = "pass", grant = "pass:field:t2" }) })
                    .to.deepEqual({ 0, "receiptpending" })
                expect(store.passReceiptOffers[ply]).to.equal(offer)
                expect(p._GetState(store, ply).xp).to.equal(0)
                expect(p._GetState(store, ply).currency).to.equal(0)
                expect((p._GetState(store, ply).grants or {})[items[1]]).to.beNil()
                expect(p._SpendCurrency(store, ply, 100)).to.beFalse()
                expect({ economy._Buy(shop, ply, "passes:sale") }).to.deepEqual({ false, "funds" })
                expect(#deltas).to.equal(0)
                ---@type PW.ProgressionLocal
                local client = {}
                expect(u._PersistPassOffer(client, id, function() return false end)).to.beFalse()
                expect(#deltas).to.equal(0)
                expect(store.passReceipts[ply][id]).to.beNil()
                expect(u._PersistPassOffer(client, id, function() return true end)).to.beTrue()
                expect(u._AckPassTier(store, ply, offer.nonce, id, offer.deadline - 1)).to.beTrue()
                expect(#deltas).to.equal(1)
                expect(deltas[1].xp).to.equal(20)
                expect(deltas[1].earned).to.equal(150)
                expect(next(deltas[1].claims or {})).to.beNil()
                expect(assert(deltas[1].granted)[items[1]].grant).to.equal(id)
                expect({ economy._Buy(shop, ply, "passes:sale") }).to.deepEqual({ true, "" })
                expect(assert(deltas[2].owned)["passes:sale"]).to.beTrue()
                expect(u._AckPassTier(store, ply, offer.nonce, id, offer.deadline - 1)).to.beFalse()
                expect(u._PersistPassOffer(client, id, function() return true end)).to.beFalse()
            end
        },
        {
            name = "A rolling grant that fills the last slot after offer still leaves the tier XP and fallback CR",
            func = function()
                local ply = human()
                ---@type PW.ProgressionDelta[]
                local deltas = {}
                local store = boot(deltas)
                ---@type table<string, boolean>
                local roster = {}
                for i = 1, u.MaxGrants - 1 do roster["cards:fixture_" .. i] = true end
                assert(u._OnUpload(store, ply, { grants = roster, claims = {} }))
                assert(u._AcceptPassReceiptsUpload(store, ply, {}))
                stub(u, "_Known").with(function() return true end)
                local tierItem = "cards:tier"
                local pass = assert(PW.Passes)
                local authored = { xp = 20, currency = 150, duplicateCurrency = 25,
                    items = { { kind = "cards", id = "tier" } } }
                stub(u, "Describe").with(function()
                    return { key = tierItem, valid = true, kind = "cards", id = "tier", name = "Tier" }
                end)
                stub(u, "IsUnlocked").with(function() return false end)
                local reservation = { u._GrantPassTier(store, ply, function()
                    return pass._QuoteTierReward(u, ply, authored, id)
                end) }
                expect(reservation).to.deepEqual({ 0, "receiptpending" })
                local offer = assert(store.passReceiptOffers[ply])
                expect({ u._Grant(store, ply, { "cards:last" }, { source = "challenge" }) }).to.deepEqual({ 1 })
                expect(u._AckPassTier(store, ply, offer.nonce, id, offer.deadline - 1)).to.beTrue()
                expect(#deltas).to.equal(2)
                expect(deltas[2].earned).to.equal(175)
                expect(deltas[2].xp).to.equal(20)
                expect((p._GetState(store, ply).grants or {})[tierItem]).to.beNil()
                expect(u._AckPassTier(store, ply, offer.nonce, id, offer.deadline - 1)).to.beFalse()
                expect(#deltas).to.equal(2)
            end
        },
        {
            name = "An item bought or granted after offer is converted to duplicate CR at ACK",
            func = function()
                local economy, passes = assert(PW.Economy), assert(PW.Passes)
                ---@type table<Player, PW.ProgressionStore>
                local active = {}
                local item = "cards:overlap"
                local authored = { xp = 20, currency = 15, duplicateCurrency = 25,
                    items = { { kind = "cards", id = "overlap" } } }
                stub(u, "_Known").with(function() return true end)
                stub(u, "Describe").with(function()
                    return { key = item, valid = true, kind = "cards", id = "overlap", name = "Overlap" }
                end)
                stub(u, "IsUnlocked").with(function(owner)
                    local ply = owner --[[@as Player]]
                    local store = assert(active[ply])
                    local state = p._StateOf(store, owner)
                    return (state.owned or {})[item] == true or (state.grants or {})[item] ~= nil
                end)
                for _, edge in ipairs({ "buy", "grant", "none" }) do
                    local ply = human()
                    ---@type PW.ProgressionDelta[]
                    local deltas = {}
                    local store = boot(deltas)
                    active[ply] = store
                    ready(store, ply, {})
                    local _, reason = u._GrantPassTier(store, ply, function()
                        return passes._QuoteTierReward(u, ply, authored, id)
                    end)
                    expect(reason).to.equal("receiptpending")
                    local offer = assert(store.passReceiptOffers[ply])
                    if edge == "buy" then
                        p._StateOf(store, ply).currency = 100
                        local shop = economy._NewStore({ progression = store, notify = function() end,
                            catalogue = function() return { cards = { overlap = { Price = 100 } } } end })
                        expect({ economy._Buy(shop, ply, item) }).to.deepEqual({ true, "" })
                    elseif edge == "grant" then
                        expect({ u._Grant(store, ply, { item }, { source = "challenge" }) }).to.deepEqual({ 1 })
                    end
                    expect(u._AckPassTier(store, ply, offer.nonce, id, offer.deadline - 1)).to.beTrue()
                    local last = deltas[#deltas]
                    expect(last.xp).to.equal(20)
                    expect(last.earned).to.equal(edge == "none" and 15 or 40)
                    expect((last.granted or {})[item] ~= nil).to.equal(edge == "none")
                    expect(u._AckPassTier(store, ply, offer.nonce, id, offer.deadline - 1)).to.beFalse()
                end
            end
        },
        {
            name = "Expired claims stay blocked but release the slot for another pass on the same connection",
            func = function()
                local ply = human()
                ---@type PW.ProgressionDelta[]
                local deltas = {}
                local store = boot(deltas)
                ready(store, ply, {})
                expect(u._OfferPassTier(store, ply, id, function() return 0 end, 0)).to.equal("receiptpending")
                local old = assert(store.passReceiptOffers[ply])
                local other = "pass:second:t1"
                local nextReason = u._OfferPassTier(store, ply, other, function() return 0 end, old.deadline)
                expect(nextReason).to.equal("receiptpending")
                local fresh = assert(store.passReceiptOffers[ply])
                expect(fresh.nonce > old.nonce).to.beTrue()
                expect(u._AckPassTier(store, ply, old.nonce, id, old.deadline)).to.beFalse()
                expect(u._AckPassTier(store, ply, fresh.nonce, other, old.deadline)).to.beTrue()
                local retry = u._OfferPassTier(store, ply, id, function() return 0 end, old.deadline)
                expect(retry).to.equal("receipttimeout")
                expect(store.passReceiptOffers[ply]).to.beNil()
            end
        },
        {
            name = "Foreign, mismatched, expired and disconnected ACKs cannot pay or recycle a nonce",
            func = function()
                local ply, guest = human(), human()
                ---@type PW.ProgressionDelta[]
                local deltas = {}
                local store = boot(deltas)
                ready(store, ply, {})
                ready(store, guest, {})
                assert(select(2, u._Grant(store, ply, {}, reward)) == "receiptpending")
                local offer = assert(store.passReceiptOffers[ply])
                local now = offer.deadline - 1
                expect(u._AckPassTier(store, guest, offer.nonce, id, now)).to.beFalse()
                expect(u._AckPassTier(store, ply, offer.nonce + 1, id, now)).to.beFalse()
                expect(u._AckPassTier(store, ply, offer.nonce, "pass:field:t2", now)).to.beFalse()
                expect(u._AckPassTier(store, ply, offer.nonce, id, offer.deadline)).to.beFalse()
                local retry = u._OfferPassTier(store, ply, id, function() return 0 end, offer.deadline)
                expect(retry).to.equal("receipttimeout")
                u._ForgetPassReceiptOffer(store, ply)
                expect(u._AckPassTier(store, ply, offer.nonce, id, now)).to.beFalse()
                assert(select(2, u._Grant(store, guest, {}, reward)) == "receiptpending")
                local nextOffer = assert(store.passReceiptOffers[guest])
                expect(nextOffer.nonce > offer.nonce).to.beTrue()
                expect(u._AckPassTier(store, guest, offer.nonce, id, now)).to.beFalse()
                expect(#deltas).to.equal(0)
            end
        },
        {
            name = "A durable receipt prevents replay on revalidation refusal and reconnect before payout",
            func = function()
                local ply = human()
                ---@type PW.ProgressionDelta[]
                local deltas = {}
                local eligible = true
                local store = boot(deltas, function() return eligible end)
                ready(store, ply, {})
                assert(select(2, u._Grant(store, ply, {}, reward)) == "receiptpending")
                local offer = assert(store.passReceiptOffers[ply])
                ---@type PW.ProgressionLocal
                local client = {}
                assert(u._PersistPassOffer(client, id, function() return true end))
                eligible = false
                expect(u._AckPassTier(store, ply, offer.nonce, id, offer.deadline - 1)).to.beFalse()
                expect(store.passReceipts[ply][id]).to.beTrue()
                expect({ u._Grant(store, ply, {}, reward) }).to.deepEqual({ 0, "claimed" })
                local nextHost, joined = boot(deltas), human()
                ready(nextHost, joined, assert(client.passReceipts))
                expect({ u._Grant(nextHost, joined, {}, reward) }).to.deepEqual({ 0, "claimed" })
                expect(#deltas).to.equal(0)
            end
        }
    }
}
