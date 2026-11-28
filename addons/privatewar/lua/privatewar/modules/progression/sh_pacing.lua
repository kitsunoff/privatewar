-- Progression, local pacing log (06-progression.md d.4 "Measurement first"; record
-- changes/planned/progression-rebalance.md step 1, Q4 and Q5). One JSON file on the player's machine,
-- data/privatewar/pacing.json, with a record per match (XP of the account and per weapon, the rested bonus included in
-- that XP, levels before and after, unlocks gained, length, mode, map, result) and per session (matches, XP, unlocks,
-- the quit point). It is written only by the client, only in dev builds (the privatewar-dev addon is installed) or
-- with the client setting progression.pacinglog, and it is never sent anywhere: the recorder has no network edge.
--
-- Pure record building and the recorder over injected edges (PW.PacingIO) live here so the server-side test runner
-- covers them; cl_pacing.lua is the thin client glue (hooks, file, engine facts).
--
-- Sessions: GMod restarts the client Lua on every map change, so a new map continues the last session when it was
-- updated at most PacingSessionGap seconds ago. The quit point is the phase and map of the last update of a session
-- that nothing continued; ended = false means the game stopped without a shutdown (crash or kill).

local lib = PW.Progression --[[@as PW.ProgressionLib]]

lib.PacingPath = "privatewar/pacing.json"
lib.PacingVersion = 1
lib.PacingMaxMatches = 200
lib.PacingMaxSessions = 100
lib.PacingMaxWeapons = 16
lib.PacingMaxUnlocks = 64
lib.PacingSessionGap = 600
lib.PacingDevMarker = "privatewar_dev/profile_stats.lua"

function lib._PacingEnabled(facts)
    return facts.dev == true or facts.optIn == true
end

function lib._IsDevBuild(exists)
    return exists(lib.PacingDevMarker, "LUA") == true
end

function lib._PacingResult(f)
    if f.draw then return "draw" end
    if f.winner <= 0 then return "none" end
    if f.teams > 0 then
        if f.ownTeam < 1 or f.ownTeam > f.teams then return "none" end
        return f.winner == f.ownTeam and "win" or "loss"
    end
    return f.winner == f.ownId and "win" or "loss"
end

function lib._PacingDiff(before, after)
    ---@type string[]
    local gained = {}
    for key in pairs(after) do
        if not before[key] then gained[#gained + 1] = key end
    end
    table.sort(gained)
    return gained
end

---@param value any
---@return integer
local function count(value)
    if not isnumber(value) or value ~= value or value < 0 or value == math.huge then return 0 end
    return math.floor(value --[[@as number]])
end

---Weapons of a match: every weapon with XP or a level-up, by XP (highest first, then class), capped.
---@param facts PW.PacingMatchFacts
---@return PW.PacingWeapon[]
local function weaponsOf(facts)
    ---@type table<string, PW.PacingWeapon>
    local byClass = {}
    for class, xp in pairs(facts.weaponXp or {}) do
        local level = facts.weaponLevel(class)
        byClass[class] = { class = class, xp = count(xp), before = level, after = level }
    end
    for _, gain in ipairs(facts.summary.weapons or {}) do
        local entry = byClass[gain.class] or { class = gain.class, xp = 0, before = gain.before, after = gain.after }
        entry.before, entry.after = gain.before, gain.after
        byClass[gain.class] = entry
    end
    ---@type PW.PacingWeapon[]
    local list = {}
    for _, entry in pairs(byClass) do list[#list + 1] = entry end
    table.sort(list, function(a, b)
        if a.xp ~= b.xp then return a.xp > b.xp end
        return a.class < b.class
    end)
    for index = #list, lib.PacingMaxWeapons + 1, -1 do list[index] = nil end
    return list
end

function lib._PacingMatch(facts)
    local summary = facts.summary
    local gained = lib._PacingDiff(facts.unlocksBefore or facts.unlocksAfter, facts.unlocksAfter)
    local total = #gained
    for index = total, lib.PacingMaxUnlocks + 1, -1 do gained[index] = nil end
    return {
        at = count(facts.now), session = count(facts.session), seconds = count(math.floor((facts.seconds or 0) + 0.5)),
        mode = facts.mode or "", map = facts.map or "", result = facts.result or "none", xp = count(summary.xp),
        rested = count(summary.rested),
        levelBefore = count(summary.levelBefore), levelAfter = count(summary.levelAfter), weapons = weaponsOf(facts),
        unlocks = gained, unlockCount = total
    }
end

function lib._PacingSession(now, map, level)
    return { id = now, started = now, updated = now, ended = false, matches = 0, xp = 0, unlocks = 0,
        levelStart = level, level = level, phase = "", map = map, inMatch = false }
end

function lib._PacingAppend(list, entry, cap)
    list[#list + 1] = entry
    local extra = #list - cap
    if extra <= 0 then return end
    for index = 1, #list - extra do list[index] = list[index + extra] end
    for index = #list, #list - extra + 1, -1 do list[index] = nil end
end

---@param raw any
---@param cap integer
---@return table[]
local function tableList(raw, cap)
    ---@type table[]
    local out = {}
    if not istable(raw) then return out end
    for _, entry in ipairs(raw --[[@as any[] ]]) do
        if istable(entry) then lib._PacingAppend(out, entry --[[@as table]], cap) end
    end
    return out
end

function lib._PacingCheck(raw)
    local data = istable(raw) and raw --[[@as table<string, any>]] or {}
    return { v = lib.PacingVersion, sessions = tableList(data.sessions, lib.PacingMaxSessions),
        matches = tableList(data.matches, lib.PacingMaxMatches) }
end

-- Recorder ------------------------------------------------------------------------------------------------------------

function lib._PacingNew(io)
    return { io = io, weaponXp = {} }
end

---@param rec PW.PacingRecorder
---@return PW.PacingLog
local function loaded(rec)
    if rec.log == nil then
        local text = rec.io.read()
        rec.log = lib._PacingCheck(isstring(text) and rec.io.decode(text --[[@as string]]) or nil)
    end
    return rec.log --[[@as PW.PacingLog]]
end

---@param rec PW.PacingRecorder
local function save(rec)
    rec.io.write(rec.io.encode(loaded(rec)))
end

function lib._PacingBegin(rec, map, level)
    if not rec.io.enabled() then return false end
    local log, now = loaded(rec), rec.io.now()
    local last = log.sessions[#log.sessions] --[[@as PW.PacingSession?]]
    if last ~= nil and isnumber(last.updated) and now - last.updated <= lib.PacingSessionGap then
        last.ended, last.updated, last.map = false, now, map
        rec.session = last
    else
        rec.session = lib._PacingSession(now, map, level)
        lib._PacingAppend(log.sessions, rec.session, lib.PacingMaxSessions)
    end
    save(rec)
    return true
end

function lib._PacingPhase(rec, facts)
    local session = rec.session
    if session == nil or not rec.io.enabled() then return false end
    session.phase, session.map, session.level = facts.phase, facts.map, facts.level
    session.inMatch = facts.phase == "PREMATCH" or facts.phase == "LIVE"
    session.updated = rec.io.now()
    if facts.phase == "LIVE" then
        rec.liveSince, rec.weaponXp = rec.io.clock(), {}
        rec.unlocksBefore = facts.unlocked ~= nil and facts.unlocked() or nil
    end
    save(rec)
    return true
end

function lib._PacingDelta(rec, weapons)
    if rec.session == nil then return end
    for class, xp in pairs(weapons) do rec.weaponXp[class] = (rec.weaponXp[class] or 0) + count(xp) end
end

function lib._PacingSummary(rec, facts)
    if not rec.io.enabled() then return nil end
    if rec.session == nil then lib._PacingBegin(rec, facts.map, facts.summary.levelBefore) end
    local session = rec.session --[[@as PW.PacingSession]]
    facts.session, facts.now = session.id, rec.io.now()
    facts.seconds = rec.liveSince ~= nil and rec.io.clock() - rec.liveSince or 0
    facts.weaponXp, facts.unlocksBefore = rec.weaponXp, rec.unlocksBefore
    local record = lib._PacingMatch(facts)
    lib._PacingAppend(loaded(rec).matches, record, lib.PacingMaxMatches)
    session.matches, session.xp = session.matches + 1, session.xp + record.xp
    session.unlocks, session.level = session.unlocks + record.unlockCount, record.levelAfter
    session.updated, session.inMatch = facts.now, false
    rec.liveSince, rec.weaponXp, rec.unlocksBefore = nil, {}, nil
    save(rec)
    return record
end

function lib._PacingEnd(rec)
    local session = rec.session
    if session == nil or not rec.io.enabled() then return false end
    session.ended, session.updated = true, rec.io.now()
    save(rec)
    return true
end
