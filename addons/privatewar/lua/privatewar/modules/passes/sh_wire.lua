-- The outer codec bounds every field before invoking the smaller challenge codecs.
local lib = assert(PW.Passes)
lib.MaxInstalledPasses = 16
local challenges = assert(PW.Challenges)
local idBits = 6 + lib.MaxPassId * 8
local weeksBits = 16 + challenges.UploadMaxBytes * 8
local rowBits = idBits + 25 + weeksBits
lib.MaxUploadPart = 2
lib.MaxUploadParts = math.ceil(lib.MaxInstalledPasses / lib.MaxUploadPart)
lib.UploadMaxBytes = math.ceil((5 + lib.MaxInstalledPasses * rowBits) / 8)
lib.UploadPartMaxBytes = math.ceil((16 + 5 + lib.MaxUploadPart * rowBits) / 8)
lib.StateMaxBytes = math.ceil((idBits + 34 + weeksBits + challenges._MaxStateBits) / 8)
lib.UploadName = "pw_passes_upload"
lib.ChoiceName = "pw_passes_choice"
lib.StateName = "pw_passes_state"

---@param id string
---@param write PW.ChallengeWireWriter
local function writeId(id, write)
    write(#id, 6)
    for i = 1, #id do write(string.byte(id, i), 8) end
end

---@param read PW.ChallengeWireReader
---@return string?
local function readId(read)
    local length = read(6)
    if length < 1 or length > lib.MaxPassId then return nil end
    ---@type string[]
    local parts = {}
    for i = 1, length do parts[i] = string.char(read(8)) end
    local id = table.concat(parts)
    return lib._ValidId(id) and id or nil
end

---@param bits integer
---@param pull PW.ChallengeWireReader
---@return PW.ChallengeWireReader, fun(): integer
local function bounded(bits, pull)
    local left = bits
    return function(width)
        left = left - width
        if left < 0 then return 0 end
        return pull(width)
    end, function() return left end
end

---@param rows PW.ChallengeFileWeeks
---@param write PW.ChallengeWireWriter
local function writeWeeks(rows, write)
    ---@type { value: integer, width: integer }[]
    local encoded = {}
    local bits = 0
    assert(PW.Challenges)._WriteWire("upload", rows, function(value, width)
        encoded[#encoded + 1] = { value = value, width = width }
        bits = bits + width
    end)
    write(bits, 16)
    for _, entry in ipairs(encoded) do write(entry.value, entry.width) end
end

function lib._WriteUpload(rows, write)
    local ids = table.GetKeys(rows) --[[@as string[] ]]
    if #ids > lib.MaxInstalledPasses then return false end
    table.sort(ids)
    for _, id in ipairs(ids) do if not lib._ValidId(id) then return false end end
    write(#ids, 5)
    for _, id in ipairs(ids) do
        local row = lib._CleanPassRow(rows[id])
        writeId(id, write)
        write(row.xp, 24)
        write(row.active == true and 1 or 0, 1)
        writeWeeks(row.weeks, write)
    end
    return true
end

function lib._ReadUpload(bits, pull)
    if bits < 5 or bits > lib.UploadMaxBytes * 8 then return nil end
    local read, left = bounded(bits, pull)
    local count = read(5)
    if count > lib.MaxInstalledPasses then return nil end
    ---@type table<string, PW.PassFileRow>
    local rows = {}
    for _ = 1, count do
        local id = readId(read)
        if id == nil or rows[id] ~= nil then return nil end
        local xp, active, chunk = read(24), read(1) == 1, read(16)
        if chunk > left() then return nil end
        local weeks = challenges._ReadWire("upload", chunk, read) --[[@as PW.ChallengeFileWeeks?]]
        if weeks == nil then return nil end
        rows[id] = { xp = xp, active = active, weeks = weeks }
    end
    return left() == 0 and rows or nil
end

function lib._StageUpload(batch, index, total, rows, now)
    if rows == nil or index < 1 or index > total or total > lib.MaxUploadParts then return nil end
    if batch ~= nil and now >= batch.untilTime then batch = nil end
    if batch == nil then
        if index ~= 1 then return nil end
        batch = { total = total, next = 1, untilTime = now + 30, rows = {} }
    end
    if index ~= batch.next or total ~= batch.total then return nil end
    local count = table.Count(rows)
    if count > lib.MaxUploadPart or (index < total and count ~= lib.MaxUploadPart)
        or (total > 1 and count == 0) then return nil end
    for id in pairs(rows) do if batch.rows[id] ~= nil then return nil end end
    for id, row in pairs(rows) do batch.rows[id] = row end
    if index == total then return batch, batch.rows end
    batch.next = index + 1
    return batch
end

function lib._WriteState(state, write)
    local ch = assert(PW.Challenges)
    writeId(state.id, write)
    write(state.xp, 24)
    write(state.owned and 1 or 0, 1)
    write(state.active and 1 or 0, 1)
    write(state.save and 1 or 0, 1)
    write(state.completed or 0, 7)
    writeWeeks(state.saved or {}, write)
    local track = state.track
    if track ~= nil and ch._StateBits(track) <= ch._MaxStateBits then ch._WriteWire("state", track, write) end
end

function lib._ReadState(bits, pull)
    if bits < 30 or bits > lib.StateMaxBytes * 8 then return nil end
    local read, left = bounded(bits, pull)
    local id = readId(read)
    if id == nil then return nil end
    local xp, owned, active = read(24), read(1) == 1, read(1) == 1
    local save, completed, chunk = read(1) == 1, read(7), read(16)
    if chunk > left() or completed > lib.MaxTiers then return nil end
    local ch = assert(PW.Challenges)
    local saved = ch._ReadWire("upload", chunk, read) --[[@as PW.ChallengeFileWeeks?]]
    if saved == nil then return nil end
    ---@type PW.ChallengeWireState?
    local track
    if left() > 0 then
        track = ch._ReadWire("state", left(), read) --[[@as PW.ChallengeWireState?]]
        if track == nil then return nil end
    end
    if left() ~= 0 then return nil end
    return { id = id, xp = xp, owned = owned, active = active, save = save, completed = completed, saved = saved,
        track = track }
end

function lib._ReadChoice(bits, pull)
    if bits < 6 or bits > 6 + lib.MaxPassId * 8 then return nil end
    local read, left = bounded(bits, pull)
    local id = readId(read)
    if left() ~= 0 then return nil end
    return id
end

lib._WriteChoice = writeId
