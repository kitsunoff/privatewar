local p = assert(PW.Progression)
local u = assert(PW.Unlocks)
local claim = "pass:field_kit:t01"
local reward = { source = "pass", grant = claim, xp = 20, currency = 10 }

---@param balances PW.ProgressionDelta[]
---@return PW.ProgressionStore, Player
local function boot(balances)
    local ply = { IsValid = function() return true end, IsPlayer = function() return true end,
        IsBot = function() return false end } --[[@as Player]]
    local store = p._NewStore({ read = function() return nil end, publish = function() end,
        ownedActive = function() return true end, notify = function() end,
        canPayPassTier = function() return true end,
        sendDelta = function(_, delta) balances[#balances + 1] = delta end })
    assert(u._OnUpload(store, ply, { grants = {}, claims = {} }))
    return store, ply
end

---@param store PW.ProgressionStore
---@param ply Player
---@param receipts table<string, boolean>
---@return boolean
local function upload(store, ply, receipts)
    local accept = rawget(u, "_AcceptPassReceiptsUpload")
        --[[@as (fun(store: PW.ProgressionStore, ply: Player, receipts: table<string, boolean>): boolean)?]]
    return accept ~= nil and accept(store, ply, receipts)
end

return {
    groupName = "PW permanent pass receipts",
    cases = {
        {
            name = "Tier grants require receipt readiness, while ordinary legacy grants still work",
            func = function()
                local store, ply = boot({})
                expect({ u._Grant(store, ply, {}, { grant = "challenge:old:kills", source = "challenge" }) })
                    .to.deepEqual({ 0 })
                expect({ u._Grant(store, ply, {}, reward) }).to.deepEqual({ 0, "notready" })
            end
        },
        {
            name = "A pass receipt survives ordinary claim churn and blocks XP and CR on another host",
            func = function()
                ---@type PW.ProgressionDelta[]
                local balances = {}
                expect(u.MaxClaims).to.equal(256)
                local store, first = boot(balances)
                expect(upload(store, first, {})).to.beTrue()
                expect({ u._Grant(store, first, {}, reward) }).to.deepEqual({ 0, "receiptpending" })
                local offer = assert(store.passReceiptOffers[first])
                expect(u._AckPassTier(store, first, offer.nonce, claim, offer.deadline - 1)).to.beTrue()
                expect(balances[1].xp).to.equal(20)
                expect(balances[1].earned).to.equal(10)
                expect(next(balances[1].claims or {})).to.beNil()
                for i = 1, u.MaxClaims + 1 do
                    local opts = { source = "challenge", grant = "challenge:fixture:kill_" .. i }
                    assert(select(2, u._Grant(store, first, {}, opts)) == nil)
                end
                expect({ u._Grant(store, first, {}, reward) }).to.deepEqual({ 0, "claimed" })
                local other, guest = boot(balances)
                expect(upload(other, guest, { [claim] = true })).to.beTrue()
                local before = #balances
                expect({ u._Grant(other, guest, {}, reward) }).to.deepEqual({ 0, "claimed" })
                expect(#balances).to.equal(before)
                expect(p._GetState(other, guest).xp).to.equal(0)
                expect(p._GetState(other, guest).currency).to.equal(0)
            end
        },
        {
            name = "At permanent receipt capacity the next tier is refused without evicting an old receipt",
            func = function()
                local store, ply = boot({})
                local limit = rawget(u, "MaxPassReceipts") --[[@as integer?]]
                expect(limit ~= nil).to.beTrue()
                ---@type table<string, boolean>
                local receipts = {}
                for i = 1, assert(limit) do receipts["pass:old:t" .. i] = true end
                expect(upload(store, ply, receipts)).to.beTrue()
                expect({ u._Grant(store, ply, {}, reward) }).to.deepEqual({ 0, "receiptfull" })
                expect({ u._Grant(store, ply, {}, { source = "pass", grant = "pass:old:t1" }) })
                    .to.deepEqual({ 0, "claimed" })
                expect(p._GetState(store, ply).xp).to.equal(0)
                expect(p._GetState(store, ply).currency).to.equal(0)
            end
        },
        {
            name = "Receipt upload round-trips a full maximum-size index and rejects short, trailing or duplicate data",
            func = function()
                local write = rawget(u, "_WritePassReceipts")
                    --[[@as (fun(receipts: table<string, boolean>, put: fun(v: integer, width: integer)): boolean)?]]
                local read = rawget(u, "_ReadPassReceipts")
                    --[[@as (fun(bits: integer, take: fun(width: integer): integer): table<string, boolean>?)?]]
                local limit = rawget(u, "MaxPassReceipts") --[[@as integer?]]
                expect(write ~= nil and read ~= nil and limit ~= nil).to.beTrue()
                ---@type table<string, boolean>
                local receipts = {}
                for i = 1, assert(limit) do
                    local id = "pass:field:t" .. i
                    receipts[id .. string.rep("x", 64 - #id)] = true
                end
                ---@type integer[]
                local values = {}
                local bits, pos = 0, 0
                ---@type PW.ChallengeWireWriter
                local put = function(v, width)
                    values[#values + 1] = v
                    bits = bits + width
                end
                expect(assert(write)(receipts, put)).to.beTrue()
                expect(bits).to.equal((3 + 65 * assert(limit)) * 8)
                local take = function() pos = pos + 1 return assert(values[pos]) end
                expect(assert(read)(bits, take)).to.deepEqual(receipts)
                pos = 0
                expect(assert(read)(bits - 1, take)).to.beNil()
                pos = 0
                expect(assert(read)(bits + 8, take)).to.beNil()
                ---@type table<string, boolean>
                local part = {}
                local partCount = 0
                for id in pairs(receipts) do
                    part[id], partCount = true, partCount + 1
                    if partCount == u.MaxPassReceiptPart then break end
                end
                local partBits = 16 -- live index and total
                ---@type PW.ChallengeWireWriter
                local countBits = function(_, width) partBits = partBits + width end
                expect(assert(write)(part, countBits)).to.beTrue()
                expect(partBits).to.equal(u.PassReceiptPartMaxBytes * 8)
                expect(u.MaxPassReceiptPart * u.MaxPassReceiptParts).to.equal(u.MaxPassReceipts)
                pos = 0
                -- The first two keys have full length. Replace the second by a duplicate.
                for i = 3, 67 do values[i + 65] = values[i] end
                expect(assert(read)(bits, take)).to.beNil()
            end
        },
        {
            name = "Receipt chunks never make a partial, duplicate or out-of-order upload ready",
            func = function()
                local store, ply = boot({})
                local accept = assert(u._AcceptPassReceiptPart)
                ---@type table<string, boolean>
                local first = {}
                for i = 1, u.MaxPassReceiptPart do first["pass:pack:t" .. i] = true end
                expect(accept(store, ply, 2, 2, { [claim] = true })).to.beFalse()
                expect(accept(store, ply, 1, 2, first)).to.beTrue()
                expect(accept(store, ply, 1, 2, first)).to.beFalse()
                expect({ u._Grant(store, ply, {}, reward) }).to.deepEqual({ 0, "notready" })
                local _, guest = boot({})
                expect(accept(store, guest, 1, 1, {})).to.beTrue()
                expect(store.passReceipts[guest]).to.deepEqual({})
                expect(store.passReceipts[ply]).to.beNil()
                expect(accept(store, ply, 2, 2, { ["pass:pack:t1"] = true })).to.beFalse()
                expect(accept(store, ply, 2, 3, { [claim] = true })).to.beFalse()
                expect(accept(store, ply, 2, 2, { [claim] = true })).to.beTrue()
                expect({ u._Grant(store, ply, {}, reward) }).to.deepEqual({ 0, "claimed" })
            end
        },
        {
            name = "A missing receipt chunk times out without making old or partial receipts ready",
            func = function()
                local store, ply = boot({})
                ---@type table<string, boolean>
                local first = {}
                for i = 1, u.MaxPassReceiptPart do first["pass:pack:t" .. i] = true end
                expect(u._AcceptPassReceiptPart(store, ply, 1, 2, first, 0)).to.beTrue()
                expect(u._AcceptPassReceiptPart(store, ply, 2, 2, { [claim] = true }, 31)).to.beFalse()
                expect({ u._Grant(store, ply, {}, reward) }).to.deepEqual({ 0, "notready" })
                expect(u._AcceptPassReceiptPart(store, ply, 1, 2, first, 32)).to.beTrue()
                expect(u._AcceptPassReceiptPart(store, ply, 2, 2, { [claim] = true }, 33)).to.beTrue()
            end
        },
        {
            name = "A failed tier receipt cannot discard already pending match, weapon, currency or rested progress",
            func = function()
                ---@type PW.ProgressionDelta[]
                local emitted = {}
                local store, ply = boot(emitted)
                assert(upload(store, ply, {}))
                local pending = p._PendingOf(store, ply)
                pending.xp, pending.weapons.weapon_fixture, pending.earned, pending.rested = 100, 50, 3, 25
                expect({ u._Grant(store, ply, {}, reward) }).to.deepEqual({ 0, "receiptpending" })
                expect(#emitted).to.equal(0)
                local offer = assert(store.passReceiptOffers[ply])
                local starting = p._FileFromJson(nil)
                starting.rested = { pool = 100, seen = 0 }
                ---@type PW.ProgressionLocal
                local client = { file = starting }
                ---@type PW.UnlockClientIO
                local io = { writeUnlocks = function() end, writeProgression = function() end,
                    notify = function() end }
                expect(u._PersistPassOffer(client, claim, function() return false end)).to.beFalse()
                p._Flush(store, ply)
                expect(#emitted).to.equal(1)
                expect(emitted[1].xp).to.equal(100)
                expect(emitted[1].rested).to.equal(25)
                expect(emitted[1].claims == nil or next(emitted[1].claims) == nil).to.beTrue()
                expect(u._ClientDelta(client, emitted[1], ply, io)).to.beTrue()
                local file = assert(client.file)
                expect(file.xp).to.equal(100)
                expect(file.weapons.weapon_fixture).to.equal(50)
                expect(file.currency).to.equal(3)
                expect(assert(file.rested).pool).to.equal(75)
                expect(u._AckPassTier(store, ply, offer.nonce, claim, offer.deadline)).to.beFalse()
                expect(#emitted).to.equal(1)
            end
        },
        {
            name = "An obsolete tier delta cannot create rewards even after a new receipt was stored",
            func = function()
                ---@type PW.ProgressionLocal
                local client = {}
                ---@type string[]
                local trace = {}
                ---@type PW.UnlockClientIO
                local io = { writeUnlocks = function() trace[#trace + 1] = "unlocks" end,
                    writeProgression = function() trace[#trace + 1] = "progression" end,
                    notify = function() end }
                local _, ply = boot({})
                ---@type PW.ProgressionDelta
                local delta = { session = 10, seq = 1, xp = 20, earned = 10, spent = 0, owned = {}, weapons = {},
                    claims = { [claim] = 1 } }
                expect(u._ClientDelta(client, delta, ply, io)).to.beFalse()
                expect(u._PersistPassOffer(client, claim, function() return true end)).to.beTrue()
                expect(u._ClientDelta(client, delta, ply, io)).to.beFalse()
                expect(trace).to.deepEqual({})
                expect(client.file).to.beNil()
            end
        }
    }
}
