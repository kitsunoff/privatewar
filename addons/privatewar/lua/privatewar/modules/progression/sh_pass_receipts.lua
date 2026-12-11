-- Pass tier receipts never consume rolling claim slots. A durable receipt authorizes a separate tier payout.
local lib = assert(PW.Unlocks)
local version = 1
lib.MaxPassReceipts = 768
-- Version + count, then length-prefixed IDs; the live envelope adds two one-byte ordinals.
lib.MaxPassReceiptPart = 128
lib.MaxPassReceiptParts = math.ceil(lib.MaxPassReceipts / lib.MaxPassReceiptPart)
lib.PassReceiptUploadMaxBytes = 3 + lib.MaxPassReceipts * (1 + lib.MaxGrantIdLength)
lib.PassReceiptPartMaxBytes = 5 + lib.MaxPassReceiptPart * (1 + lib.MaxGrantIdLength)
lib.PassReceiptFilePath = "privatewar/pass_receipts.json"
lib.PassOfferMessage = "pw_unlocks_pass_receipt_offer"
lib.PassAckMessage = "pw_unlocks_pass_receipt_ack"
lib.PassOfferMaxBytes = 5 + lib.MaxGrantIdLength

function lib._IsPassReceipt(id)
    return lib._CheckGrantId(id) ~= nil and id:match("^pass:[%l%d_]+:[%l%d_%-]+$") ~= nil
end

function lib._CheckPassReceipts(raw)
    if type(raw) ~= "table" then return nil end
    ---@type table<string, boolean>
    local out = {}
    local count = 0
    for id, value in pairs(raw --[[@as table<any, any>]]) do
        if value ~= true or not lib._IsPassReceipt(id) or count == lib.MaxPassReceipts then return nil end
        out[id], count = true, count + 1
    end
    return out
end

function lib._PassReceiptsFromFile(raw)
    if type(raw) ~= "table" then return nil end
    local file = raw --[[@as table<string, any>]]
    return file.v == version and lib._CheckPassReceipts(file.receipts) or nil
end

function lib._PassReceiptsToFile(receipts)
    return { v = version, receipts = receipts }
end

function lib._WritePassReceipts(receipts, write)
    local checked = lib._CheckPassReceipts(receipts)
    if checked == nil then return false end
    local ids = table.GetKeys(checked) --[[@as string[] ]]
    table.sort(ids)
    write(version, 8)
    write(#ids, 16)
    for _, id in ipairs(ids) do
        write(#id, 8)
        for cursor = 1, #id do write(string.byte(id, cursor), 8) end
    end
    return true
end

function lib._ReadPassReceipts(bits, read)
    if bits < 24 or bits > lib.PassReceiptUploadMaxBytes * 8 or bits % 8 ~= 0 then return nil end
    if read(8) ~= version then return nil end
    local count, left = read(16), bits / 8 - 3
    if count > lib.MaxPassReceipts or count > left then return nil end
    ---@type table<string, boolean>
    local receipts = {}
    for _ = 1, count do
        if left < 1 then return nil end
        local length = read(8)
        if length < 1 or length > lib.MaxGrantIdLength or length >= left then return nil end
        left = left - 1 - length
        ---@type string[]
        local bytes = {}
        for pos = 1, length do bytes[pos] = string.char(read(8)) end
        local id = table.concat(bytes)
        if not lib._IsPassReceipt(id) or receipts[id] then return nil end
        receipts[id] = true
    end
    return left == 0 and receipts or nil
end

function lib._ReadPassOffer(bits, uint, text)
    if bits <= 40 or bits > lib.PassOfferMaxBytes * 8 or bits % 8 ~= 0 then return nil end
    local nonce, claim = uint(32), text()
    if nonce == 0 or not lib._IsPassReceipt(claim) or bits ~= (5 + #claim) * 8 then return nil end
    return nonce, claim
end

function lib._PersistPassOffer(state, claim, write)
    if state.passReceiptsBlocked or not lib._IsPassReceipt(claim) then return false end
    local previous = state.passReceipts or {}
    if previous[claim] then return false end
    local retained = table.Copy(previous) --[[@as table<string, boolean>]]
    retained[claim] = true
    if lib._CheckPassReceipts(retained) == nil or not write(retained) then return false end
    state.passReceipts = retained
    return true
end
