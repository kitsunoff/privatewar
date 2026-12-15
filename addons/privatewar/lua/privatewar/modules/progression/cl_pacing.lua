-- Progression, the local pacing log, client glue (sh_pacing.lua holds the rules and the recorder). Engine edges only:
-- the data file, the enable check (dev build or the client setting progression.pacinglog), the facts of the match
-- (map, result from the match rules globals, weapon levels, the open unlocks) and the hooks. Nothing is sent: the log
-- stays in data/privatewar/pacing.json. Included by cl_init.lua; the delta receiver there calls lib._PacingDelta.

---A file-local class: methods of the global MODULE defined in two files are reported as duplicates.
---@class PW.ProgressionModulePacing : PW.Module
local module = MODULE --[[@as PW.ProgressionModulePacing]]

local lib = PW.Progression --[[@as PW.ProgressionLib]]

-- Kinds whose open entries are snapshotted at LIVE and compared at the summary ("attachments" covers curated options).
local snapshotKinds = { "weapons", "attachments", "perks", "streaks", "equipment", "wildcards" }

---@return boolean
local function enabled()
    return lib._PacingEnabled({ dev = lib._IsDevBuild(file.Exists), optIn = PW.Setting("progression.pacinglog") })
end

---@type PW.PacingIO
local edges = {
    enabled = enabled,
    read = function() return file.Read(lib.PacingPath, "DATA") end,
    write = function(text)
        file.CreateDir("privatewar")
        file.Write(lib.PacingPath, text)
    end,
    now = function() return os.time() end,
    clock = RealTime,
    encode = function(log) return util.TableToJSON(log, true) or "" end,
    decode = function(text) return util.JSONToTable(text) end
}

local recorder = rawget(lib, "_PacingRecorder") --[[@as PW.PacingRecorder?]]
if recorder == nil then
    recorder = lib._PacingNew(edges)
    rawset(lib, "_PacingRecorder", recorder)
end
recorder.io = edges

---Unlock keys open now for the local player (also the summary's unlock diff, cl_init.lua).
---@return table<string, boolean>
local function openUnlocks()
    ---@type table<string, boolean>
    local set = {}
    local unlocks = rawget(PW, "Unlocks") --[[@as PW.UnlocksLib?]]
    local me = LocalPlayer()
    if unlocks == nil or not IsValid(me) then return set end
    for _, kind in ipairs(snapshotKinds) do
        if kind == "attachments" or PW.Registries[kind] ~= nil then
            for _, id in ipairs(unlocks.ListUnlocked(me, kind)) do set[kind .. ":" .. id] = true end
        end
    end
    return set
end

lib._OpenUnlocks = openUnlocks

---@return string
local function resultOf()
    local rules = rawget(PW, "MatchRules") --[[@as PW.MatchRulesLib?]]
    local me = LocalPlayer()
    if rules == nil or not IsValid(me) then return "none" end
    return lib._PacingResult({
        draw = GetGlobal2Bool(rules._ResultDrawKey, false), winner = GetGlobal2Int(rules._ResultWinnerKey, 0),
        teams = GetGlobal2Int(rules._ResultTeamsKey, 0), ownTeam = me:Team(), ownId = me:UserID()
    })
end

---@return integer
local function levelNow()
    local me = LocalPlayer()
    return IsValid(me) and lib.GetLevel(me) or 1
end

PW.HookFor(module, "InitPostEntity", function()
    lib._PacingBegin(recorder, game.GetMap(), levelNow())
end)

---@param phase string
function module:PW_PhaseChanged(phase)
    -- The summary's unlocks count from the start of the match (before any gain).
    local localState = rawget(lib, "_Local") --[[@as PW.ProgressionLocal?]]
    if phase == "PREMATCH" and localState ~= nil then localState.unlocksBefore = openUnlocks() end
    lib._PacingPhase(recorder, { phase = phase, map = game.GetMap(), level = levelNow(), unlocked = openUnlocks })
    -- The sequence gets its own baseline without replacing this module's phase subscription.
    if phase == "PREMATCH" then lib._BeginPostmatchUnlocks() end
end

---@param summary PW.ProgressionSummary
function module:PW_ProgressionSummary(summary)
    lib._PacingSummary(recorder, {
        summary = summary, mode = summary.mode or "", map = game.GetMap(), result = resultOf(),
        weaponLevel = function(class) return lib.GetWeaponLevel(LocalPlayer(), class) end,
        unlocksAfter = openUnlocks()
    })
end

PW.HookFor(module, "ShutDown", function()
    lib._PacingEnd(recorder)
end)
