-- Progression rebalance step 3b: rested XP and the end-of-match summary (changes/planned/progression-rebalance.md Q22,
-- Q23, Q24; 06-progression.md d.0, d.5, d.10). Pure cases over plain numbers and tables (accrual, cap, clock skew,
-- drain, the client file and the wire through an in-memory buffer) and server cases over a fresh store with injected
-- settings and player stand-ins (doubling bounded by the pool, level-up and save floors, sources), plus the pure view
-- models of POSTMATCH and PROGRESS (lines, rested bar, no near-miss copy) and the pacing record. No bots, no net.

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

---@return PW.UIPostmatchLib
local function pm()
    return must(must(PW.UI).Postmatch)
end

---@return PW.UIProgressLib
local function progress()
    return must(must(PW.UI).Progress)
end

---@return Player
local function fakePlayer()
    ---@type table<string, any>
    local fake = {}
    fake.IsValid = function() return true end
    fake.IsBot = function() return false end
    fake.SetNW2Int = function() end
    return fake --[[@as Player]]
end

---@param class string
---@return Weapon
local function fakeWeapon(class)
    ---@type table<string, any>
    local fake = {}
    fake.IsValid = function() return true end
    fake.GetClass = function() return class end
    return fake --[[@as Weapon]]
end

---@class PW.RestedTestRig
---@field store PW.ProgressionStore
---@field deltas PW.ProgressionDelta[]
---@field notes string[]

-- Fixture curve as in progression_storage.lua: one match-equivalent is 2 000 XP, level 2 from 1 000 to 3 999 XP.
---@return PW.RestedTestRig
local function rig()
    local values = { ["progression.matchxp"] = 2000, ["progression.weaponmatchxp"] = 500 }
    ---@type PW.ProgressionDelta[], string[]
    local deltas, notes = {}, {}
    local store = lib()._NewStore({
        read = function(id) return values[id] end,
        core = function() return { coreLevels = 2, caps = {} } end,
        publish = function() end,
        notify = function(name) notes[#notes + 1] = name end,
        sendDelta = function(_, delta) deltas[#deltas + 1] = delta end,
        isMedal = function() return false end,
        medalsOf = function() return nil end
    })
    return { store = store, deltas = deltas, notes = notes }
end

---An in-memory wire: the writer appends, the reader consumes in order (missing values read as 0, "" and false).
---@return PW.ProgressionWriter writer, PW.ProgressionReader reader
local function wire()
    ---@type any[]
    local buffer = {}
    local position = 0
    ---@return any
    local function nextValue()
        position = position + 1
        return buffer[position]
    end
    ---@type PW.ProgressionWriter
    local writer = {
        uint = function(value, width)
            assert(value >= 0 and value < 2 ^ width, "uint out of range: " .. tostring(value))
            buffer[#buffer + 1] = value
        end,
        string = function(value) buffer[#buffer + 1] = value end,
        bool = function(value) buffer[#buffer + 1] = value end
    }
    ---@type PW.ProgressionReader
    local reader = {
        uint = function() return nextValue() or 0 end,
        string = function() return nextValue() or "" end,
        bool = function() return nextValue() == true end
    }
    return writer, reader
end

local day = 86400
local t0 = 1800000000

---@param list string[]
---@param name string
---@return boolean
local function has(list, name)
    for _, entry in ipairs(list) do
        if entry == name then return true end
    end
    return false
end

---@param summary PW.ProgressionSummary
---@param id string
---@return PW.ProgressionSource?
local function sourceOf(summary, id)
    for _, entry in ipairs(summary.sources or {}) do
        if entry.id == id then return entry end
    end
    return nil
end

---Every string of a list of { name, text } lines or { [1], [2] } rows.
---@param out string[]
---@param rows table[]
local function collect(out, rows)
    for _, row in ipairs(rows) do
        for _, key in ipairs({ "name", "text", 1, 2 }) do
            if isstring(row[key]) then out[#out + 1] = row[key] end
        end
    end
end

return {
    groupName = "PW progression rested and summary",
    cases = {
        {
            name = "Rested accrual: half a match-equivalent per real day of absence, continuous",
            func = function()
                expect(lib().RestedPerDay).to.equal(0.5)
                expect(lib().RestedUnit).to.equal(1000)
                local one = lib()._RestedAccrue({ pool = 0, seen = t0 }, t0 + day)
                expect(one.pool).to.equal(500)
                expect(one.seen).to.equal(t0 + day)
                expect(lib()._RestedAccrue({ pool = 0, seen = t0 }, t0 + 2 * day).pool).to.equal(1000)
                expect(lib()._RestedAccrue({ pool = 0, seen = t0 }, t0 + day / 2).pool).to.equal(250)
                expect(lib()._RestedAccrue({ pool = 300, seen = t0 }, t0 + day).pool).to.equal(800)
                local fresh = lib()._RestedAccrue(nil, t0)
                expect(fresh.pool).to.equal(0)
                expect(fresh.seen).to.equal(t0)
            end
        },
        {
            name = "Rested cap: at most 4 match-equivalents, however long the absence",
            func = function()
                expect(lib().RestedCap).to.equal(4)
                expect(lib().RestedCapUnits).to.equal(4000)
                expect(lib()._RestedAccrue({ pool = 0, seen = t0 }, t0 + 30 * day).pool).to.equal(4000)
                expect(lib()._RestedAccrue({ pool = 3900, seen = t0 }, t0 + day).pool).to.equal(4000)
                expect(lib()._RestedAccrue({ pool = 4000, seen = t0 }, t0 + 8 * day).pool).to.equal(4000)
                expect(lib()._CheckRested(999999)).to.equal(4000)
                expect(lib()._CheckRested(-5)).to.equal(0)
                expect(lib()._CheckRested({ pool = 1500.7 })).to.equal(1500)
                expect(lib()._CheckRested("x")).to.equal(0)
                expect(lib()._CheckRested(0 / 0)).to.equal(0)
            end
        },
        {
            name = "Rested clock skew: a clock set back accrues nothing and resyncs, a jump forward is clamped",
            func = function()
                local back = lib()._RestedAccrue({ pool = 700, seen = t0 }, t0 - 5 * day)
                expect(back.pool).to.equal(700)
                expect(back.seen).to.equal(t0 - 5 * day)
                -- Back to the real time: only the real absence since the resync counts, no lock in the future.
                expect(lib()._RestedAccrue(back, t0 - 4 * day).pool).to.equal(1200)
                local jump = lib()._RestedAccrue({ pool = 0, seen = t0 }, t0 + 1e12)
                expect(jump.pool).to.equal(4000)
                local bad = lib()._RestedAccrue({ pool = 100, seen = "yesterday" }, t0)
                expect(bad.pool).to.equal(100)
                expect(bad.seen).to.equal(t0)
                expect(lib()._RestedAccrue({ pool = 100, seen = 0 / 0 }, t0).pool).to.equal(100)
                expect(lib()._RestedAccrue({ pool = 100, seen = -1 }, t0).pool).to.equal(100)
            end
        },
        {
            name = "Rested drain: the bonus equals the gain while the pool lasts and drains it in match units",
            func = function()
                local bonus, drain = lib()._RestedBonus(1000, 300, 2000)
                expect(bonus).to.equal(300)
                expect(drain).to.equal(150)
                bonus, drain = lib()._RestedBonus(1000, 5000, 2000)
                expect(bonus).to.equal(2000)
                expect(drain).to.equal(1000)
                bonus, drain = lib()._RestedBonus(0, 5000, 2000)
                expect(bonus).to.equal(0)
                expect(drain).to.equal(0)
                bonus, drain = lib()._RestedBonus(1, 1, 2000)
                expect(bonus).to.equal(1)
                expect(drain).to.equal(1)
                bonus, drain = lib()._RestedBonus(250, 0, 2000)
                expect(bonus).to.equal(0)
                expect(drain).to.equal(0)
                -- A drain never exceeds the pool, a bonus never exceeds the gain.
                for _, gain in ipairs({ 1, 7, 333, 499, 500, 501, 9999 }) do
                    local b, d = lib()._RestedBonus(250, gain, 2000)
                    expect(b <= gain).to.beTrue()
                    expect(d <= 250).to.beTrue()
                    expect(b <= 500).to.beTrue()
                end
            end
        },
        {
            name = "Server doubling: account XP doubled up to the pool, weapon XP not, the pool drains by the bonus",
            func = function()
                local r = rig()
                local ply = fakePlayer()
                lib()._OnUpload(r.store, ply, { xp = 0, weapons = {}, rested = 1000 })
                lib()._BeginMatch(r.store)
                lib()._OnScoreEvent(r.store, ply, "kill", 1500, 1500, fakeWeapon("pwt_a"))
                local state = lib()._GetState(r.store, ply)
                expect(state.xp).to.equal(3000)
                expect(state.weapons.pwt_a).to.equal(1500)
                expect(state.rested).to.equal(250)
                lib()._OnScoreEvent(r.store, ply, "kill", 1500, 1500, fakeWeapon("pwt_a"))
                state = lib()._GetState(r.store, ply)
                expect(state.xp).to.equal(3000 + 1500 + 500)
                expect(state.rested).to.equal(0)
                lib()._OnScoreEvent(r.store, ply, "kill", 1500, 1500)
                expect(lib()._GetState(r.store, ply).xp).to.equal(6500)
                local delta = must(lib()._Flush(r.store, ply))
                expect(delta.xp).to.equal(6500)
                expect(delta.weapons.pwt_a).to.equal(3000)
                expect(delta.rested).to.equal(1000)
                local summary = lib()._Summary(r.store, ply)
                expect(summary.xp).to.equal(6500)
                expect(summary.rested).to.equal(2000)
                local kill = must(sourceOf(summary, "kill"))
                expect(kill.count).to.equal(3)
                expect(kill.xp).to.equal(4500)
                local sum = summary.rested
                for _, entry in ipairs(summary.sources) do sum = sum + entry.xp end
                expect(sum).to.equal(summary.xp)
            end
        },
        {
            name = "Server doubling: an empty pool changes nothing; a forged upload pool is clamped to the cap",
            func = function()
                local r = rig()
                local ply = fakePlayer()
                lib()._OnUpload(r.store, ply, { xp = 0, weapons = {} })
                lib()._OnScoreEvent(r.store, ply, "kill", 100, 100)
                expect(lib()._GetState(r.store, ply).xp).to.equal(100)
                expect(lib()._Summary(r.store, ply).rested).to.equal(0)
                local forged = fakePlayer()
                lib()._OnUpload(r.store, forged, { xp = 0, weapons = {}, rested = 50000000 })
                expect(lib()._GetState(r.store, forged).rested).to.equal(4000)
                lib()._OnScoreEvent(r.store, forged, "kill", 100000, 100000)
                -- 4 match-equivalents of 2 000 XP at most, whatever the client claimed.
                expect(lib()._GetState(r.store, forged).xp).to.equal(108000)
            end
        },
        {
            name = "Level-up and save floors: the bonus counts towards the level, a floor is kept",
            func = function()
                local r = rig()
                local ply = fakePlayer()
                lib()._OnUpload(r.store, ply, { xp = 900, weapons = {}, rested = 1000 })
                lib()._BeginMatch(r.store)
                lib()._OnScoreEvent(r.store, ply, "kill", 60, 60)
                -- 900 + 60 alone stays at level 1; with the bonus 1 020 reaches level 2.
                expect(lib()._Level(r.store, ply)).to.equal(2)
                expect(has(r.notes, "PW_ProgressionLevelUp")).to.beTrue()
                local summary = lib()._Summary(r.store, ply)
                expect(summary.levelBefore).to.equal(1)
                expect(summary.levelAfter).to.equal(2)
                local floored = fakePlayer()
                lib()._OnUpload(r.store, floored, { xp = 0, weapons = {}, rested = 1000,
                    floor = { level = 3, weapons = {} } })
                lib()._BeginMatch(r.store)
                lib()._OnScoreEvent(r.store, floored, "kill", 100, 100)
                expect(lib()._GetState(r.store, floored).xp).to.equal(200)
                expect(lib()._Level(r.store, floored)).to.equal(3)
                local fs = lib()._Summary(r.store, floored)
                expect(fs.levelBefore).to.equal(3)
                expect(fs.levelAfter).to.equal(3)
                expect(fs.rested).to.equal(100)
            end
        },
        {
            name = "Claimed reward XP is not doubled and is listed as its own source",
            func = function()
                local r = rig()
                local ply = fakePlayer()
                lib()._OnUpload(r.store, ply, { xp = 0, weapons = {}, rested = 1000 })
                lib()._BeginMatch(r.store)
                local scaled, params = lib()._PrepareXP(r.store, 500)
                lib()._StageClaimXP(r.store, ply, scaled, params)
                local state = lib()._GetState(r.store, ply)
                expect(state.xp).to.equal(500)
                expect(state.rested).to.equal(1000)
                local summary = lib()._Summary(r.store, ply)
                expect(summary.rested).to.equal(0)
                expect(must(sourceOf(summary, lib().SourceRewards)).xp).to.equal(500)
                lib()._OnScoreEvent(r.store, ply, "kill", 10, 10)
                expect(must(sourceOf(lib()._Summary(r.store, ply), "kill")).count).to.equal(1)
            end
        },
        {
            name = "Wire: the upload, the delta and the summary carry the rested pool, drain, bonus and sources",
            func = function()
                local w, rd = wire()
                lib()._EncodeState({ xp = 5, weapons = {}, rested = 2500 }, w)
                expect(lib()._DecodeState(rd).rested).to.equal(2500)
                w, rd = wire()
                lib()._EncodeDelta({ session = 1, seq = 1, xp = 40, weapons = {}, rested = 150 }, w)
                expect(lib()._DecodeDelta(rd).rested).to.equal(150)
                w, rd = wire()
                lib()._EncodeSummary({ xp = 900, levelBefore = 1, levelAfter = 1, weapons = {}, medals = {},
                    mode = "tdm", rested = 300,
                    sources = { { id = "kill", count = 6, xp = 600 } } }, w)
                local summary = lib()._DecodeSummary(rd)
                expect(summary.mode).to.equal("tdm")
                expect(summary.rested).to.equal(300)
                expect(summary.sources[1].id).to.equal("kill")
                expect(summary.sources[1].count).to.equal(6)
                expect(summary.sources[1].xp).to.equal(600)
                w, rd = wire()
                lib()._EncodeState({ xp = 5, weapons = {}, rested = 999999 }, w)
                expect(lib()._CheckState(lib()._DecodeState(rd)).rested).to.equal(4000)
            end
        },
        {
            name = "Client file: a delta drains the local pool (never below 0), a duplicate does not, JSON keeps it",
            func = function()
                ---@type PW.ProgressionFile
                local stored = { v = 2, xp = 0, weapons = {}, batch = { session = 0, seq = 0 },
                    rested = { pool = 1000, seen = t0 } }
                local after, applied = lib()._ApplyDelta(stored, { session = 9, seq = 1, xp = 600, weapons = {},
                    rested = 150 })
                expect(applied).to.beTrue()
                expect(must(after.rested).pool).to.equal(850)
                expect(must(stored.rested).pool).to.equal(1000)
                local again = lib()._ApplyDelta(after, { session = 9, seq = 1, xp = 600, weapons = {}, rested = 150 })
                expect(must(again.rested).pool).to.equal(850)
                local drained = lib()._ApplyDelta(after, { session = 9, seq = 2, xp = 1, weapons = {}, rested = 5000 })
                expect(must(drained.rested).pool).to.equal(0)
                local text = util.TableToJSON(lib()._FileToJson(after))
                local loaded = lib()._FileFromJson(util.JSONToTable(text))
                expect(must(loaded.rested).pool).to.equal(850)
                expect(must(loaded.rested).seen).to.equal(t0)
                local old = lib()._FileFromJson({ xp = 10, weapons = {}, floor = { level = 1 } })
                expect(must(old.rested).pool).to.equal(0)
                expect(lib()._CheckState(after).rested).to.equal(850)
            end
        },
        {
            name = "Summary lines: XP by source, the rested bonus as its own line, weapon levels and unlocks",
            func = function()
                ---@type PW.ProgressionSummary
                local summary = { xp = 3400, levelBefore = 4, levelAfter = 5, mode = "tdm", rested = 1200,
                    weapons = { { class = "w_a", before = 2, after = 4 } }, medals = {},
                    sources = { { id = "assist", count = 2, xp = 200 }, { id = "kill", count = 20, xp = 2000 } } }
                local lines = pm().XpLines(summary, function(id) return id == "kill" and "Kill" or id end)
                expect(lines[1].name).to.equal("Kill x20")
                expect(lines[1].text).to.equal("+2,000")
                expect(lines[2].name).to.equal("assist x2")
                expect(lines[3].name).to.equal("Rested bonus (x2 XP)")
                expect(lines[3].text).to.equal("+1,200")
                local unlocks = pm().UnlockLines({ "weapons:pw_m4", "attachments:pw_m4:optic_red" },
                    function(_, id) return id == "pw_m4" and "M4" or id end)
                expect(#unlocks).to.equal(2)
                expect(unlocks[1].name).to.equal("M4 optic_red")
                expect(unlocks[2].name).to.equal("M4")
                local noRested = pm().XpLines({ xp = 10, levelBefore = 1, levelAfter = 1, weapons = {}, medals = {} })
                expect(#noRested).to.equal(1)
                expect(noRested[1].name).to.equal("Match XP")
                local rows = must(progress().SummaryRows(summary, function(class) return class end))
                expect(rows[1][2]).to.equal("+3,400")
                expect(rows[2][2]).to.equal("4 > 5")
                expect(rows[3][1]).to.equal("RESTED BONUS")
                expect(rows[3][2]).to.equal("+1,200")
            end
        },
        {
            name = "Rested view: the pool as a bar and plain match count wording",
            func = function()
                local full = progress().RestedView(4000)
                expect(full.fraction).to.equal(1)
                expect(string.find(full.label, "x2 XP", 1, true) ~= nil).to.beTrue()
                expect(string.find(full.label, "4", 1, true) ~= nil).to.beTrue()
                local part = progress().RestedView(2500)
                expect(part.fraction).to.equal(0.625)
                expect(string.find(part.label, "2.5", 1, true) ~= nil).to.beTrue()
                local empty = progress().RestedView(0)
                expect(empty.fraction).to.equal(0)
                expect(empty.active).to.beFalse()
                expect(part.active).to.beTrue()
            end
        },
        {
            name = "Copy: no near-miss wording in any summary, rested or unlock label",
            func = function()
                expect(pm().NearMiss("Almost there!")).to.beTrue()
                expect(pm().NearMiss("3 kills left")).to.beTrue()
                expect(pm().NearMiss("Only 200 XP more")).to.beTrue()
                expect(pm().NearMiss("Just 1 more match")).to.beTrue()
                expect(pm().NearMiss("So close to level 10")).to.beTrue()
                expect(pm().NearMiss("50 XP to go")).to.beTrue()
                ---@type string[]
                local texts = {}
                ---@type PW.ProgressionSummary
                local summary = { xp = 3400, levelBefore = 4, levelAfter = 5, mode = "tdm", rested = 1200,
                    weapons = { { class = "w_a", before = 2, after = 4 } }, medals = { { id = "m", count = 1 } },
                    sources = { { id = "kill", count = 20, xp = 2000 }, { id = lib().SourceRewards, count = 1,
                        xp = 200 }, { id = lib().SourceOther, count = 1, xp = 0 } },
                    unlocks = { "weapons:pw_m4" } }
                collect(texts, pm().XpLines(summary))
                collect(texts, pm().UnlockLines(summary.unlocks or {}))
                collect(texts, must(progress().SummaryRows(summary)))
                local next = { { kind = "weapons", id = "x", name = "X", level = 9 } }
                collect(texts, progress().UnlockRows(next))
                collect(texts, pm().NextLines(next))
                expect(pm().NextLines(next)[1].text).to.equal("LV 9")
                for _, pool in ipairs({ 0, 1, 10, 999, 1000, 2500, 4000 }) do
                    texts[#texts + 1] = progress().RestedView(pool).label
                end
                texts[#texts + 1] = pm().EmptyUnlocks
                expect(#texts > 10).to.beTrue()
                for _, text in ipairs(texts) do
                    expect(pm().NearMiss(text)).to.beFalse()
                end
            end
        },
        {
            name = "Pacing record: the rested bonus of the match is kept",
            func = function()
                local record = lib()._PacingMatch({
                    summary = { xp = 3000, levelBefore = 1, levelAfter = 2, weapons = {}, medals = {}, rested = 700 },
                    mode = "tdm", map = "pw_test", result = "win", weaponLevel = function() return 1 end,
                    unlocksAfter = {}
                })
                expect(record.rested).to.equal(700)
                expect(record.xp).to.equal(3000)
                local plain = lib()._PacingMatch({
                    summary = { xp = 10, levelBefore = 1, levelAfter = 1, weapons = {}, medals = {} },
                    mode = "", map = "", result = "none", weaponLevel = function() return 1 end, unlocksAfter = {}
                })
                expect(plain.rested).to.equal(0)
            end
        }
    }
}
