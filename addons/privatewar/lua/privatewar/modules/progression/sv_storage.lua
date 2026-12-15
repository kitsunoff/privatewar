-- Progression storage, server (T-4.10; 06-progression.md d.5). The server stores nobody's progression between
-- sessions: the client uploads its file on join, the server sanity-checks it (forgery is accepted, sizes are bounded)
-- and from then on sends the owner only what changed. Included by init.lua.
--
--   1. Join upload (pw_progression_upload, client -> server, accepted once per connection): _CheckState, then
--      SetState; the levels go back to the client and the classes are re-checked.
--   2. Every gain joins the player's pending delta; every FlushInterval (10 s) and on every phase change the pending
--      deltas leave as pw_progression_delta with a batch id (a random session per connection, seq + 1), never empty.
--   3. pw_progression_levels (player level, weapon levels above 1, unlockall, the attachment cap) after the upload,
--      on every level change and on entering PREMATCH, so client-side IsUnlocked answers like the server.
--   4. A match record per player from PW_MatchStart: XP gained, level at the first gain, weapon levels at their
--      first gain, XP by source (score event id, claimed rewards, other) and the rested bonus (sh_rested.lua).
--      Medals come from PW.Medals.Get (T-4.11) when the medals module is loaded, else from the score events with
--      Medal = true counted here. At POSTMATCH the deltas are flushed and every player gets
--      pw_progression_summary.
--   5. A level change (player or weapon) calls the loadout's RefreshClasses, so the selected class is re-checked at
--      once (T-4.9 lane decision 4).

---A file-local class: methods of the global MODULE defined in two files are reported as duplicates.
---@class PW.ProgressionModuleStorage : PW.Module
local module = MODULE --[[@as PW.ProgressionModuleStorage]]

local lib = PW.Progression --[[@as PW.ProgressionLib]]

AddCSLuaFile("privatewar/modules/progression/sh_postmatch_wire.lua")
AddCSLuaFile("privatewar/modules/progression/cl_postmatch_unlocks.lua")
include("privatewar/modules/progression/sh_postmatch_wire.lua")
include("privatewar/modules/progression/sv_postmatch_progress.lua")

---@param store PW.ProgressionStore
---@param ply Player
---@param levelBefore? integer already resolved for a claim-bound gain
---@return PW.ProgressionMatch
local function matchOf(store, ply, levelBefore)
    local record = store.matches[ply]
    if record == nil then
        record = { xp = 0, levelBefore = levelBefore or lib._Level(store, ply), weapons = {}, medals = {},
            rested = 0, sources = {} }
        store.matches[ply] = record
    end
    return record
end

function lib._PendingOf(store, ply)
    local pending = store.pending[ply]
    if pending == nil then
        pending = { xp = 0, weapons = {}, earned = 0, spent = 0, owned = {},
            granted = {}, revoked = {}, claims = {}, rested = 0 }
        store.pending[ply] = pending
    end
    return pending
end

function lib._Track(store, ply, xp, weaponClass, levelBefore)
    local pending = lib._PendingOf(store, ply)
    local record = matchOf(store, ply, levelBefore)
    lib._TrackPostmatchXP(store, ply, record, xp, weaponClass)
    pending.xp = pending.xp + xp
    record.xp = record.xp + xp
    if weaponClass == nil then return end
    pending.weapons[weaponClass] = (pending.weapons[weaponClass] or 0) + xp
    if record.weapons[weaponClass] == nil then
        record.weapons[weaponClass] = lib._WeaponLevelOf(store, ply, weaponClass)
    end
end

function lib._TrackRested(store, ply, bonus, drain)
    if bonus <= 0 and drain <= 0 then return end
    local pending = lib._PendingOf(store, ply)
    local record = matchOf(store, ply)
    pending.xp = pending.xp + bonus
    pending.rested = (pending.rested or 0) + drain
    record.xp = record.xp + bonus
    record.rested = (record.rested or 0) + bonus
end

function lib._TrackSource(store, ply, source, xp)
    local record = matchOf(store, ply)
    record.sources = record.sources or {}
    local entry = record.sources[source]
    if entry == nil then
        entry = { id = source, count = 0, xp = 0 }
        record.sources[source] = entry
    end
    entry.count = entry.count + 1
    entry.xp = entry.xp + math.floor(xp)
end

function lib._CountMedal(store, ply, eventId)
    local medals = matchOf(store, ply).medals
    medals[eventId] = (medals[eventId] or 0) + 1
end

function lib._LevelsOf(store, ply)
    local view = lib._ViewOf(store, ply, lib._RegistryLookup)
    ---@type table<string, integer>
    local weapons = {}
    for class in pairs(lib._GetState(store, ply).weapons) do
        local level = view.weaponLevel(class)
        if level > 1 then weapons[class] = level end
    end
    return { level = view.level, weapons = weapons, unlockAll = view.unlockAll, maxAttachments = view.maxAttachments }
end

function lib._LevelsChanged(store, ply)
    store.sendLevels(ply, lib._LevelsOf(store, ply))
    store.refresh(ply)
end

-- Deltas -------------------------------------------------------------------------------------------------------------

function lib._Flush(store, ply)
    local pending = store.pending[ply]
    if pending == nil then return nil end
    store.pending[ply] = nil
    if pending.xp == 0 and next(pending.weapons) == nil and pending.earned == 0 and pending.spent == 0
        and (pending.rested or 0) == 0
        and next(pending.owned) == nil and next(pending.granted or {}) == nil
        and next(pending.revoked or {}) == nil and next(pending.claims or {}) == nil then return nil end
    local batch = store.batches[ply]
    if batch == nil then
        batch = { session = math.random(1, 2 ^ 31 - 1), seq = 0 }
        store.batches[ply] = batch
    end
    batch.seq = batch.seq + 1
    ---@type PW.ProgressionDelta
    local delta = { session = batch.session, seq = batch.seq, xp = pending.xp, weapons = pending.weapons,
        earned = pending.earned, spent = pending.spent, owned = pending.owned, rested = pending.rested or 0,
        granted = pending.granted, revoked = pending.revoked, claims = pending.claims }
    store.sendDelta(ply, delta)
    return delta
end

function lib._FlushAll(store)
    ---@type Player[]
    local players = {}
    for ply in pairs(store.pending) do players[#players + 1] = ply end
    for _, ply in ipairs(players) do lib._Flush(store, ply) end
end

function lib._Tick(store, now)
    if store.nextFlush == nil then
        store.nextFlush = now + lib.FlushInterval
        return
    end
    if now < store.nextFlush then return end
    store.nextFlush = now + lib.FlushInterval
    lib._FlushAll(store)
end

-- Upload, match, summary ---------------------------------------------------------------------------------------------

function lib._OnUpload(store, ply, raw)
    if store.uploaded[ply] then return false end
    store.uploaded[ply] = true
    lib._SetState(store, ply, lib._CheckState(raw, lib.MaxWeapons))
    lib._LevelsChanged(store, ply)
    return true
end

function lib._BeginMatch(store)
    for ply in pairs(store.matches) do store.matches[ply] = nil end
end

---Sources of a match record, largest XP first (then by id); extras beyond MaxSources fold into SourceOther.
---@param sources table<string, PW.ProgressionSource>
---@return PW.ProgressionSource[]
local function sourceList(sources)
    ---@type PW.ProgressionSource[]
    local list = {}
    for _, entry in pairs(sources) do list[#list + 1] = { id = entry.id, count = entry.count, xp = entry.xp } end
    table.sort(list, function(a, b)
        if a.xp ~= b.xp then return a.xp > b.xp end
        return a.id < b.id
    end)
    if #list <= lib.MaxSources then return list end
    local other = { id = lib.SourceOther, count = 0, xp = 0 }
    for index = #list, lib.MaxSources, -1 do
        other.count, other.xp = other.count + list[index].count, other.xp + list[index].xp
        list[index] = nil
    end
    list[lib.MaxSources] = other
    return list
end

---@param tbl table<string, any>
---@return string[]
local function sortedKeys(tbl)
    ---@type string[]
    local keys = {}
    for key in pairs(tbl) do keys[#keys + 1] = key end
    table.sort(keys)
    return keys
end

function lib._Summary(store, ply)
    local level = lib._Level(store, ply)
    ---@type PW.ProgressionSummary
    local summary = { xp = 0, levelBefore = level, levelAfter = level, weapons = {}, medals = {},
        mode = store.modeOf ~= nil and store.modeOf() or "", rested = 0, sources = {} }
    local record = store.matches[ply]
    -- The medals module (T-4.11) is the source when present; otherwise the Medal events this module counted.
    local medals = store.medalsOf(ply) or (record ~= nil and record.medals or {})
    for _, id in ipairs(sortedKeys(medals)) do
        summary.medals[#summary.medals + 1] = { id = id, count = medals[id] }
    end
    if record == nil then return summary end
    summary.postmatch = lib._PostmatchProgress(store, ply, record)
    summary.xp, summary.levelBefore = record.xp, record.levelBefore
    summary.rested, summary.sources = record.rested or 0, sourceList(record.sources or {})
    for _, class in ipairs(sortedKeys(record.weapons)) do
        local before, after = record.weapons[class], lib._WeaponLevelOf(store, ply, class)
        if after > before then
            summary.weapons[#summary.weapons + 1] = { class = class, before = before, after = after }
        end
    end
    return summary
end

function lib._OnPostmatch(store)
    lib._FlushAll(store)
    ---@type table<Player, boolean>
    local players = {}
    for ply in pairs(store.matches) do players[ply] = true end
    for ply in pairs(store.uploaded) do players[ply] = true end
    for ply in pairs(players) do
        if IsValid(ply) then store.sendSummary(ply, lib._Summary(store, ply)) end
    end
end

-- Engine edges -------------------------------------------------------------------------------------------------------

local netDelta, netLevels, netSummary = "pw_progression_delta", "pw_progression_levels", "pw_progression_summary"
util.AddNetworkString(netDelta)
util.AddNetworkString(netLevels)
util.AddNetworkString(netSummary)

---@generic T
---@param name string
---@param encode fun(data: T, writer: PW.ProgressionWriter)
---@return fun(ply: Player, data: T)
local function sender(name, encode)
    return function(ply, data)
        if not IsValid(ply) then return end
        net.Start(name)
        encode(data, lib._NetWriter())
        net.Send(ply)
    end
end

---@param ply Player
local function refreshClasses(ply)
    local loadout = rawget(PW, "Loadout") --[[@as PW.LoadoutLib?]]
    if loadout == nil or not isfunction(loadout.RefreshClasses) or rawget(PW, "_LoadoutClasses") == nil then return end
    if IsValid(ply) then loadout.RefreshClasses(ply) end
end

---@param summary PW.ProgressionSummary
---@param writer PW.ProgressionWriter
local function encodePostmatch(summary, writer)
    lib._EncodeSummary(summary, writer)
    local tail = summary.postmatch or { seq = 0, weapons = {} }
    tail.seq = PW.Phase._GetSeq()
    local account = tail.account
    if account ~= nil
        and (account.start.level ~= summary.levelBefore or account.finish.level ~= summary.levelAfter) then
        tail.account = nil
    end
    lib._EncodePostmatchTail(writer, tail)
end

function lib._LiveEdges()
    return {
        sendDelta = sender(netDelta, lib._EncodeDelta),
        sendLevels = sender(netLevels, lib._EncodeLevels),
        sendSummary = sender(netSummary, encodePostmatch),
        sendPassReceipt = assert(PW.Unlocks)._SendPassReceipt,
        canPayPassTier = function(ply, claim)
            local passes = PW.Passes
            return passes ~= nil and passes._CanPayTier ~= nil and passes._CanPayTier(ply, claim)
        end,
        refresh = refreshClasses
    }
end

PW.Net.Receive("pw_progression_upload", { who = "any", rate = 0.5, maxLen = lib.UploadMaxBytes, owner = module },
    function(ply) lib._OnUpload(PW._Progression, ply, lib._DecodeState(lib._NetReader())) end)

-- Hooks --------------------------------------------------------------------------------------------------------------

function module:PW_MatchStart()
    lib._BeginMatch(PW._Progression)
end

---@param phase PW.PhaseName
function module:PW_PhaseChange(phase)
    local store = PW._Progression --[[@as PW.ProgressionStore]]
    if phase == "POSTMATCH" then
        lib._OnPostmatch(store)
        return
    end
    lib._FlushAll(store)
    if phase ~= "PREMATCH" then return end
    -- The match settings snapshot (unlockall, loadout.maxattachments) is taken on entering PREMATCH: the levels go
    -- out again one frame later, while the module is still enabled.
    timer.Simple(0, function()
        if not IsValid(module) then return end
        for ply in pairs(store.uploaded) do
            if IsValid(ply) then store.sendLevels(ply, lib._LevelsOf(store, ply)) end
        end
    end)
end

PW.HookFor(module, "Tick", function()
    lib._Tick(PW._Progression, CurTime())
end)
