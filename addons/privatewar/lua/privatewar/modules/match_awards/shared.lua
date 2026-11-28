-- Match awards module (06-progression.md d.3; changes/planned/score-assist-matchwin.md). Awards the MVP score
-- events "assist" and "match_win" through PW.Score.Award, so match score, XP, streak progress, popups and
-- challenges flow through the existing PW_ScoreEvent listeners. The rules are pure functions over plain facts here;
-- the server glue (init.lua) feeds them from PostEntityTakeDamage, PW_PlayerKilled and PW_MatchEnd.
--
-- Assist (lane decision, pending the maintainer's confirmation): a player who dealt at least AssistFraction of the
-- victim's max health within the last AssistWindow seconds before an enemy kill by another player earns one assist
-- for that death. Never the killer, never the victim (self-damage is not recorded), never a player who is not an
-- enemy of the victim when the victim dies (teammates, also after a side swap). World deaths, suicides and
-- teamkills have no assisters. The victim's ledger is cleared by the death and by a spawn.
--
-- Match win: at the first PW_MatchEnd with a result that is not a draw, every connected player of the winning team
-- (team modes, round modes included: the team index at the end) or the winning player (FFA; entity or saved UserID)
-- earns one "match_win". An abort ends the match without a result: nothing. Bots are awarded like humans.

MODULE.Name = "Match awards"

local lib = (rawget(PW, "MatchAwards") or {}) --[[@as PW.MatchAwardsLib]]
PW.MatchAwards = lib

lib.AssistWindow = 10
lib.AssistFraction = 0.25
lib.AssistMaxHits = 64

function lib._NewState()
    return { ledgers = {} }
end

---@param value any
---@return boolean
local function finitePositive(value)
    return isnumber(value) and value > 0 and value < math.huge
end

function lib._OnDamage(state, rec)
    local attacker, victim = rec.attacker, rec.victim
    if attacker == nil or victim == nil or attacker == victim or not finitePositive(rec.amount)
        or not isnumber(rec.time) then return end
    local ledger = state.ledgers[victim]
    if ledger == nil then
        ledger = { order = {}, hits = {} }
        state.ledgers[victim] = ledger
    end
    local hits = ledger.hits[attacker]
    if hits == nil then
        hits = {}
        ledger.hits[attacker] = hits
        ledger.order[#ledger.order + 1] = attacker
    end
    if #hits >= lib.AssistMaxHits then table.remove(hits, 1) end
    hits[#hits + 1] = { time = rec.time, amount = rec.amount }
end

---Damage of hits at most AssistWindow seconds before now.
---@param hits PW.MatchAwardsHit[]
---@param now number
---@return number
local function recentDamage(hits, now)
    local total = 0
    for _, hit in ipairs(hits) do
        local age = now - hit.time
        if age >= 0 and age <= lib.AssistWindow then total = total + hit.amount end
    end
    return total
end

function lib._Assists(state, ev, isEnemy)
    local victim, killer = ev.victim, ev.attacker
    local ledger = state.ledgers[victim]
    state.ledgers[victim] = nil
    ---@type any[]
    local assisters = {}
    if ledger == nil or not ev.enemy or killer == nil or killer == victim then return assisters end
    local maxHealth = finitePositive(ev.maxHealth) and ev.maxHealth or 100
    local needed = maxHealth * lib.AssistFraction
    for _, damager in ipairs(ledger.order) do
        if damager ~= killer and damager ~= victim and isEnemy(damager, victim)
            and recentDamage(ledger.hits[damager], ev.time) >= needed then
            assisters[#assisters + 1] = damager
        end
    end
    return assisters
end

function lib._ClearVictim(state, ply)
    state.ledgers[ply] = nil
end

---Drops a damager from one ledger.
---@param ledger PW.MatchAwardsLedger
---@param ply any
local function dropDamager(ledger, ply)
    if ledger.hits[ply] == nil then return end
    ledger.hits[ply] = nil
    for i = #ledger.order, 1, -1 do
        if ledger.order[i] == ply then table.remove(ledger.order, i) end
    end
end

function lib._Forget(state, ply)
    state.ledgers[ply] = nil
    for _, ledger in pairs(state.ledgers) do dropDamager(ledger, ply) end
end

---@param winner any
---@param ply any
---@param userIdOf PW.MatchAwardsIdFn
---@return boolean
local function isWinner(winner, ply, userIdOf)
    if isnumber(winner) then return userIdOf(ply) == winner end
    return ply == winner
end

function lib._MatchWinners(result, players, teamOf, userIdOf)
    ---@type any[]
    local winners = {}
    if not istable(result) then return winners end
    local match = result --[[@as PW.MatchResult]]
    ---@type any
    local winner = match.winner
    if match.draw == true or winner == nil then return winners end
    for _, ply in ipairs(players) do
        if match.teams == true then
            if isnumber(winner) and teamOf(ply) == winner then winners[#winners + 1] = ply end
        elseif isWinner(winner, ply, userIdOf) then
            winners[#winners + 1] = ply
        end
    end
    return winners
end

function lib._NewStore(opts)
    opts = opts or {}
    return {
        state = lib._NewState(),
        won = false,
        isEnemy = opts.isEnemy or function() return false end,
        award = opts.award or function() return false end,
        players = opts.players or function() return {} end,
        teamOf = opts.teamOf or function() return 0 end,
        userIdOf = opts.userIdOf or function() return 0 end
    }
end

function lib._Death(store, ev)
    local assisters = lib._Assists(store.state, ev, store.isEnemy)
    for _, ply in ipairs(assisters) do store.award(ply, "assist", { context = { victim = ev.victim } }) end
    return assisters
end

function lib._MatchEnd(store, result)
    if store.won then return {} end
    store.won = true
    local winners = lib._MatchWinners(result, store.players(), store.teamOf, store.userIdOf)
    for _, ply in ipairs(winners) do store.award(ply, "match_win") end
    return winners
end

function lib._ResetStore(store)
    store.state = lib._NewState()
    store.won = false
end
