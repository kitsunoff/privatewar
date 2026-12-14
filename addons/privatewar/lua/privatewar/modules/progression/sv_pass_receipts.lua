-- The tier-only receipt authority. Nothing unlocks or becomes spendable until the owner acknowledges a saved receipt.
local lib = assert(PW.Unlocks)
local module = MODULE
local offerSeconds = 10
local maxNonce = 2 ^ 32 - 1

---@param ply Player
---@return boolean
local function human(ply)
    return IsValid(ply) and ply:IsPlayer() and not ply:IsBot()
end

---@param store PW.ProgressionStore
---@param ply Player
---@param clock number
local function retireExpiredOffer(store, ply, clock)
    local offer = store.passReceiptOffers[ply]
    if offer == nil or clock < offer.deadline then return end
    local expired = store.expiredReceiptOffers[ply] or {}
    expired[offer.claim], store.expiredReceiptOffers[ply] = true, expired
    store.passReceiptOffers[ply] = nil
end

function lib._OfferPassTier(store, ply, claim, pay, now)
    if not lib._IsReady(store, ply) then return "notready" end
    local receipts = store.passReceipts[ply]
    if receipts == nil then return "notready" end
    if not lib._IsPassReceipt(claim) then return "badgrant" end
    if receipts[claim] then return "claimed" end
    local clock = now or SysTime()
    retireExpiredOffer(store, ply, clock)
    local expired = store.expiredReceiptOffers[ply] or {}
    if expired[claim] then return "receipttimeout" end
    if table.Count(receipts) + table.Count(expired) >= lib.MaxPassReceipts or store.lastReceiptNonce >= maxNonce then
        return "receiptfull"
    end
    if store.passReceiptOffers[ply] ~= nil then return "receiptpending" end
    local nonce = store.lastReceiptNonce + 1
    store.lastReceiptNonce = nonce
    store.passReceiptOffers[ply] = { nonce = nonce, claim = claim, deadline = clock + offerSeconds, pay = pay }
    store.sendPassReceipt(ply, nonce, claim)
    return "receiptpending"
end

function lib._AckPassTier(store, ply, nonce, claim, now)
    if not lib._IsReady(store, ply) then return false end
    retireExpiredOffer(store, ply, now or SysTime())
    local offer, receipts = store.passReceiptOffers[ply], store.passReceipts[ply]
    if offer == nil or receipts == nil or offer.nonce ~= nonce or offer.claim ~= claim then return false end
    store.passReceiptOffers[ply] = nil
    if receipts[claim] or table.Count(receipts) >= lib.MaxPassReceipts then return false end
    -- The owner already persisted the receipt. Consume the reservation even if revalidation refuses payout.
    receipts[claim] = true
    if not store.canPayPassTier(ply, claim) then
        print("[PW] passes: " .. claim .. " acknowledged but no longer eligible; payout withheld")
        return false
    end
    local ok, result, reason = pcall(offer.pay)
    if not ok or reason ~= nil then
        print("[PW] passes: " .. claim .. " acknowledged but payout refused: " .. tostring(ok and reason or result))
        return false
    end
    store.notify("PW_PassTierPaid", ply, claim)
    return true
end

util.AddNetworkString(lib.PassOfferMessage)

function lib._SendPassReceipt(ply, nonce, claim)
    net.Start(lib.PassOfferMessage)
    net.WriteUInt(nonce, 32)
    net.WriteString(claim)
    net.Send(ply)
end

PW.Net.Receive(lib.PassAckMessage, { who = "any", rate = 8, maxLen = lib.PassOfferMaxBytes, owner = module },
    function(ply, bits)
        local store = PW._Progression
        if store == nil or not human(ply) then return end
        local nonce, claim = lib._ReadPassOffer(bits, net.ReadUInt, net.ReadString)
        if nonce ~= nil and claim ~= nil then lib._AckPassTier(store, ply, nonce, claim) end
    end)

---@class PW.PassReceiptBatch
---@field total integer
---@field next integer
---@field untilTime number
---@field rows table<string, boolean>

---@type table<Player, PW.PassReceiptBatch>
local receiptBatches = setmetatable({}, { __mode = "k" })

function lib._ForgetPassReceiptOffer(store, ply)
    store.passReceiptOffers[ply] = nil
    store.expiredReceiptOffers[ply] = nil
    store.passReceipts[ply] = nil
    receiptBatches[ply] = nil
end

PW.HookFor(module, "PlayerDisconnected", function(_, ply) lib._ForgetPassReceiptOffer(PW._Progression, ply) end)

function lib._AcceptPassReceiptPart(store, ply, index, total, rows, now)
    if not human(ply) or store.passReceipts[ply] ~= nil or rows == nil
        or total < 1 or total > lib.MaxPassReceiptParts or index < 1 or index > total then return false end
    local clock = now or SysTime()
    ---@type PW.PassReceiptBatch?
    local batch = receiptBatches[ply]
    if batch ~= nil and clock >= batch.untilTime then
        receiptBatches[ply], batch = nil, nil
    end
    if batch == nil then
        if index ~= 1 then return false end
        batch = { total = total, next = 1, rows = {}, untilTime = clock + 30 }
    end
    if total ~= batch.total or index ~= batch.next then return false end
    local count = table.Count(rows)
    if count > lib.MaxPassReceiptPart or (index < total and count ~= lib.MaxPassReceiptPart)
        or (total > 1 and count == 0) then return false end
    local checked = lib._CheckPassReceipts(rows)
    if checked == nil then return false end
    for id in pairs(checked) do if batch.rows[id] then return false end end
    for id in pairs(checked) do batch.rows[id] = true end
    if index == total then
        receiptBatches[ply] = nil
        return lib._AcceptPassReceiptsUpload(store, ply, batch.rows)
    end
    batch.next = index + 1
    receiptBatches[ply] = batch
    return true
end

PW.Net.Receive("pw_unlocks_pass_receipts_upload",
    { who = "any", rate = 2, maxLen = lib.PassReceiptPartMaxBytes, owner = module }, function(ply, bits)
        local store = PW._Progression
        if bits < 40 or store == nil or store.passReceipts[ply] ~= nil or not human(ply) then return end
        local index, total = net.ReadUInt(8), net.ReadUInt(8)
        lib._AcceptPassReceiptPart(store, ply, index, total, lib._ReadPassReceipts(bits - 16, net.ReadUInt))
    end)
