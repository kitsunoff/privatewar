-- Score events assist and match win (06-progression.md d.3; changes/planned/score-assist-matchwin.md). Pure cases
-- over plain damage, death and match result facts with plain player stand-ins; store cases over an injected award
-- edge; the XP case runs the real score_events registry, PW.Score._Award and the progression gain over fresh stores.
-- No bots, no real players.

local listenerId = "PW_Test_ScoreAssistMatchWin"

---Fails the case when a value is nil; returns it narrowed for the type checker.
---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.MatchAwardsLib
local function lib()
    return must(PW.MatchAwards)
end

---A player stand-in with a team (0: no team, everyone is an enemy) and a UserID.
---@param name string
---@param team integer
---@param userId? integer
---@return table
local function player(name, team, userId)
    return { name = name, team = team, userId = userId or 0, IsValid = function() return true end }
end

---@param a table
---@param b table
---@return boolean
local function isEnemy(a, b)
    return a ~= b and (a.team == 0 or a.team ~= b.team)
end

---@param state PW.MatchAwardsState
---@param attacker table?
---@param victim table
---@param amount number
---@param time number
local function damage(state, attacker, victim, amount, time)
    lib()._OnDamage(state, { attacker = attacker, victim = victim, amount = amount, time = time })
end

---@param state PW.MatchAwardsState
---@param time number
---@param killer table?
---@param victim table
---@param enemy? boolean defaults to true
---@return any[]
local function death(state, time, killer, victim, enemy)
    return lib()._Assists(state, {
        time = time, attacker = killer, victim = victim, enemy = enemy ~= false, maxHealth = 100
    }, isEnemy)
end

---@param list any[]
---@param value any
---@return boolean
local function has(list, value)
    for _, v in ipairs(list) do
        if v == value then return true end
    end
    return false
end

---@param log table[]
---@param players table[]
---@return PW.MatchAwardsStore
local function loggingStore(log, players)
    return lib()._NewStore({
        isEnemy = isEnemy,
        award = function(ply, id)
            log[#log + 1] = { ply, id }
            return true
        end,
        players = function() return players end,
        teamOf = function(ply) return ply.team end,
        userIdOf = function(ply) return ply.userId end
    })
end

---@param teams boolean
---@param winner any
---@param standings PW.Standing[]
---@return PW.MatchResult
local function result(teams, winner, standings)
    return { reason = "scorelimit", teams = teams, draw = winner == nil, winner = winner, standings = standings }
end

---A player stand-in the score module accepts (IsValid, Team, SetNW2Int) and the progression module ignores (no IsBot).
---@return Player
local function scoredPlayer()
    ---@type table<string, any>
    local fake = {}
    fake.IsValid = function() return true end
    fake.Team = function() return 0 end
    fake.SetNW2Int = function() end
    return fake --[[@as Player]]
end

---A human stand-in for the progression gain.
---@return Player
local function human()
    ---@type table<string, any>
    local fake = {}
    fake.IsValid = function() return true end
    fake.IsBot = function() return false end
    fake.SetNW2Int = function() end
    return fake --[[@as Player]]
end

---@return PW.ProgressionStore
local function progressionStore()
    local noop = function() end
    return must(PW.Progression)._NewStore({
        read = function() return nil end, publish = noop, notify = noop, sendDelta = noop, sendLevels = noop,
        sendSummary = noop, refresh = noop, isMedal = function() return false end, medalsOf = function() return nil end
    })
end

return {
    groupName = "PW score assist and match win",
    beforeEach = function(state)
        state.previousScore = PW._Score
        state.previousMode = PW.ActiveMode
        PW.ActiveMode = nil
        PW._Score = must(PW.Score)._NewStore()
    end,
    afterEach = function(state)
        hook.Remove("PW_ScoreEvent", listenerId)
        hook.Remove("PW_ScoreValue", listenerId)
        must(PW.Score)._Reset(PW._Score)
        PW._Score = state.previousScore
        PW.ActiveMode = state.previousMode
    end,
    cases = {
        {
            name = "Assist: damage at the threshold within the window earns an assist; below the threshold none",
            func = function()
                local state = lib()._NewState()
                local helper, weak, killer, victim = player("h", 1), player("w", 1), player("k", 1), player("v", 2)
                local threshold = lib().AssistFraction * 100
                damage(state, helper, victim, threshold, 10)
                damage(state, weak, victim, threshold - 1, 10)
                local assisters = death(state, 11, killer, victim)
                expect(has(assisters, helper)).to.beTrue()
                expect(has(assisters, weak)).to.beFalse()
            end
        },
        {
            name = "Assist: hits add up inside the window; hits older than the window do not count",
            func = function()
                local state = lib()._NewState()
                local a, b, killer, victim = player("a", 1), player("b", 1), player("k", 1), player("v", 2)
                local half = lib().AssistFraction * 100 / 2
                damage(state, a, victim, half, 10)
                damage(state, a, victim, half, 12)
                damage(state, b, victim, half * 4, 10)
                local assisters = death(state, 10 + lib().AssistWindow + 0.5, killer, victim)
                expect(#assisters).to.equal(0)
                damage(state, a, victim, half, 30)
                damage(state, a, victim, half, 31)
                expect(has(death(state, 30 + lib().AssistWindow, killer, victim), a)).to.beTrue()
            end
        },
        {
            name = "Assist: never to the killer or to the victim; self-damage records nothing",
            func = function()
                local state = lib()._NewState()
                local killer, victim = player("k", 1), player("v", 2)
                damage(state, killer, victim, 90, 10)
                damage(state, victim, victim, 90, 10)
                local assisters = death(state, 11, killer, victim)
                expect(#assisters).to.equal(0)
            end
        },
        {
            name = "Assist: a teammate of the victim earns none, also when the sides changed since the damage",
            func = function()
                local state = lib()._NewState()
                local mate, swapped, killer, victim = player("m", 2), player("s", 1), player("k", 1), player("v", 2)
                damage(state, mate, victim, 90, 10)
                damage(state, swapped, victim, 90, 10)
                swapped.team = 2
                expect(#death(state, 11, killer, victim)).to.equal(0)
            end
        },
        {
            name = "Assist: one per victim per player; the victim's ledger is cleared by the death",
            func = function()
                local state = lib()._NewState()
                local helper, killer, victim = player("h", 1), player("k", 1), player("v", 2)
                for i = 1, 5 do damage(state, helper, victim, 30, 10 + i * 0.1) end
                local first = death(state, 11, killer, victim)
                expect(#first).to.equal(1)
                expect(first[1]).to.equal(helper)
                expect(#death(state, 12, killer, victim)).to.equal(0)
            end
        },
        {
            name = "Assist: world deaths, suicides and teamkills give no assists",
            func = function()
                local state = lib()._NewState()
                local helper, mate, victim = player("h", 1), player("m", 2), player("v", 2)
                damage(state, helper, victim, 90, 10)
                expect(#death(state, 11, nil, victim, false)).to.equal(0)
                damage(state, helper, victim, 90, 20)
                expect(#death(state, 21, victim, victim, false)).to.equal(0)
                damage(state, helper, victim, 90, 30)
                expect(#death(state, 31, mate, victim, false)).to.equal(0)
            end
        },
        {
            name = "Assist: FFA, every other damager is an enemy; several assisters keep the order of their first hit",
            func = function()
                local state = lib()._NewState()
                local a, b, killer, victim = player("a", 0), player("b", 0), player("k", 0), player("v", 0)
                damage(state, b, victim, 40, 10)
                damage(state, a, victim, 40, 11)
                local assisters = death(state, 12, killer, victim)
                expect(#assisters).to.equal(2)
                expect(assisters[1]).to.equal(b)
                expect(assisters[2]).to.equal(a)
            end
        },
        {
            name = "Assist: forgetting a player drops it as a victim and as a damager",
            func = function()
                local state = lib()._NewState()
                local helper, killer, victim = player("h", 1), player("k", 1), player("v", 2)
                damage(state, helper, victim, 90, 10)
                lib()._Forget(state, helper)
                expect(#death(state, 11, killer, victim)).to.equal(0)
                damage(state, helper, victim, 90, 20)
                lib()._ClearVictim(state, victim)
                expect(#death(state, 21, killer, victim)).to.equal(0)
            end
        },
        {
            name = "Assist store: awards the assist event once per assister, bots included",
            func = function()
                ---@type table[]
                local log = {}
                local store = loggingStore(log, {})
                local helper, bot, killer, victim = player("h", 1), player("b", 1), player("k", 1), player("v", 2)
                bot.IsBot = function() return true end
                lib()._OnDamage(store.state, { attacker = helper, victim = victim, amount = 50, time = 1 })
                lib()._OnDamage(store.state, { attacker = bot, victim = victim, amount = 50, time = 1 })
                lib()._Death(store, { time = 2, attacker = killer, victim = victim, enemy = true, maxHealth = 100 })
                expect(#log).to.equal(2)
                expect(log[1][1]).to.equal(helper)
                expect(log[1][2]).to.equal("assist")
                expect(log[2][1]).to.equal(bot)
                expect(log[2][2]).to.equal("assist")
            end
        },
        {
            name = "Match win: every player of the winning team, bots included, and nobody else",
            func = function()
                local a, b, bot, c = player("a", 1), player("b", 2), player("bot", 1), player("c", 2)
                bot.IsBot = function() return true end
                ---@type table[]
                local log = {}
                local store = loggingStore(log, { a, b, bot, c })
                local tdm = result(true, 1, { { id = 1, score = 75 }, { id = 2, score = 61 } })
                local awarded = lib()._MatchEnd(store, tdm)
                expect(#awarded).to.equal(2)
                expect(#log).to.equal(2)
                expect(log[1][1]).to.equal(a)
                expect(log[1][2]).to.equal("match_win")
                expect(log[2][1]).to.equal(bot)
            end
        },
        {
            name = "Match win: FFA, the winner given as a player or as a saved UserID",
            func = function()
                local a, b = player("a", 0, 11), player("b", 0, 12)
                local players = { a, b }
                expect(lib()._MatchWinners(result(false, b, { { id = b, score = 30 }, { id = a, score = 3 } }), players,
                    function(p) return p.team end, function(p) return p.userId end)[1]).to.equal(b)
                local byId = lib()._MatchWinners(result(false, 11, { { id = 11, score = 30 } }), players,
                    function(p) return p.team end, function(p) return p.userId end)
                expect(#byId).to.equal(1)
                expect(byId[1]).to.equal(a)
            end
        },
        {
            name = "Match win: a draw and an aborted match (no result) award nothing",
            func = function()
                local a, b = player("a", 1), player("b", 2)
                ---@type table[]
                local log = {}
                local store = loggingStore(log, { a, b })
                expect(#lib()._MatchEnd(store, result(true, nil, { { id = 1, score = 5 }, { id = 2, score = 5 } })))
                    .to.equal(0)
                lib()._ResetStore(store)
                expect(#lib()._MatchEnd(store, nil)).to.equal(0)
                expect(#log).to.equal(0)
            end
        },
        {
            name = "Match win: round modes (roundlimit result) award the team holding the index at the end, once",
            func = function()
                local a, b = player("a", 2), player("b", 1)
                ---@type table[]
                local log = {}
                local store = loggingStore(log, { a, b })
                ---@type PW.MatchResult
                local rounds = {
                    reason = "roundlimit", teams = true, draw = false, winner = 2,
                    standings = { { id = 2, score = 6 }, { id = 1, score = 4 } }
                }
                expect(#lib()._MatchEnd(store, rounds)).to.equal(1)
                expect(#lib()._MatchEnd(store, rounds)).to.equal(0)
                expect(#log).to.equal(1)
                expect(log[1][1]).to.equal(a)
                lib()._ResetStore(store)
                expect(#lib()._MatchEnd(store, rounds)).to.equal(1)
            end
        },
        {
            name = "Events: assist and match_win are registered non-medal events and credit XP through score",
            func = function()
                local registry = must(PW.Registries.score_events)
                local assist = must(registry.Get("assist")) --[[@as PW.ScoreEvent]]
                local win = must(registry.Get("match_win")) --[[@as PW.ScoreEvent]]
                expect(assist.Points).to.equal(50)
                expect(win.Points).to.equal(500)
                expect(assist.Medal).to.beFalse()
                expect(win.Medal).to.beFalse()

                ---@type table[]
                local calls = {}
                hook.Add("PW_ScoreEvent", listenerId, function(_, id, points, xp)
                    calls[#calls + 1] = { id, points, xp }
                end)
                hook.Add("PW_ScoreValue", listenerId, function(_, id, points)
                    if id == "assist" then return points * 2 end
                end)
                local ply = scoredPlayer()
                local okAssist = must(PW.Score)._Award(PW._Score, registry, ply, "assist")
                local okWin = must(PW.Score)._Award(PW._Score, registry, ply, "match_win")
                expect(okAssist).to.beTrue()
                expect(okWin).to.beTrue()
                expect(must(PW.Score).Get(ply)).to.equal(600)
                expect(#calls).to.equal(2)
                expect(calls[1][1]).to.equal("assist")
                expect(calls[1][3]).to.equal(100)

                local progression = must(PW.Progression)
                local store, earner = progressionStore(), human()
                for _, call in ipairs(calls) do progression._OnScoreEvent(store, earner, call[1], call[2], call[3]) end
                expect(progression._GetState(store, earner).xp).to.equal(600)
            end
        }
    }
}
