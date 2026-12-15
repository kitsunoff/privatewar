-- Exact snapshots for the postmatch presentation; persistent XP and gain notifications are not involved.
local lib = PW.Progression --[[@as PW.ProgressionLib]]

---@param params PW.ProgressionParams
---@param state PW.ProgressionState
---@param class? string
---@return PW.PostmatchStart
local function capture(params, state, class)
    ---@type number, integer, integer, integer
    local xp, level, into, need
    if class == nil then
        xp = state.xp
        level, into, need = lib._PlayerLevel(params, xp, state.floor and state.floor.level)
    else
        xp = state.weapons[class] or 0
        level, into, need = lib._WeaponLevel(params, xp, class, state.floor and state.floor.weapons[class])
    end
    return { xp = xp, endpoint = { level = level, into = into, need = need }, earned = 0 }
end

---@param store PW.ProgressionStore
---@param ply Player
---@param record PW.ProgressionMatch
---@param xp number
---@param class? string
function lib._TrackPostmatchXP(store, ply, record, xp, class)
    if record.accountStart == nil and record.xp == 0 then
        record.accountStart = capture(lib._StoreParams(store), lib._StateOf(store, ply))
    end
    if class == nil then return end
    record.weaponStarts = record.weaponStarts or {}
    local start = record.weaponStarts[class]
    if start == nil then
        -- A retained record from before a reload has no trustworthy first snapshot for this class.
        if record.weapons[class] ~= nil then return end
        start = capture(lib._StoreParams(store), lib._StateOf(store, ply), class)
        record.weaponStarts[class] = start
    end
    start.earned = start.earned + xp
end

---@param store PW.ProgressionStore
---@param ply Player
---@param record PW.ProgressionMatch
---@return PW.ProgressionPostmatchTail
function lib._PostmatchProgress(store, ply, record)
    local params, state = lib._StoreParams(store), lib._StateOf(store, ply)
    ---@type PW.ProgressionPostmatchTail
    local tail = { seq = 0, weapons = {} }
    local start = record.accountStart
    if start ~= nil and state.xp - start.xp == record.xp then
        tail.account = { start = start.endpoint, finish = capture(params, state).endpoint }
    end
    for class, first in pairs(record.weaponStarts or {}) do
        local after = state.weapons[class] or 0
        if first.earned > 0 and after - first.xp == first.earned and #class <= lib.MaxClassLength and class ~= "" then
            tail.weapons[#tail.weapons + 1] = { class = class, xpBefore = first.xp, xpAfter = after,
                start = first.endpoint, finish = capture(params, state, class).endpoint }
        end
    end
    ---@param a PW.PostmatchWeaponTrack
    ---@param b PW.PostmatchWeaponTrack
    local function byGain(a, b)
        local ga, gb = a.xpAfter - a.xpBefore, b.xpAfter - b.xpBefore
        if ga ~= gb then return ga > gb end
        return a.class < b.class
    end
    table.sort(tail.weapons, byGain)
    for index = #tail.weapons, 33, -1 do tail.weapons[index] = nil end
    return tail
end
