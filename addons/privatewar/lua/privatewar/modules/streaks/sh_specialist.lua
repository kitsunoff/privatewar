local lib = assert(PW.Streaks)

lib._SpecialistNet = "pw_specialist_state"
lib._SpecialistIdMax = 64
lib._SpecialistTierCount = 3
-- High 22 bits identify the applied life; low 10 bits count changed views in that life.
-- Whole progress can change at most 900 times, plus the initial view and at most six tier changes.
lib._SpecialistRevisions = 1024
lib._SpecialistRevisionMod = 4294967296
lib._SpecialistStates = { [0] = "empty", [1] = "locked", [2] = "active", [3] = "withheld" }
lib._SpecialistStateCodes = { empty = 0, locked = 1, active = 2, withheld = 3 }

function lib._SpecialistCost(index, earn)
    return index * 3 * (earn == "score" and lib.ScorePerKill or 1)
end

function lib._SpecialistId(raw)
    if not isstring(raw) then return nil end
    local id = raw --[[@as string]]
    if #id <= lib._SpecialistIdMax and string.match(id, "^[a-z0-9_]+$") ~= nil then return id end
end
