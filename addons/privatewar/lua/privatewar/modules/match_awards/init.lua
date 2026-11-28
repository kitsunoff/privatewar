-- Match awards, server glue. Feeds the pure rules (shared.lua) from PostEntityTakeDamage (enemy damage in LIVE),
-- PW_PlayerKilled (fired by match_rules during LIVE only) and PW_MatchEnd (fired once when a match leaves LIVE: a
-- result from PW.Match.Finish, nil on an abort), and awards through PW.Score.Award. PW_MatchEnd runs before the
-- phase change to POSTMATCH, so the match win is in the progression summary. Everything is reset when the match
-- goes LIVE and when the lobby returns.

local lib = PW.MatchAwards --[[@as PW.MatchAwardsLib]]

---@param ply Player
---@param id string
---@param opts? PW.ScoreOpts
---@return boolean
local function defaultAward(ply, id, opts)
    local score = PW.Score
    if score == nil or not IsValid(ply) then return false end
    local ok = score.Award(ply, id, opts)
    return ok
end

---@param a Player
---@param b Player
---@return boolean
local function defaultIsEnemy(a, b)
    return IsValid(a) and IsValid(b) and a ~= b and PW.IsEnemy(a, b)
end

do -- a reload keeps the match state, the functions are new
    local previous = rawget(PW, "_MatchAwards") --[[@as PW.MatchAwardsStore?]]
    local store = lib._NewStore({
        isEnemy = defaultIsEnemy,
        award = defaultAward,
        players = function() return player.GetAll() end,
        teamOf = function(ply) return (ply --[[@as Player]]):Team() end,
        userIdOf = function(ply) return (ply --[[@as Player]]):UserID() end
    })
    if previous ~= nil then store.state, store.won = previous.state, previous.won end
    PW._MatchAwards = store
end

---@param ent any
---@return boolean
local function isPlayer(ent)
    return IsValid(ent) and ent:IsPlayer()
end

---@return boolean
local function live()
    local match = PW.Match
    return match ~= nil and match.GetPhase() == "LIVE"
end

---@param phase PW.PhaseName
---@param oldPhase PW.PhaseName
function MODULE:PW_PhaseChange(phase, oldPhase)
    if (phase == "LIVE" and oldPhase == "PREMATCH") or phase == "LOBBY" then lib._ResetStore(PW._MatchAwards) end
end

---@param victim Player
---@param attacker Entity
function MODULE:PW_PlayerKilled(victim, attacker)
    if not isPlayer(victim) then return end
    local killer = isPlayer(attacker) and attacker --[[@as Player]] or nil
    local enemy = killer ~= nil and killer ~= victim and PW.IsEnemy(killer, victim)
    -- Stand-ins of other modules' tests reach this listener too: read the max health only where it exists.
    local maxHealth = isfunction(victim.GetMaxHealth) and victim:GetMaxHealth() or 100
    lib._Death(PW._MatchAwards, {
        time = CurTime(), attacker = killer, victim = victim, enemy = enemy, maxHealth = maxHealth
    })
end

---@param result any
function MODULE:PW_MatchEnd(result)
    lib._MatchEnd(PW._MatchAwards, result)
end

PW.HookFor(MODULE, "PostEntityTakeDamage", function(_, victimArg, dmgArg, took)
    if not took or not live() then return end
    local victim = victimArg --[[@as Entity]]
    local attacker = (dmgArg --[[@as CTakeDamageInfo]]):GetAttacker()
    if not isPlayer(victim) or not isPlayer(attacker) or attacker == victim then return end
    if not PW.IsEnemy(attacker --[[@as Player]], victim --[[@as Player]]) then return end
    local maxHealth = math.max((victim --[[@as Player]]):GetMaxHealth(), 1)
    local amount = math.min((dmgArg --[[@as CTakeDamageInfo]]):GetDamage(), maxHealth)
    lib._OnDamage(PW._MatchAwards.state, { attacker = attacker, victim = victim, amount = amount, time = CurTime() })
end)

PW.HookFor(MODULE, "PlayerSpawn", function(_, ply)
    lib._ClearVictim(PW._MatchAwards.state, ply)
end)

PW.HookFor(MODULE, "PlayerDisconnected", function(_, ply)
    lib._Forget(PW._MatchAwards.state, ply)
end)
