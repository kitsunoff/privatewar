-- Execute the real client Gather glue in an isolated engine boundary; no renderer or live UI is replaced.
---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "postmatch extension dependency is missing")
    return value
end

---@class PW.PostmatchExtensionFixture
---@field pm PW.UIPostmatchLib
---@field hooks table<string, function>
---@field timer function
---@field phase PW.PhaseName
---@field root? table
---@field gathered integer
---@field rebuilt integer
---@field enabled boolean
---@field seq integer
---@field pushed integer
---@field remaining number
---@field now number
---@field receive? fun(name: string, bits: integer, reader: fun(width?: integer): any)
---@field weeklyView? fun(): PW.ChallengeWeekView?
---@field listener? fun(data: PW.UIPostmatchData, ownId: integer)

---@param progression boolean
---@param summary boolean
---@param wire? boolean
---@return PW.PostmatchExtensionFixture
local function fixture(progression, summary, wire)
    local ui = must(PW.UI)
    local pm = table.Copy(must(ui.Postmatch)) -- pure functions only; no registry definition is copied
    ---@type PW.PostmatchExtensionFixture
    local f = { pm = pm, hooks = {}, timer = function() end, phase = "LOBBY", gathered = 0,
        rebuilt = 0, enabled = true, seq = 0, pushed = 0, now = 100, remaining = 10 }
    local me = { UserID = function() return 7 end, Team = function() return 1000 end,
        Nick = function() return "Fixture" end, IsBot = function() return false end,
        Frags = function() return 2 end, Deaths = function() return 1 end,
        GetNW2Bool = function() return false end }
    local kit = { Postmatch = pm, CurrentRoot = function() return f.root end,
        Router = { Push = function() f.pushed = f.pushed + 1 return true end } }
    local prog = { GetProgress = function() return 0, 100 end,
        _Params = function() return { xpBase = 100, xpExp = 1 } end, _XpToNextLevel = function() return 100 end }
    local challenges = table.Copy(assert(PW.Challenges))
    rawset(challenges, "_Client", nil)
    local api = { UI = kit, Modules = { Get = function(id)
        return { IsValid = function()
            return id == "ui_kit" and f.enabled or (id == "progression" and progression) or id == "challenges"
        end }
    end }, Registries = { challenges = PW.Registries.challenges }, Progression = prog,
        Phase = { GetPhase = function() return f.phase end, _GetSeq = function() return f.seq end,
            Remaining = function() return f.remaining end },
        Challenges = challenges, HookFor = function() end, Unlocks = {}, Setting = function() end,
        Notify = function(name, ...)
            local callback = f.hooks[name]
            if callback ~= nil then callback(...) end
            if name ~= "PW_PostmatchGathered" then return end
            f.gathered = f.gathered + 1
            if f.listener ~= nil then f.listener(...) end
        end }
    local module = { IsValid = function() return true end }
    local env = setmetatable({ PW = api, MODULE = module, LocalPlayer = function() return me end,
        RealTime = function() return f.now end, IsValid = function(value) return value == me or value == module end,
        player = { GetAll = function() return { me } end },
        GetGlobal2Int = function(_, default) return default end,
        GetGlobal2Bool = function(_, default) return default end,
        hook = { Add = function(name, _, callback) f.hooks[name] = callback end },
        timer = { Create = function(_, _, _, callback) f.timer = callback end },
        concommand = { Add = function() end } }, { __index = _G })
    setfenv(must(CompileFile("privatewar/modules/ui_kit/cl_postmatch.lua")), env)()
    if wire then
        ---@type table<string, fun(bits: integer)>
        local receivers = {}
        local reader ---@type fun(width?: integer): any
        env.net = { Receive = function(name, callback) receivers[name] = callback end,
            ReadUInt = function(width) return reader(width) end }
        env.include, env.print = function() end, function() end
        local codec = assert(PW.Progression)
        prog._DecodePostmatchSummary = codec._DecodePostmatchSummary
        prog._NetReader = function()
            return { uint = reader, string = reader, bool = function() return reader(1) end }
        end
        prog._PostmatchUnlockFacts = function() end
        setfenv(must(CompileFile("privatewar/modules/challenges/cl_init.lua")), env)()
        setfenv(must(CompileFile("privatewar/modules/progression/cl_init.lua")), env)()
        f.receive = function(name, bits, read)
            reader = read
            must(receivers[name])(bits)
        end
        f.weeklyView = function()
            return (challenges --[[@as PW.ChallengesViewLib]])._OwnerChallengeView(api --[[@as PW]],
                me --[[@as Player]], os.time())
        end
    end
    if summary then
        f.hooks.PW_ProgressionSummary({ levelBefore = 1, levelAfter = 1, xp = 0, medals = {}, weapons = {} })
    end
    return f
end

---@return fun(value: any, width: integer) write
---@return fun(width?: integer): any read
---@return fun(): integer size
local function buffer()
    ---@type { value: any, width: integer }[]
    local fields = {}
    local cursor, bits = 0, 0
    ---@param value any
    ---@param width integer
    local function write(value, width)
        fields[#fields + 1], bits = { value = value, width = width }, bits + width
    end
    ---@param width? integer
    ---@return any
    local function read(width)
        cursor = cursor + 1
        local field = assert(fields[cursor], "read beyond payload")
        assert(width == nil or width == field.width, "wrong field width")
        return field.value
    end
    return write, read, function() return bits end
end

---@param f PW.PostmatchExtensionFixture
---@param xp integer
local function sendSummary(f, xp)
    local write, read, size = buffer()
    local prog = assert(PW.Progression)
    local writer = { uint = write, string = function(value) write(value, (#value + 1) * 8) end,
        bool = function(value) write(value, 1) end }
    prog._EncodeSummary({ xp = xp, levelBefore = 1, levelAfter = 1, weapons = {}, medals = {} }, writer)
    local account = xp > 0 and { start = { level = 1, into = 0, need = 100 },
        finish = { level = 1, into = xp, need = 100 } } or nil
    prog._EncodePostmatchTail(writer, { seq = 12, weapons = {}, account = account })
    must(f.receive)("pw_progression_summary", size(), read)
end

---@param f PW.PostmatchExtensionFixture
---@param kind "state"|"progress"|"postmatch"
---@param value integer
---@param weekOffset? integer
---@param seq? integer
---@param bitsOffset? integer
local function sendWeekly(f, kind, value, weekOffset, seq, bitsOffset)
    local lib = assert(PW.Challenges)
    local write, read, size = buffer()
    local weekIndex = 2967 + (weekOffset or 0)
    local startsAt, endsAt = lib.WeekBounds(weekIndex)
    local items = { longshots = { p = { value }, done = false } }
    local state = { week = { label = lib.WeekLabel(weekIndex), index = weekIndex, startsAt = startsAt, endsAt = endsAt,
        seed = 0, items = { { id = "longshots", template = "longshots", tier = "easy", targets = { 5 },
            params = {}, reward = {} } }, bonus = { needed = 0, reward = {} } }, items = items, bonus = false }
    if value < 0 then state.week.items, state.items = {}, {} end
    if kind == "progress" and value < 0 then items = { unrelated = { p = { 1 }, done = false } } end
    if kind == "postmatch" then write(seq or 12, 32) end
    if kind == "progress" then lib._WriteWire("progress", items, write)
    else lib._WriteWire("state", state, write) end
    must(f.receive)("pw_challenges_" .. kind, size() + (bitsOffset or 0), read)
end

---@param cachedWeek? boolean
---@return PW.PostmatchExtensionFixture
local function wireFixture(cachedWeek)
    local f = fixture(true, false, true)
    if cachedWeek then
        f.phase, f.seq = "PREMATCH", 10
        f.hooks.PW_PhaseChanged(f.phase)
        sendWeekly(f, "state", 4)
    end
    f.phase, f.seq = "LIVE", 11
    f.hooks.PW_PhaseChanged(f.phase)
    return f
end

---@param f PW.PostmatchExtensionFixture
local function enterPostmatch(f)
    f.root = { rootId = f.pm.RootId, model = {}, Rebuild = function() f.rebuilt = f.rebuilt + 1 end }
    f.phase, f.seq = "POSTMATCH", 12
    f.hooks.PW_PhaseChanged(f.phase)
end

return {
    groupName = "PW postmatch extension integration",
    cases = {
        {
            name = "Postmatch Gather: extension fires once on complete data for progression off"
                .. " no summary and full summary",
            func = function()
                for _, flags in ipairs({ { false, false }, { true, false }, { true, true } }) do
                    local f = fixture(flags[1], flags[2])
                    f.listener = function(data, ownId)
                        expect(ownId).to.equal(7)
                        expect(data.map).to.equal(game.GetMap())
                        expect(data.sections[1].rows[1].kills).to.equal(2)
                        expect(#data.steps).to.equal(flags[1] and flags[2] and 1 or 0)
                        data.result.subtitle = "EXTENSION"
                        data.scoreLabel = "ROUND WINS"
                    end
                    local data = must(f.pm.Gather)()
                    expect(f.gathered).to.equal(1)
                    expect(data.result.subtitle).to.equal("EXTENSION")
                    expect(data.scoreLabel).to.equal("ROUND WINS")
                end
            end
        },
        {
            name = "Postmatch Gather: missing extension preserves ordinary kills placement score and default labels",
            func = function()
                local f = fixture(false, false)
                local data = must(f.pm.Gather)()
                expect(f.gathered).to.equal(1)
                expect(data.result.subtitle).to.equal("1ST OF 1")
                expect(data.sections[1].rows[1].score).to.equal(0)
                expect(data.scoreLabel).to.beNil()
            end
        },
        {
            name = "Postmatch late data: rebuild only an enabled open POSTMATCH root, never reopen or poll Gather",
            func = function()
                local f = fixture(false, false)
                expect(f.hooks.PW_PostmatchDataChanged).to.exist()
                local changed = must(f.hooks.PW_PostmatchDataChanged)
                f.phase = "POSTMATCH"
                changed()
                expect(f.rebuilt).to.equal(0)
                f.root = { rootId = "other", Rebuild = function() f.rebuilt = f.rebuilt + 1 end }
                changed()
                expect(f.rebuilt).to.equal(0)
                f.root.rootId = f.pm.RootId
                changed()
                expect(f.rebuilt).to.equal(1)
                f.timer()
                expect(f.gathered).to.equal(0)
                expect(f.rebuilt).to.equal(1)
                f.phase = "LIVE"
                changed()
                f.phase, f.enabled = "POSTMATCH", false
                changed()
                expect(f.rebuilt).to.equal(1)
            end
        },
        {
            name = "Tagged progression that precedes phase replication starts once and stale summaries do not rebuild",
            func = function()
                local f = fixture(true, false)
                f.root = { rootId = f.pm.RootId, model = {}, Rebuild = function() f.rebuilt = f.rebuilt + 1 end }
                f.phase, f.seq = "LIVE", 11
                local arrive = must(f.hooks.PW_ProgressionSummary)
                local summary = { levelBefore = 1, levelAfter = 1, xp = 20, medals = {}, weapons = {},
                    postmatch = { seq = 12, weapons = {} } }
                arrive(summary)
                expect(f.pushed).to.equal(0)
                f.phase, f.seq = "POSTMATCH", 12
                f.hooks.PW_PhaseChanged(f.phase)
                expect(f.pushed).to.equal(1)
                arrive(summary)
                expect(f.pushed).to.equal(1)
                local before = f.rebuilt
                f.seq = 14
                arrive(summary)
                expect(f.rebuilt).to.equal(before)
                expect(f.pushed).to.equal(1)
            end
        },
        {
            name = "Short POSTMATCH reserves the overview before VOTE even without input",
            func = function()
                local f = wireFixture()
                f.remaining = 2
                sendWeekly(f, "postmatch", 2)
                enterPostmatch(f)
                sendSummary(f, 20)
                local run = must(f.pm._SequenceView())
                expect(must(f.pm._StepAt(run, f.now)).stage.kind).to.equal("player")
                expect(run.deadline).to.equal(f.now + 1.5)
                expect(f.pm._StepAt(run, f.now + 1.6)).to.beNil()
                expect(f.phase).to.equal("POSTMATCH")
            end
        },
        {
            name = "Zero XP Marksman snapshot survives earlier rollover in both packet and phase orders",
            func = function()
                for _, summaryFirst in ipairs({ true, false }) do
                    for _, phaseFirst in ipairs({ true, false }) do
                        local f = wireFixture(phaseFirst)
                        local view = must(f.weeklyView)
                        sendWeekly(f, "state", 5, 1) -- ordinary B even though the match ended in A
                        expect(must(view()).rows[1].progressText).to.equal("5 / 5")
                        if phaseFirst then enterPostmatch(f) end
                        if summaryFirst then
                            sendSummary(f, 0)
                            expect(f.pushed).to.equal(0)
                        end
                        sendWeekly(f, "postmatch", 2)
                        if not summaryFirst then
                            expect(f.pushed).to.equal(0)
                            sendSummary(f, 0)
                        end
                        if not phaseFirst then
                            expect(f.pushed).to.equal(0)
                            enterPostmatch(f)
                        end
                        local run = must(f.pm._SequenceView())
                        local frame = must(f.pm._StepAt(run, f.now))
                        expect(f.pushed).to.equal(1)
                        expect(#run.stages).to.equal(1)
                        expect(frame.stage.kind).to.equal("weekly")
                        expect(frame.stage.lines[1].name).to.equal("Marksman")
                        expect(frame.stage.lines[1].text).to.equal("2 / 5")
                        f.pm._SequenceAction(run, "accept", f.now)
                        expect(must(f.pm._StepAt(run, f.now)).done).to.beTrue()
                        f.pm._SequenceAction(run, "accept", f.now)
                        expect(f.pm._StepAt(run, f.now)).to.beNil()
                    end
                end
            end
        },
        {
            name = "Final Weekly and summary survive a deferred LIVE notification",
            func = function()
                local f = fixture(true, false, true)
                f.phase, f.seq = "PREMATCH", 10
                f.hooks.PW_PhaseChanged(f.phase)
                f.phase, f.seq = "LIVE", 11 -- NW2 is readable before the deferred client hook
                sendWeekly(f, "postmatch", 2)
                sendSummary(f, 0)
                local client = rawget(f.pm, "_Client") --[[@as PW.UIPostmatchClient]]
                local waiting = must(client.waiting)
                expect(must(waiting.postmatch).seq).to.equal(12)
                expect(f.pushed).to.equal(0)
                f.hooks.PW_PhaseChanged(f.phase)
                expect(must(client.weeklyFinal).seq).to.equal(12)
                expect(client.waiting).to.equal(waiting)
                expect(f.pushed).to.equal(0)
                enterPostmatch(f)
                local run = must(f.pm._SequenceView())
                expect(client.waiting).to.beNil()
                expect(f.pushed).to.equal(1)
                expect(#run.stages).to.equal(1)
                expect(run.stages[1].kind).to.equal("weekly")
                expect(run.stages[1].lines[1].text).to.equal("2 / 5")
                f.root = nil
                f.phase, f.seq = "LIVE", 16 -- the next LIVE notification may skip intervening phases
                f.hooks.PW_PhaseChanged(f.phase)
                expect(client.weeklyFinal).to.beNil()
                expect(f.pushed).to.equal(1)
            end
        },
        {
            name = "Cold owner state appends while playing without rewinding or extending the deadline",
            func = function()
                local f = wireFixture()
                enterPostmatch(f)
                sendSummary(f, 20)
                local run = must(f.pm._SequenceView())
                f.now = f.now + 0.1
                local before = must(f.pm._StepAt(run, f.now))
                local started, deadline, scale, index = run.started, run.deadline, run.scale, run.index
                sendWeekly(f, "postmatch", 2)
                local after = must(f.pm._StepAt(run, f.now))
                expect(after.progress).to.equal(before.progress)
                expect(run.started).to.equal(started)
                expect(run.deadline).to.equal(deadline)
                expect(run.scale).to.equal(scale)
                expect(run.index).to.equal(index)
                expect(f.pushed).to.equal(1)
                f.now = f.now + 1.2
                local week = must(f.pm._StepAt(run, f.now)).stage
                expect(week.kind).to.equal("weekly")
                sendWeekly(f, "state", 5, 1)
                sendWeekly(f, "progress", 4)
                sendWeekly(f, "postmatch", 3) -- a second valid receipt must not replace the first
                expect(week.lines[1].text).to.equal("2 / 5")
                f.pm._SequenceAction(run, "back", f.now)
                expect(f.pm._StepAt(run, f.now)).to.beNil()
                sendWeekly(f, "postmatch", 3)
                expect(week.lines[1].text).to.equal("2 / 5")
                expect(f.pushed).to.equal(1)
            end
        },
        {
            name = "Late Weekly never reenters a sequence after natural completion before the hard deadline",
            func = function()
                local f = wireFixture()
                enterPostmatch(f)
                sendSummary(f, 20)
                local run = must(f.pm._SequenceView())
                f.now = 102
                expect(f.now < run.deadline).to.beTrue()
                expect(f.pm._StepAt(run, f.now)).to.beNil()
                sendWeekly(f, "postmatch", 2)
                expect(#run.stages).to.equal(1)
                expect(f.pm._StepAt(run, f.now)).to.beNil()
                expect(f.pushed).to.equal(1)
            end
        },
        {
            name = "Zero XP and missing, empty or expired Weekly data never replace the final overview",
            func = function()
                for _, empty in ipairs({ true, false }) do
                    local f = wireFixture()
                    enterPostmatch(f)
                    sendSummary(f, 0)
                    sendWeekly(f, "progress", -1)
                    if empty then
                        sendWeekly(f, "postmatch", -1)
                    else
                        f.now = 100.25
                        sendSummary(f, 0)
                        f.now = 100.55 -- the grace boundary is exclusive and is not reset by the summary retry
                    end
                    sendWeekly(f, "postmatch", 2)
                    expect(f.pushed).to.equal(0)
                    expect(f.pm._SequenceView()).to.beNil()
                end
            end
        },
        {
            name = "Zero Weekly counters or unrelated progress do not launch a zero XP sequence",
            func = function()
                local f = wireFixture()
                sendWeekly(f, "postmatch", 0)
                enterPostmatch(f)
                sendSummary(f, 0)
                sendWeekly(f, "state", 4, 1)
                sendWeekly(f, "progress", 5)
                expect(f.pushed).to.equal(0)
                expect(f.pm._SequenceView()).to.beNil()
            end
        },
        {
            name = "Final Weekly receiver rejects truncated, oversized, stale and future phase packets",
            func = function()
                local f = wireFixture()
                sendWeekly(f, "postmatch", 4, 1, 11) -- stale while LIVE
                sendWeekly(f, "postmatch", 4, 1, 13) -- not the immediately following phase
                enterPostmatch(f)
                sendSummary(f, 0)
                sendWeekly(f, "postmatch", 4, 1, 11)
                sendWeekly(f, "postmatch", 4, 1, 13)
                sendWeekly(f, "postmatch", 4, 1, 12, -1)
                sendWeekly(f, "postmatch", 4, 1, 12, 1)
                sendWeekly(f, "postmatch", 4, 1, 12, 2048 * 8)
                expect(f.pushed).to.equal(0)
                sendWeekly(f, "postmatch", 2)
                expect(must(f.pm._SequenceView()).stages[1].lines[1].text).to.equal("2 / 5")
            end
        },
        {
            name = "Cold Weekly cannot reopen an absent root or run without phase budget",
            func = function()
                for _, absent in ipairs({ true, false }) do
                    local f = wireFixture()
                    enterPostmatch(f)
                    sendSummary(f, 0)
                    if absent then f.root = nil else f.remaining = 0 end
                    sendWeekly(f, "postmatch", 2)
                    expect(f.pushed).to.equal(0)
                    expect(f.pm._SequenceView()).to.beNil()
                end
            end
        }
    }
}
