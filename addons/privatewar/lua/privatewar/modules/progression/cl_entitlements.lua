-- Client storage and upload of earned entitlements, separate from purchases and progression.
local lib = PW.Unlocks --[[@as PW.UnlocksLib]]
local progression = PW.Progression --[[@as PW.ProgressionLib]]
local state = rawget(progression, "_Local") --[[@as PW.ProgressionLocal]]
local module = MODULE
local upload = "pw_unlocks_upload"
local receiptUpload = "pw_unlocks_pass_receipts_upload"

function lib._LocalFile()
    if state.unlocks == nil then
        local text = file.Read(lib.FilePath, "DATA")
        state.unlocks = lib._FileFromJson(text ~= nil and util.JSONToTable(text, false, true) or nil)
    end
    return state.unlocks --[[@as PW.UnlocksFile]]
end

function lib._WriteLocal(stored)
    file.CreateDir("privatewar")
    file.Write(lib.FilePath, util.TableToJSON(lib._FileToJson(stored), true))
end

function lib._LocalPassReceipts()
    if state.passReceiptsBlocked then return nil end
    if state.passReceipts ~= nil then return state.passReceipts end
    local path = lib.PassReceiptFilePath
    if not file.Exists(path, "DATA") then
        state.passReceipts = {}
    elseif file.Size(path, "DATA") <= 98304 then
        local text = file.Read(path, "DATA")
        state.passReceipts = lib._PassReceiptsFromFile(text ~= nil and util.JSONToTable(text, false, true) or nil)
    end
    if state.passReceipts == nil then
        state.passReceiptsBlocked = true
        print("[PW] pass receipts: invalid or unsupported local file; tier rewards disabled")
    end
    return state.passReceipts
end

function lib._WritePassReceiptsFile(receipts)
    if state.passReceiptsBlocked then return false end
    local path = lib.PassReceiptFilePath
    local json = util.TableToJSON(lib._PassReceiptsToFile(receipts))
    file.CreateDir("privatewar")
    -- Confirm the GMod data file can be read back unchanged, not just that serialization succeeded.
    if not file.Write(path, json) or file.Read(path, "DATA") ~= json then
        state.passReceiptsBlocked = true
        print("[PW] pass receipts: save could not be verified; tier rewards disabled")
        return false
    end
    return true
end

net.Receive(lib.PassOfferMessage, function(bits)
    if not module:IsValid() or util.NetworkStringToID(lib.PassAckMessage) == 0 then return end
    local nonce, claim = lib._ReadPassOffer(bits, net.ReadUInt, net.ReadString)
    if nonce == nil or claim == nil or lib._LocalPassReceipts() == nil then return end
    if not lib._PersistPassOffer(state, claim, lib._WritePassReceiptsFile) then return end
    net.Start(lib.PassAckMessage)
    net.WriteUInt(nonce, 32)
    net.WriteString(claim)
    net.SendToServer()
end)

local function uploadPassReceipts()
    if util.NetworkStringToID(receiptUpload) == 0 then return end
    local receipts = lib._LocalPassReceipts()
    if receipts == nil then return end
    local ids = table.GetKeys(receipts) --[[@as string[] ]]
    table.sort(ids)
    local total = math.max(1, math.ceil(#ids / lib.MaxPassReceiptPart))
    local index = 0
    local function sendPart()
        index = index + 1
        ---@type table<string, boolean>
        local part = {}
        for i = (index - 1) * lib.MaxPassReceiptPart + 1, math.min(#ids, index * lib.MaxPassReceiptPart) do
            part[ids[i]] = true
        end
        net.Start(receiptUpload)
        net.WriteUInt(index, 8)
        net.WriteUInt(total, 8)
        if lib._WritePassReceipts(part, net.WriteUInt) then net.SendToServer() end
        if index < total then timer.Simple(1, sendPart) end
    end
    -- Do not add these payloads to the legacy progression/unlock join messages.
    timer.Simple(1, sendPart)
end

function lib._UploadLocal()
    if util.NetworkStringToID(upload) == 0 then return end
    net.Start(upload)
    lib._EncodeUpload(lib._LocalFile(), progression._NetWriter())
    net.SendToServer()
    uploadPassReceipts()
end

function lib.HasClaim(_, grant)
    local receipts = lib._IsPassReceipt(grant) and lib._LocalPassReceipts() or nil
    return (receipts ~= nil and receipts[grant] == true) or lib._HasClaim(lib._LocalFile().claims, grant)
end
