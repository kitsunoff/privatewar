-- Progression rebalance step 1: the local pacing log (changes/planned/progression-rebalance.md Q4, Q5 and "Step plan"
-- 1; 06-progression.md d.4 "Measurement first"). Pure cases over plain facts and the recorder over injected edges
-- (enable check, file, clocks): record building (match length, XP, unlocks), rotation caps, dev/opt-in gating with a
-- stubbed detection, sessions and the quit point, no network send, and the mode carried by the match summary.

---Fails the case when a value is nil; returns it narrowed for the type checker.
---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.ProgressionLib
local function lib()
    return must(PW.Progression)
end

---@class PW.PacingTestRig
---@field rec PW.PacingRecorder
---@field file { text: string? }
---@field writes integer
---@field state { enabled: boolean, now: integer, clock: number }

---@param enabled? boolean
---@param text? string initial file
---@return PW.PacingTestRig
local function rig(enabled, text)
    local rigged = { file = { text = text }, writes = 0, state = { enabled = enabled ~= false, now = 1000, clock = 0 } }
    ---@type PW.PacingIO
    local io = {
        enabled = function() return rigged.state.enabled end,
        read = function() return rigged.file.text end,
        write = function(value)
            rigged.file.text = value
            rigged.writes = rigged.writes + 1
        end,
        now = function() return rigged.state.now end,
        clock = function() return rigged.state.clock end,
        encode = function(log) return util.TableToJSON(log) end,
        decode = function(value) return util.JSONToTable(value) end
    }
    rigged.rec = lib()._PacingNew(io)
    return rigged --[[@as PW.PacingTestRig]]
end

---@param r PW.PacingTestRig
---@return PW.PacingLog
local function stored(r)
    return lib()._PacingCheck(util.JSONToTable(must(r.file.text)))
end

---@param xp integer
---@param before integer
---@param after integer
---@param weapons? PW.ProgressionWeaponGain[]
---@return PW.ProgressionSummary
local function summary(xp, before, after, weapons)
    return { xp = xp, levelBefore = before, levelAfter = after, weapons = weapons or {}, medals = {}, mode = "tdm" }
end

---@param keys string[]
---@return table<string, boolean>
local function set(keys)
    ---@type table<string, boolean>
    local out = {}
    for _, key in ipairs(keys) do out[key] = true end
    return out
end

---@param r PW.PacingTestRig
---@param after string[]
---@return PW.PacingMatch?
local function finish(r, after)
    return lib()._PacingSummary(r.rec, { summary = summary(5000, 3, 4, { { class = "w_a", before = 2, after = 3 } }),
        mode = "tdm", map = "pw_test", result = "win", weaponLevel = function() return 3 end,
        unlocksAfter = set(after) })
end

return {
    groupName = "PW progression pacing log",
    cases = {
        {
            name = "Record: match length, XP of the account and per weapon, levels and the unlocks gained",
            func = function()
                local function weaponLevel(class) return class == "w_a" and 4 or 2 end
                local record = lib()._PacingMatch({
                    summary = summary(4200, 6, 7, { { class = "w_b", before = 1, after = 2 } }),
                    session = 77, now = 5000, seconds = 598.6, mode = "dom", map = "gm_flatgrass", result = "loss",
                    weaponXp = { w_a = 300, w_b = 900 }, weaponLevel = weaponLevel, unlocksBefore = set({ "perks:a" }),
                    unlocksAfter = set({ "perks:a", "weapons:x", "attachments:w:o" })
                })
                expect(record.seconds).to.equal(599)
                expect(record.xp).to.equal(4200)
                expect(record.levelBefore).to.equal(6)
                expect(record.levelAfter).to.equal(7)
                expect(record.mode).to.equal("dom")
                expect(record.map).to.equal("gm_flatgrass")
                expect(record.result).to.equal("loss")
                expect(record.session).to.equal(77)
                expect(record.weapons[1].class).to.equal("w_b")
                expect(record.weapons[1].xp).to.equal(900)
                expect(record.weapons[1].before).to.equal(1)
                expect(record.weapons[1].after).to.equal(2)
                expect(record.weapons[2].class).to.equal("w_a")
                expect(record.weapons[2].before).to.equal(4)
                expect(table.concat(record.unlocks, ",")).to.equal("attachments:w:o,weapons:x")
                expect(record.unlockCount).to.equal(2)
            end
        },
        {
            name = "Record: unlock and weapon lists are capped, the full unlock count stays",
            func = function()
                ---@type string[]
                local keys = {}
                ---@type table<string, number>
                local xp = {}
                for i = 1, 100 do keys[i] = string.format("weapons:w%03d", i) end
                for i = 1, 30 do xp[string.format("w%02d", i)] = i end
                local record = lib()._PacingMatch({ summary = summary(1, 1, 1), mode = "", map = "",
                    result = "none", weaponXp = xp, weaponLevel = function() return 1 end, unlocksBefore = {},
                    unlocksAfter = set(keys) })
                expect(#record.unlocks).to.equal(lib().PacingMaxUnlocks)
                expect(record.unlockCount).to.equal(100)
                expect(#record.weapons).to.equal(lib().PacingMaxWeapons)
                expect(record.weapons[1].class).to.equal("w30")
            end
        },
        {
            name = "Rotation: the oldest entries go first; the file keeps at most the match and session caps",
            func = function()
                ---@type table[]
                local list = {}
                for i = 1, 5 do lib()._PacingAppend(list, { n = i }, 3) end
                expect(#list).to.equal(3)
                expect(list[1].n).to.equal(3)
                expect(list[3].n).to.equal(5)
                local r = rig(true)
                expect(lib()._PacingBegin(r.rec, "pw_test", 1)).to.beTrue()
                for _ = 1, lib().PacingMaxMatches + 5 do finish(r, {}) end
                local log = stored(r)
                expect(#log.matches).to.equal(lib().PacingMaxMatches)
                ---@type table[]
                local sessions = {}
                for i = 1, lib().PacingMaxSessions + 7 do sessions[i] = { id = i } end
                expect(#lib()._PacingCheck({ sessions = sessions, matches = "bad" }).sessions)
                    .to.equal(lib().PacingMaxSessions)
                expect(#lib()._PacingCheck("garbage").matches).to.equal(0)
            end
        },
        {
            name = "Gating: dev build or player opt-in; the dev detection looks for the dev addon's Lua file",
            func = function()
                expect(lib()._PacingEnabled({ dev = false, optIn = false })).to.beFalse()
                expect(lib()._PacingEnabled({ dev = false, optIn = nil })).to.beFalse()
                expect(lib()._PacingEnabled({ dev = true, optIn = false })).to.beTrue()
                expect(lib()._PacingEnabled({ dev = false, optIn = true })).to.beTrue()
                ---@type string[]
                local asked = {}
                expect(lib()._IsDevBuild(function(path, root)
                    asked[#asked + 1] = root .. ":" .. path
                    return true
                end)).to.beTrue()
                expect(asked[1]).to.equal("LUA:" .. lib().PacingDevMarker)
                expect(lib()._IsDevBuild(function() return false end)).to.beFalse()
            end
        },
        {
            name = "Gating: a disabled recorder writes nothing and keeps no record",
            func = function()
                local r = rig(false)
                expect(lib()._PacingBegin(r.rec, "pw_test", 1)).to.beFalse()
                expect(lib()._PacingPhase(r.rec, { phase = "LIVE", map = "pw_test", level = 1 })).to.beFalse()
                lib()._PacingDelta(r.rec, { w_a = 100 })
                expect(finish(r, { "weapons:x" })).to.equal(nil)
                expect(lib()._PacingEnd(r.rec)).to.beFalse()
                expect(r.writes).to.equal(0)
                expect(r.file.text).to.equal(nil)
            end
        },
        {
            name = "Recorder: one match from LIVE to the summary, the session totals and a clean end",
            func = function()
                local r = rig(true)
                lib()._PacingBegin(r.rec, "pw_test", 3)
                r.state.clock = 100
                lib()._PacingPhase(r.rec, { phase = "LIVE", map = "pw_test", level = 3,
                    unlocked = function() return set({ "perks:a" }) end })
                lib()._PacingDelta(r.rec, { w_a = 400 })
                lib()._PacingDelta(r.rec, { w_a = 200, w_b = 50 })
                r.state.clock, r.state.now = 700, 1600
                local record = must(finish(r, { "perks:a", "weapons:x" }))
                expect(record.seconds).to.equal(600)
                expect(record.weapons[1].class).to.equal("w_a")
                expect(record.weapons[1].xp).to.equal(600)
                expect(record.weapons[1].before).to.equal(2)
                expect(record.weapons[2].xp).to.equal(50)
                expect(table.concat(record.unlocks, ",")).to.equal("weapons:x")
                lib()._PacingPhase(r.rec, { phase = "POSTMATCH", map = "pw_test", level = 4 })
                expect(lib()._PacingEnd(r.rec)).to.beTrue()
                local log = stored(r)
                local session = log.sessions[1] --[[@as PW.PacingSession]]
                expect(session.matches).to.equal(1)
                expect(session.xp).to.equal(5000)
                expect(session.unlocks).to.equal(1)
                expect(session.levelStart).to.equal(3)
                expect(session.level).to.equal(4)
                expect(session.phase).to.equal("POSTMATCH")
                expect(session.inMatch).to.beFalse()
                expect(session.ended).to.beTrue()
                expect(log.matches[1].mode).to.equal("tdm")
            end
        },
        {
            name = "Sessions: a map change continues the session, a later start opens a new one; quit point in LIVE",
            func = function()
                local r = rig(true)
                lib()._PacingBegin(r.rec, "pw_a", 1)
                lib()._PacingPhase(r.rec, { phase = "LIVE", map = "pw_a", level = 1 })
                lib()._PacingEnd(r.rec)
                local again = rig(true, r.file.text)
                again.state.now = 1000 + lib().PacingSessionGap
                lib()._PacingBegin(again.rec, "pw_b", 1)
                expect(#stored(again).sessions).to.equal(1)
                expect(stored(again).sessions[1].map).to.equal("pw_b")
                local later = rig(true, again.file.text)
                later.state.now = 1000 + 3 * lib().PacingSessionGap
                lib()._PacingBegin(later.rec, "pw_c", 2)
                local log = stored(later)
                expect(#log.sessions).to.equal(2)
                expect(log.sessions[1].inMatch).to.beTrue()
                expect(log.sessions[1].phase).to.equal("LIVE")
                expect(log.sessions[2].id).to.equal(1000 + 3 * lib().PacingSessionGap)
            end
        },
        {
            name = "No network: the recorder never starts or sends a net message",
            func = function()
                local sent = 0
                local function count() sent = sent + 1 end
                stub(net, "Start").with(count)
                stub(net, "Send").with(count)
                stub(net, "Broadcast").with(count)
                stub(net, "SendToServer").with(count)
                local r = rig(true)
                lib()._PacingBegin(r.rec, "pw_test", 1)
                lib()._PacingPhase(r.rec, { phase = "LIVE", map = "pw_test", level = 1 })
                lib()._PacingDelta(r.rec, { w_a = 10 })
                finish(r, { "weapons:x" })
                lib()._PacingEnd(r.rec)
                expect(sent).to.equal(0)
                expect(r.writes > 0).to.beTrue()
            end
        },
        {
            name = "Result: win, loss, draw and none for team and free-for-all matches",
            func = function()
                local result = lib()._PacingResult
                expect(result({ draw = true, winner = 1, teams = 2, ownTeam = 1, ownId = 5 })).to.equal("draw")
                expect(result({ draw = false, winner = 0, teams = 2, ownTeam = 1, ownId = 5 })).to.equal("none")
                expect(result({ draw = false, winner = 1, teams = 2, ownTeam = 1, ownId = 5 })).to.equal("win")
                expect(result({ draw = false, winner = 2, teams = 2, ownTeam = 1, ownId = 5 })).to.equal("loss")
                expect(result({ draw = false, winner = 2, teams = 2, ownTeam = 0, ownId = 5 })).to.equal("none")
                expect(result({ draw = false, winner = 5, teams = 0, ownTeam = 0, ownId = 5 })).to.equal("win")
                expect(result({ draw = false, winner = 6, teams = 0, ownTeam = 0, ownId = 5 })).to.equal("loss")
            end
        },
        {
            name = "Summary: carries the mode of the match to the client for the log",
            func = function()
                ---@type any[]
                local buffer = {}
                local position = 0
                ---@type PW.ProgressionWriter
                local writer = {
                    uint = function(value) buffer[#buffer + 1] = value end,
                    string = function(value) buffer[#buffer + 1] = value end,
                    bool = function(value) buffer[#buffer + 1] = value end
                }
                local function nextValue()
                    position = position + 1
                    return buffer[position]
                end
                ---@type PW.ProgressionReader
                local reader = {
                    uint = function() return nextValue() or 0 end,
                    string = function() return nextValue() or "" end,
                    bool = function() return nextValue() == true end
                }
                lib()._EncodeSummary(summary(10, 1, 1), writer)
                expect(lib()._DecodeSummary(reader).mode).to.equal("tdm")
                local store = lib()._NewStore({ read = function() return nil end, publish = function() end,
                    notify = function() end, medalsOf = function() return nil end,
                    modeOf = function() return "kc" end })
                ---@type table<string, any>
                local fake = { IsValid = function() return true end, IsBot = function() return false end,
                    SetNW2Int = function() end }
                expect(lib()._Summary(store, fake --[[@as Player]]).mode).to.equal("kc")
            end
        }
    }
}
