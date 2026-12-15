-- Real phase-machine regressions with isolated stores and a recording notification boundary. No real spawns.

---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.MatchLib
local function match()
    return must(PW.Match)
end

---@param state table<string, any>
---@param failure? string
---@return table<string, any>
local function modeOf(state, failure)
    local mode = setmetatable({ ClassName = "test_round_preparation", Teams = 2,
        Setting = function(_, key) return ({ roundtime = 120, intermission = 5 })[key] end,
        PrepareRound = function()
            if failure == "error" then error("expected initial preparation failure") end
            if failure == "abort" then match().Abort("expected initial preparation abort") end
            state.rolesReady = true
        end
    }, { __index = must(PW.Modes.GetStored("round_base")) })
    return mode
end

return {
    groupName = "PW round initial spawn",
    beforeEach = function(state)
        state.match, state.mode, state.call = PW._Match, PW.ActiveMode, PW._Call
        state.settings, state.enable, state.notify = PW._Settings, PW._Enable, PW.Notify
        state.events, state.intro = {}, PW.MatchIntro
        PW._Call = { log = function() end, failed = setmetatable({}, { __mode = "k" }), profile = {} }
        PW._Settings = PW.Settings._NewStore()
        PW._Enable = PW.Enable._NewStore({ registries = function() return {} end })
        PW._Match = match()._NewStore({ clock = function() return 0 end, players = function() return {} end,
            log = function() end })
        PW.ActiveMode = nil
        rawset(PW, "Notify", function(name)
            local events = state.events --[[@as string[] ]]
            events[#events + 1] = name
             if name == "PW_MatchStart" then state.rolesAtSpawn = state.rolesReady == true end
             if name == "PW_RoundPreparing" and state.abortBeforePrepare then match().Abort("preparing aborted") end
             if name == "PW_PhaseChange" and match().GetPhase() == "LIVE" and state.abortBeforeCommit then
                 match().Abort("aborted before intro commit")
             end
        end)
    end,
    afterEach = function(state)
        PW._Match, PW.ActiveMode, PW._Call = state.match, state.mode, state.call
        PW._Settings, PW._Enable = state.settings, state.enable
        PW.MatchIntro = state.intro
        rawset(PW, "Notify", state.notify)
    end,
    cases = {
        {
            name = "Initial round: Prepared and role facts precede MatchStart spawn without an early RoundStart",
            func = function(state)
                match().Start(modeOf(state))
                match()._SetPhase("LIVE")
                expect(state.events).to.deepEqual({
                    "PW_PhaseChange", "PW_PhaseChange", "PW_RoundPreparing", "PW_RoundPrepared", "PW_MatchStart"
                })
                expect(state.rolesAtSpawn).to.beTrue()
                match().Abort("initial ordering test complete")
            end
        },
        {
            name = "Initial round: queued active-mode preparation error or abort emits no Prepared MatchStart or spawn",
            func = function(state)
                for _, failure in ipairs({ "error", "abort" }) do
                    state.events = {}
                    match().Start(modeOf(state, failure))
                    match()._SetPhase("LIVE")
                    local events = state.events --[[@as string[] ]]
                    for _, name in ipairs(events) do
                        expect(name == "PW_RoundPrepared").to.beFalse()
                        expect(name == "PW_MatchStart").to.beFalse()
                        expect(name == "PW_RoundStart").to.beFalse()
                    end
                    expect(match().GetPhase()).to.equal("LOBBY")
                    expect(PW._Match.matchStarted).to.beFalse()
                end
            end
        },
        {
            name = "Initial round: abort from Preparing notification prevents child role mutation",
            func = function(state)
                state.abortBeforePrepare = true
                match().Start(modeOf(state))
                match()._SetPhase("LIVE")
                expect(match().GetPhase()).to.equal("LOBBY")
                expect(state.rolesReady).to.beNil()
                for _, name in ipairs(state.events --[[@as string[] ]]) do
                    expect(name == "PW_RoundPrepared" or name == "PW_MatchStart").to.beFalse()
                end
            end
        },
        {
            name = "Initial round: blocked roster recovers to LOBBY and a new start can succeed",
            func = function(state)
                local rules = must(PW.MatchRules)
                local blocked = true
                local fake = { IsValid = function() return true end, Alive = function() return false end }
                    --[[@as Player]]
                stub(rules, "Spawn").with(function() return not blocked end)
                local record = PW.Notify
                rawset(PW, "Notify", function(name, ...)
                    record(name, ...)
                    if name == "PW_MatchStart" then must(rules.SpawnAll)({ fake }) end
                end)
                expect(match().Start(modeOf(state))).to.beTrue()
                match()._SetPhase("LIVE")
                expect(match().GetPhase()).to.equal("LOBBY")
                expect(match().GetAbortReason()).to.equal("No safe spawn available for every participant")
                for _, name in ipairs(state.events --[[@as string[] ]]) do
                    expect(name == "PW_RoundStart").to.beFalse()
                end
                blocked = false
                expect(match().Start(modeOf(state))).to.beTrue()
                match()._SetPhase("LIVE")
                expect(match().GetPhase()).to.equal("LIVE")
                expect(match().GetAbortReason()).to.beNil()
                match().Abort("initial recovery test complete")
            end
        },
        {
            name = "Abort from the LIVE phase notification rolls back without starting the prepared mode",
            func = function(state)
                local mode = modeOf(state)
                mode.Start = function() state.started = true end
                mode.Cleanup = function() state.cleaned = true end
                match().Start(mode)
                PW._Match.introActors = { actors = {}, preparing = false, managed = true }
                local rollback = false
                local intro = table.Copy(must(PW.MatchIntro))
                intro._LeaveActors = function(destination)
                    if destination ~= "LIVE" then rollback = true PW._Match.introActors = nil end
                    return true
                end
                PW.MatchIntro = intro
                state.abortBeforeCommit = true
                match()._SetPhase("LIVE")
                expect(match().GetPhase()).to.equal("LOBBY")
                expect(rollback).to.beTrue()
                expect(state.started).to.beNil()
                expect(state.cleaned).to.beNil()
                expect(state.events).to.deepEqual({ "PW_PhaseChange", "PW_PhaseChange", "PW_MatchStartRefused",
                    "PW_PhaseChange" })
            end
        },
        {
            name = "Intro join policy holds late arrivals but not an already pinned roster member",
            func = function()
                local jip = must(PW.Jip)
                local store = must(jip._NewStore)({ phase = function() return "PREMATCH" end,
                    enabled = function() return false end, isHuman = function() return true end,
                    mark = function() end })
                local pinned, late = {} --[[@as Player]], {} --[[@as Player]]
                local join = must(jip._OnJoin)
                expect(join(store, late)).to.equal("normal")
                PW._Match.introActors = { actors = {}, managed = false, preparing = false, scanned = true }
                expect(join(store, late)).to.equal("spectate")
                PW._Match.introActors = { actors = { [pinned] = false }, managed = true, preparing = true,
                    rostered = true }
                expect(join(store, pinned)).to.equal("normal")
                expect(join(store, late)).to.equal("spectate")
            end
        },
        {
            name = "A legacy round-derived Start prepares anew even if state already exists",
            func = function(state)
                local mode = modeOf(state)
                match().Start(mode)
                match()._SetPhase("LIVE")
                local first = mode._Rounds
                state.rolesReady = false
                PW.Call(mode, "Start")
                expect(mode._Rounds == first).to.beFalse()
                expect(state.rolesReady).to.beTrue()
                match().Abort("stale legacy round state test complete")
            end
        },
        {
            name = "Spawn wrapper: exactly one post-spawn signal follows synchronous base and loadout initialization",
            func = function()
                 ---@type string[]
                 local events = {}
                local notify = PW.Notify
                rawset(PW, "Notify", function(name, ply)
                    events[#events + 1] = name
                    expect(ply.initialized).to.beTrue()
                end)
                 local fake = { initialized = false,
                     ---@param self { initialized: boolean }
                     Spawn = function(self)
                    events[#events + 1] = "base-and-loadout"
                    self.initialized = true
                end }
                local ok, err = pcall(function() must(must(PW.MatchRules).Spawn)(fake --[[@as Player]]) end)
                rawset(PW, "Notify", notify)
                if not ok then error(err) end
                expect(events).to.deepEqual({ "base-and-loadout", "PW_PlayerSpawned" })
            end
        }
    }
}
