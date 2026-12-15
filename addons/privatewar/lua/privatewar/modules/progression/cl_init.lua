-- Progression, client (T-4.10; 06-progression.md d.5). The player's progression lives here, in
-- data/privatewar/progression.json ({ v, xp, weapons, floor, batch }, sh_storage.lua). On join the client uploads it
-- (pw_progression_upload, the top MaxWeapons weapons by XP); the server answers with the levels it computed
-- (pw_progression_levels, read by the client-side IsUnlocked), sends 10 s deltas (pw_progression_delta: applied with
-- the pure _ApplyDelta, a duplicate batch is ignored, the file is written after each applied delta) and the match
-- summary at POSTMATCH (pw_progression_summary: kept for MatchSummary, notified as PW_ProgressionSummary(summary)
-- and printed to the console; the postmatch screen is T-7.7). Rested XP (sh_rested.lua): the pool accrues when the
-- file is loaded (the time since the last applied delta), goes up with the upload, and every applied delta stamps the
-- time and drains the pool by what the server used. The summary gets the unlocks opened since the match started
-- (summary.unlocks, a diff of the open unlock keys; cl_pacing.lua snapshots them).

---A file-local class: methods of the global MODULE defined in two files are reported as duplicates.
---@class PW.ProgressionModuleClient : PW.Module
local module = MODULE --[[@as PW.ProgressionModuleClient]]

local lib = PW.Progression --[[@as PW.ProgressionLib]]
local unlocks = PW.Unlocks --[[@as PW.UnlocksLib]]

---@type PW.ProgressionLocal
local localState = rawget(lib, "_Local") or {}
rawset(lib, "_Local", localState)
include("privatewar/modules/progression/cl_entitlements.lua")
include("privatewar/modules/progression/cl_pacing.lua")
include("privatewar/modules/progression/sh_postmatch_wire.lua")
include("privatewar/modules/progression/cl_postmatch_unlocks.lua")

---@return PW.ProgressionFile
local function loadFile()
    if localState.file == nil then
        -- A file without a floor keeps its levels under the host's legacy curve as a floor (sh_storage.lua).
        local decoded = util.JSONToTable(file.Read(lib.FilePath, "DATA") or "") or {}
        local stored = lib._FileFromJson(decoded, lib._LegacyParams(function(id) return PW.Setting(id) end))
        stored.rested = lib._RestedAccrue(stored.rested, os.time())
        localState.file = stored
    end
    return localState.file --[[@as PW.ProgressionFile]]
end

---@param stored PW.ProgressionFile
local function saveFile(stored)
    file.CreateDir("privatewar")
    file.Write(lib.FilePath, util.TableToJSON(lib._FileToJson(stored), true))
end

function lib.GetLocalFile()
    return localState.file
end

function lib._LocalView()
    local levels = localState.levels
    local ply = LocalPlayer()
    if levels == nil then
        levels = {
            level = IsValid(ply) and lib.GetLevel(ply) or 1, weapons = {},
            unlockAll = PW.Setting("progression.unlockall") == true, maxAttachments = 5
        }
    end
    local owned = nil
    if lib._OwnedActive() then
        owned = function(key)
            local stored = localState.file
            return stored ~= nil and stored.owned ~= nil and stored.owned[key] == true
        end
    end
    local view = lib._ViewFromLevels(levels --[[@as PW.ProgressionLevels]], lib._RegistryLookup, owned, function(key)
        return unlocks._LocalFile().grants[key] ~= nil
    end)
    return unlocks._BindPolicy(view, ply)
end

function lib.GetCurrency()
    local stored = localState.file
    return stored ~= nil and stored.currency or 0
end

function lib.IsOwned(_, key)
    local stored = localState.file
    return stored ~= nil and stored.owned ~= nil and stored.owned[key] == true
end

function lib._LocalSummary()
    return localState.summary
end

local function upload()
    net.Start("pw_progression_upload")
    lib._EncodeState(lib._CheckState(loadFile(), lib.MaxWeapons), lib._NetWriter())
    net.SendToServer()
    unlocks._UploadLocal()
end

---@type PW.UnlockClientIO
local deltaIO = { writeUnlocks = unlocks._WriteLocal, writeProgression = saveFile, notify = PW.Notify }

net.Receive("pw_progression_delta", function()
    if not IsValid(module) then return end
    loadFile()
    unlocks._LocalFile()
    unlocks._LocalPassReceipts()
    local delta = lib._DecodeDelta(lib._NetReader())
    local stored = localState.file
    -- Playing now: the absence for the next accrual starts here (written with the delta).
    if stored ~= nil and stored.rested ~= nil then stored.rested.seen = os.time() end
    unlocks._ClientDelta(localState, delta, LocalPlayer(), deltaIO)
    lib._PacingDelta(lib._PacingRecorder --[[@as PW.PacingRecorder]], delta.weapons)
end)

net.Receive("pw_progression_levels", function()
    if not IsValid(module) then return end
    localState.levels = lib._DecodeLevels(lib._NetReader())
    -- Joined during a match: the unlocks of the summary count from the first levels the server sent.
    local open = lib._OpenUnlocks
    if localState.unlocksBefore == nil and open ~= nil then localState.unlocksBefore = open() end
end)

---@param summary PW.ProgressionSummary
local function printSummary(summary)
    print(string.format("[PW] match summary: +%d XP (rested bonus %d), level %d -> %d, %d weapon level up(s), "
        .. "%d medal kind(s), %d unlock(s)", summary.xp, summary.rested or 0, summary.levelBefore, summary.levelAfter,
        #summary.weapons, #summary.medals, #(summary.unlocks or {})))
end

net.Receive("pw_progression_summary", function(bits)
    if not IsValid(module) then return end
    local summary = lib._DecodePostmatchSummary(lib._NetReader(), bits)
    local tail = summary.postmatch
    if tail ~= nil and tail.seq < PW.Phase._GetSeq() then return end
    local open = lib._OpenUnlocks
    if open ~= nil then
        local after = open()
        summary.unlocks = lib._PacingDiff(localState.unlocksBefore or after, after)
        localState.unlocksBefore = after
    end
    lib._PostmatchUnlockFacts(summary)
    localState.summary = summary
    printSummary(summary)
    PW.Notify("PW_ProgressionSummary", summary)
end)

PW.HookFor(module, "InitPostEntity", function()
    upload()
end)
