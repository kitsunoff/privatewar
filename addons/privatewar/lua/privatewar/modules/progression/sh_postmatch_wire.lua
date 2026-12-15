-- Versioned tail of the owner-only match summary. The legacy codec stays byte-for-byte unchanged.
local lib = PW.Progression --[[@as PW.ProgressionLib]]
local version, maxWeapons, maxLevel, maxUInt = 1, 32, 1000, 2 ^ 32 - 1
local maxBits = (7 + 20 + maxWeapons * (1 + 64 + 8 + 20)) * 8

---@param raw PW.PostmatchEndpoint
---@return boolean
local function valid(raw)
    return (lib._CheckXP(raw.level, maxLevel) or 0) > 0 and lib._CheckXP(raw.into, maxUInt) ~= nil
        and lib._CheckXP(raw.need, maxUInt) ~= nil and (raw.need == 0 and raw.into == 0 or raw.into < raw.need)
end

---@param track PW.PostmatchTrack
---@return boolean
local function validTrack(track)
    local a, b = track.start, track.finish
    return valid(a) and valid(b) and b.level >= a.level
        and (b.level > a.level or (b.need == a.need and b.into >= a.into))
end

---@param writer PW.ProgressionWriter
---@param track PW.PostmatchTrack
local function writeTrack(writer, track)
    for _, point in ipairs({ track.start, track.finish }) do
        writer.uint(point.level, 16)
        writer.uint(point.into, 32)
        writer.uint(point.need, 32)
    end
end

---@param entry PW.PostmatchWeaponTrack
---@return boolean
local function validWeapon(entry)
    return #entry.class > 0 and #entry.class <= lib.MaxClassLength and not string.find(entry.class, "%z")
        and lib._CheckXP(entry.xpBefore, maxUInt) ~= nil and lib._CheckXP(entry.xpAfter, maxUInt) ~= nil
        and entry.xpAfter > entry.xpBefore and validTrack(entry)
end

function lib._EncodePostmatchTail(writer, tail)
    local seq = lib._CheckXP(tail.seq, maxUInt)
    if seq == nil or seq == 0 then return end
    local account = tail.account
    if account ~= nil and not validTrack(account) then account = nil end
    ---@type PW.PostmatchWeaponTrack[]
    local weapons = {}
    for index = 1, math.min(#tail.weapons, maxWeapons) do
        local entry = tail.weapons[index]
        if validWeapon(entry) then weapons[#weapons + 1] = entry end
    end
    writer.uint(version, 8)
    writer.uint(seq, 32)
    writer.uint(account ~= nil and 1 or 0, 8)
    if account ~= nil then writeTrack(writer, account) end
    writer.uint(#weapons, 8)
    for _, entry in ipairs(weapons) do
        writer.uint(#entry.class, 8)
        for i = 1, #entry.class do writer.uint(string.byte(entry.class, i), 8) end
        writer.uint(entry.xpBefore, 32)
        writer.uint(entry.xpAfter, 32)
        writeTrack(writer, entry)
    end
end

---@param reader PW.ProgressionReader
---@return PW.PostmatchEndpoint
local function readEndpoint(reader)
    return { level = reader.uint(16), into = reader.uint(32), need = reader.uint(32) }
end

---@param reader PW.ProgressionReader
---@return PW.PostmatchWeaponTrack
local function readWeapon(reader)
    local length = reader.uint(8)
    assert(length > 0 and length <= lib.MaxClassLength, "invalid class length")
    ---@type string[]
    local bytes = {}
    for index = 1, length do bytes[index] = string.char(reader.uint(8)) end
    return { class = table.concat(bytes), xpBefore = reader.uint(32), xpAfter = reader.uint(32),
        start = readEndpoint(reader), finish = readEndpoint(reader) }
end

---@param reader PW.ProgressionReader
---@param summary PW.ProgressionSummary
---@return PW.ProgressionPostmatchTail?
local function readTail(reader, summary)
    if reader.uint(8) ~= version then return nil end
    local seq = reader.uint(32)
    local flags = reader.uint(8)
    if seq <= 0 or flags > 1 then return nil end
    ---@type PW.PostmatchTrack?
    local account
    if flags == 1 then
        account = { start = readEndpoint(reader), finish = readEndpoint(reader) }
        if not validTrack(account) or account.start.level ~= summary.levelBefore
            or account.finish.level ~= summary.levelAfter then return nil end
    end
    local count = reader.uint(8)
    if count > maxWeapons then return nil end
    ---@type table<string, boolean>
    local seen = {}
    ---@type PW.ProgressionPostmatchTail
    local tail = { seq = seq, account = account, weapons = {} }
    for index = 1, count do
        local entry = readWeapon(reader)
        if not validWeapon(entry) or seen[entry.class] then return nil end
        seen[entry.class], tail.weapons[index] = true, entry
    end
    return tail
end

function lib._DecodePostmatchSummary(reader, bits)
    -- net.Receive supplies the exact payload length (not net.BytesLeft's extra internal bits).
    -- Count legacy field widths while the original decoder consumes them; all prefix strings include a NUL.
    ---@type PW.ProgressionReader
    local counted = {
        uint = function(width)
            bits = bits - width
            return reader.uint(width)
        end,
        string = function()
            local value = reader.string()
            bits = bits - (#value + 1) * 8
            return value
        end,
        bool = reader.bool
    }
    local summary = lib._DecodeSummary(counted)
    if bits < 56 or bits > maxBits or bits % 8 ~= 0 then return summary end
    local uint = counted.uint
    counted.uint = function(width)
        assert(bits >= width, "short summary tail")
        return uint(width)
    end
    local ok, tail = pcall(readTail, counted, summary)
    if ok and bits == 0 then summary.postmatch = tail end
    return summary
end
