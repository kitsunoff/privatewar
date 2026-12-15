-- The owner snapshot is separate from class selection. Each list is a count followed by byte-length-prefixed IDs.
local lib = assert(PW.Loadout)
local maxPicks, maxId = 32, 128
lib._SpawnPerksChannel = "pw_loadout_spawn_perks"
lib._SpawnPerksMaxBytes = 2 * (1 + maxPicks * (1 + maxId))

---@param id string
---@return boolean
local function validId(id)
    return #id <= maxId and string.match(id, "^[a-z0-9_]+$") ~= nil
end

---@param ids string[]
---@param out string[]
---@param allowOmissions? boolean
---@return boolean
local function writeList(ids, out, allowOmissions)
    if not allowOmissions and #ids > maxPicks then return false end
    local header, count = #out + 1, 0
    out[header] = ""
    for _, id in ipairs(ids) do
        if validId(id) then
            out[#out + 1] = string.char(#id)
            out[#out + 1] = id
            count = count + 1
            if count == maxPicks then break end
        elseif not allowOmissions then
            return false
        end
    end
    out[header] = string.char(count)
    return true
end

---@param data string
---@param pos integer
---@return string[]?, integer
local function readList(data, pos)
    local count = string.byte(data, pos)
    if count == nil or count > maxPicks then return nil, pos end
    pos = pos + 1
    ---@type string[]
    local ids = {}
    for index = 1, count do
        local size = string.byte(data, pos)
        if size == nil or size > maxId or pos + size > #data then return nil, pos end
        local id = string.sub(data, pos + 1, pos + size)
        if not validId(id) then return nil, pos end
        ids[index], pos = id, pos + size + 1
    end
    return ids, pos
end

function lib._EncodeSpawnPerks(perks, wildcards, allowOmissions)
    local out = {}
    if not writeList(perks, out, allowOmissions) or not writeList(wildcards, out, allowOmissions) then return nil end
    return table.concat(out)
end

function lib._DecodeSpawnPerks(at, phaseSeq, data)
    if at ~= at or at < 0 or at >= math.huge or #data > lib._SpawnPerksMaxBytes then return nil end
    local perks, nextAt = readList(data, 1)
    if perks == nil then return nil end
    local wildcards, endAt = readList(data, nextAt)
    if wildcards == nil or endAt ~= #data + 1 then return nil end
    return { at = at, phaseSeq = phaseSeq, perks = perks, wildcards = wildcards }
end
