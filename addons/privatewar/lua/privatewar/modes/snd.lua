-- Search and Destroy (02-modes.md d.8). The generic base owns the round loop; SND owns one round's facts only.
MODE.Name = "(BETA) Search and Destroy"
MODE._IntroActors = "snd"
MODE.Short = "S&D"
MODE.Description = "Plant or defuse one bomb. One life per round."
MODE.Base = "round_base"
MODE.Teams = 2
MODE.Dependencies = { objective_actions = { "collect", "hold", "plant", "defuse" },
    modules = { "bots_objectives", "snd", "lobby", "mapdata" } }
MODE.TeamPolicy = "managed"
MODE.BotQuotaPolicy = "rounds"
MODE.MapData = true
MODE.MapReadiness = true
MODE.RoundsToWin = 6
MODE.SwapSidesEvery = 3

function MODE:IntroSide(ply)
    if ply:Team() == 1 then return "Attack" end
    if ply:Team() == 2 then return "Defend" end
end

---@return PW.SNDLib
local function lib() return assert(PW.SND) end
---@param self table<string, any>
---@return PW.RoundBase
local function base(self)
    ---@type table<string, any>?
    local current = self.BaseClass
    ---@type table<table, true>
    local seen = {}
    while istable(current) and not seen[current] do
        local definition = current --[[@as table<string, any>]]
        if definition.ClassName == "round_base" then return definition --[[@as PW.RoundBase]] end
        seen[definition] = true
        current = definition.BaseClass --[[@as table<string, any>?]]
    end
    error("S&D has no pinned round_base definition")
end

---@param data any
---@return boolean, string?
function MODE:ValidateMapData(data) return lib().Validate(data) end

---@param mapName string
---@return boolean
function MODE:MapCandidate(mapName)
    return string.sub(string.lower(mapName), 1, 3) == "de_"
        and (PW.MapList == nil or not PW.MapList.IsJunk(mapName))
end

---@param self PW.SNDMode
---@return boolean
local function playing(self)
    return self._SND ~= nil and self._SND.phase ~= "resolved" and self._Rounds ~= nil
        and self._Rounds.phase == "round"
end

---@param self PW.SNDMode
local function activateMap(self)
    local lobby = assert(assert(PW.Match).Dependency("modules", "lobby"), "S&D needs the spectator policy owner")
    assert(lobby:IsValid() and assert(PW.Jip).RefreshSpectator ~= nil, "S&D needs the spectator policy owner")
    local data = assert(self._SNDMap, "S&D has no accepted preflight map") --[[@as PW.SNDMapData]]
    local valid, reason = lib().Validate(data)
    assert(valid, reason)
    lib().Activate(data) -- Final world safety check, never a new layout/definition lookup after acceptance.
end

function MODE:_PrepareFirst()
    activateMap(self --[[@as PW.SNDMode]])
    base(self)._PrepareFirst(self)
end

function MODE:Start()
    activateMap(self --[[@as PW.SNDMode]])
    if PW._Match.introActors == nil then
        base(self).Start(self)
    else
        local prepared = assert(self._SND, "S&D intro has no prepared round")
        lib().Physical(prepared)
        lib().Publish(prepared, true)
    end
end

---@param _round integer
---@param _swapped boolean
function MODE:PrepareRound(_round, _swapped)
    local previous = self._SND --[[@as PW.SNDState?]]
    if previous ~= nil then lib().Invalidate(previous) end
    local data = assert(self._SNDMap, "S&D has no pinned match map") --[[@as PW.SNDMapData]]
    local actors = lib().Roster()
    ---@type string[]
    local attackers = {}
    for _, actor in ipairs(actors) do if actor.team == 1 then attackers[#attackers + 1] = actor.id end end
    local carrier = #attackers > 0 and attackers[math.random(#attackers)] or nil
    -- Uniform per round, no memory of the previous round's site (maintainer decision 2026-11-28).
    local site = lib().PickAttackSite(data.sites, math.random)
    self._SND = lib().NewRound(data, actors, CurTime(), lib().NextGeneration(), carrier, site)
    lib().AssignDefenders(self._SND, math.random) -- One defender bot per site when there are two or more.
    lib().AdmitRoster(self._SND)
    if PW.MatchIntro == nil or not PW.MatchIntro._Preparing() then
        lib().Physical(self._SND)
        lib().Publish(self._SND, true)
    end
end

function MODE:PW_RoundStart()
    local state, rounds = self._SND, self._Rounds
    if state == nil or rounds == nil then return end
    state.deadline = rounds.roundTime > 0 and rounds.at + rounds.roundTime or math.huge
    lib().Publish(state, true)
end

---@param state PW.SNDState
local function awardCompletion(state)
    local completed = state.completed
    state.completed = nil -- Consume before score listeners can re-enter.
    local score = PW.Score
    if completed == nil or score == nil then return end
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:UserID() == completed.userId and lib().Identity(ply) == completed.id then
            score.Award(ply, completed.action == "plant" and "snd_plant" or "snd_defuse")
            return
        end
    end
end

---@param _timedOut boolean
---@return integer|false|nil, boolean
function MODE:RoundWinner(_timedOut)
    local state = self._SND --[[@as PW.SNDState?]]
    if state == nil then return false, false end
    local phase, carrier = state.phase, state.carrier
    local winner, defer = lib().Step(state, CurTime(), lib().Actors(state))
    lib().RefreshAttackSite(state, math.random) -- A new carrier after a drop draws the site again.
    awardCompletion(state)
    local changed = phase ~= state.phase or carrier ~= state.carrier
    if changed then
        lib().Invalidate(state)
        lib().Physical(state)
    end
    lib().Publish(state, changed)
    return winner, defer
end

---@param ply Player
function MODE:PW_PlayerSpawned(ply)
    local state = self._SND --[[@as PW.SNDState?]]
    if state == nil then return end
    local admitted = lib().Admit(state, lib().Identity(ply), ply:UserID())
    ply:SetNW2Bool("pw_snd_alive", admitted)
    if admitted then ply:Freeze(false) return end
    ply:StripWeapons()
    ply:Spectate(OBS_MODE_FIXED)
end

---@param ply Player
---@return integer|false
function MODE:PW_SelectLateTeam(ply)
    local state = self._SND --[[@as PW.SNDState?]]
    local member = state ~= nil and state.roster[lib().Identity(ply)] or nil
    if member == nil or member.userId ~= ply:UserID() or not member.connected or not member.alive then return false end
    return member.team
end

function MODE:PW_CanJoinInProgress() return false end
function MODE:PW_CanRespawn() return false end

---@param ply Player
---@return PW.SpectatorPolicy?
function MODE:PW_SpectatorPolicy(ply)
    local state = self._SND --[[@as PW.SNDState?]]
    if state == nil then return nil end
    local member = state.roster[lib().Identity(ply)]
    ---@type PW.SpectatorPolicy
    local policy = { restricted = true, eligible = {} }
    if member == nil or member.userId ~= ply:UserID() or not member.connected then return policy end
    if member.alive and ply:Alive() and ply:GetObserverMode() == OBS_MODE_NONE then return nil end
    for _, target in ipairs(player.GetAll()) do
        local other = state.roster[lib().Identity(target)]
        if target ~= ply and IsValid(target) and target:Alive() and other ~= nil and other.connected and other.alive
            and other.userId == target:UserID() and other.team == member.team and target:Team() == member.team then
            policy.eligible[target:UserID()] = true
        end
    end
    return policy
end

---@param ply Player
---@return PW.SpawnPoint|false
function MODE:PW_SelectSpawn(ply)
    local state = self._SND --[[@as PW.SNDState?]]
    if state == nil then return false end
    local spawns = assert(PW.Spawns)
    return assert(spawns.Pick)(ply, { first = true, all = false, sideOnly = true, safe = true,
        spawns = state.map.spawns }) or false
end

---@param victim? Player
---@param attacker? Entity
---@return boolean?
function MODE:PW_CanTakeDamage(victim, attacker)
    if not playing(self --[[@as PW.SNDMode]]) then return false end
    local state = self._SND --[[@as PW.SNDState]]
    if victim ~= nil then
        local member = state.roster[lib().Identity(victim)]
        if member == nil or not member.alive or member.userId ~= victim:UserID() then return false end
    end
    if attacker ~= nil and IsValid(attacker) and attacker:IsPlayer() then
        local shooter = attacker --[[@as Player]]
        local member = state.roster[lib().Identity(shooter)]
        if member == nil or not member.alive or member.userId ~= shooter:UserID() then return false end
    end
end

---@param bot Player?
---@param behavior string?
function MODE:PW_CanRunBotBehavior(bot, behavior)
    if not playing(self --[[@as PW.SNDMode]]) then return false end
    local hold = self._SND.interaction
    return hold == nil or bot == nil or behavior == nil or behavior == "objective" or hold.userId ~= bot:UserID()
end

function MODE:PW_CanUseLoadoutKind()
    local rounds = self._Rounds --[[@as PW.RoundState?]]
    return rounds ~= nil and (rounds.phase == "starting" or rounds.phase == "round")
end

---@param victim Player
---@param attacker Entity
---@param dmg CTakeDamageInfo
function MODE:PW_PlayerKilled(victim, attacker, dmg)
    local state = self._SND --[[@as PW.SNDState?]]
    if state == nil then return end
    lib().Invalidate(state, victim:UserID())
    local now = CurTime()
    local open = playing(self --[[@as PW.SNDMode]])
        and now < (state.phase == "planted" and state.fuse or state.deadline)
    local member = state.roster[lib().Identity(victim)]
    if open and member ~= nil and member.alive and member.userId == victim:UserID() then
        assert(PW.MatchRules).ScoreKill(victim, attacker, dmg)
    end
    lib().Death(state, lib().Identity(victim), victim:UserID(), lib().DropPoint(state, victim), now)
    victim:SetNW2Bool("pw_snd_alive", false)
    lib().Physical(state)
end

function MODE:PW_RoundEnd()
    local state = self._SND --[[@as PW.SNDState?]]
    if state ~= nil then lib().Invalidate(state) lib().Publish(state, true) end
    -- The engine freeze is intermission-only. Preparation and spawn release it for the next round.
    for _, ply in ipairs(player.GetAll()) do
        ply:Freeze(true)
        if PW.Equipment ~= nil and PW.Equipment.Revoke ~= nil then PW.Equipment.Revoke(ply) end
        if PW.Streaks ~= nil and PW.Streaks.EndEffects ~= nil then PW.Streaks.EndEffects(ply) end
    end
end

---@param team integer
---@return PW.BotObjective[]
function MODE:BotObjectives(team)
    local state = self._SND --[[@as PW.SNDState?]]
    return state ~= nil and lib().Objectives(state, team) or {}
end

---@param self PW.SNDMode
local function clearRound(self)
    local state = self._SND --[[@as PW.SNDState?]]
    if state ~= nil then lib().Invalidate(state) end
    self._SND = nil
    lib().ReleaseMap(self)
    for _, ply in ipairs(player.GetAll()) do ply:Freeze(false) ply:SetNW2Bool("pw_snd_alive", false) end
    lib().Clear()
end

function MODE:_CancelFirst()
    clearRound(self --[[@as PW.SNDMode]])
    base(self)._CancelFirst(self)
end

function MODE:Cleanup()
    clearRound(self --[[@as PW.SNDMode]])
    base(self).Cleanup(self)
end
