-- Match rules module, server glue (T-2.2). Thin wrappers around the pure rules in shared.lua. Only during LIVE:
--   DoPlayerDeath -> the notification PW_PlayerKilled(victim, attacker, dmg); the mode scores there (ScoreKill).
--   PlayerDeathThink -> a dead player respawns once the delay PW_RespawnDelay(ply) (asked on the first dead tick)
--     has passed and PW_CanRespawn(ply) is not false; the base think (respawn on a key press) is blocked.
--   Tick -> the same death think for every dead bot: the engine runs no PlayerDeathThink for a dead player bot.
--   PlayerSelectSpawn -> PW_SelectSpawn(ply): an entity or non-solid positional marker bypasses base selection;
--     false means exhaustion, nil keeps the base gamemode's choice for owners without a selector.
--   PlayerSpawn -> FFA players join lib.FreeTeam before GM:PlayerSpawn, which would make them spectators.
--   PW_MatchStart -> every player spawns for the match (FFA players in the free team first).
-- Kill counts are reset when PREMATCH turns into LIVE and when the lobby returns, like the score module's.

local lib = PW.MatchRules --[[@as PW.MatchRulesLib]]

---@param mode table?
---@return integer
local function teamCount(mode)
    if mode == nil then return 0 end
    local count = (mode --[[@as table<string, any>]]).Teams --[[@as any]]
    if not isnumber(count) or count < 0 then return 0 end
    return math.floor(count --[[@as number]])
end

---@return boolean
local function live()
    local match = PW.Match
    return match ~= nil and match.GetPhase() == "LIVE"
end

---@param ply Player
---@return boolean
local function leaving(ply)
    local bots = PW.BotsManager
    return bots ~= nil and bots.IsLeaving ~= nil and bots.IsLeaving(ply)
end

---@param point PW.SpawnPoint
---@return Entity?
local function placementMarker(point)
    local store = PW._MatchRules
    local marker = store.marker
    if marker == nil or not IsValid(marker) then
        marker = ents.Create("info_target")
        if not IsValid(marker) then return nil end
        marker:Spawn()
        store.marker = marker
    end
    marker:SetPos(point.pos)
    marker:SetAngles(Angle(0, point.yaw or 0, 0))
    return marker
end

function lib._Reserved(ply)
    ---@type Vector[]
    local positions = {}
    for owner, point in pairs(PW._MatchRules.points) do
        if owner ~= ply and IsValid(owner) then positions[#positions + 1] = point.pos end
    end
    return positions
end

---@param ply Player
---@param tx? PW.IntroActors
local function spawnCurrent(ply, tx)
    if tx == nil then return live() end
    local store = PW._Match
    return store.phase == "PREMATCH" and store.introActors == tx and tx.spawning == ply and #store.queue == 0
end

---@param ply Player
---@param tx? PW.IntroActors
local function spawnManaged(ply, tx)
    if not IsValid(ply) or leaving(ply) then return tx == nil end
    local store, match = PW._MatchRules, assert(PW.Match)
    local reason = match.GetAbortReason()
    if reason ~= nil or not spawnCurrent(ply, tx) then return false end
    local answer = PW.Ask("PW_SelectSpawn", ply)
    if answer == false or not spawnCurrent(ply, tx) or match.GetAbortReason() ~= reason then return false end
    local kind = lib._SpawnTarget(answer)
    if kind == "point" then
        local point = answer --[[@as PW.SpawnPoint]]
        if placementMarker(point) == nil then return false end
        store.points[ply] = point
    end
    store.managed[ply] = kind == "entity" and answer or true
    local ok, err = pcall(ply.Spawn, ply)
    local placed = store.points[ply] == nil
    store.managed[ply], store.points[ply] = nil, nil
    if not ok then error(err, 0) end
    if not IsValid(ply) then return tx == nil end
    if not spawnCurrent(ply, tx) or not ply:Alive() or match.GetAbortReason() ~= reason then return false end
    if not placed or (kind == "point" and (ply:GetObserverMode() ~= OBS_MODE_NONE
        or ply:GetPos():DistToSqr((answer --[[@as PW.SpawnPoint]]).pos) > 1)) then
        match.Abort("Engine did not place a participant at the reserved spawn")
        return false
    end
    if tx == nil then PW.Notify("PW_PlayerSpawned", ply) end
    return true
end

function lib.Spawn(ply)
    if live() then return spawnManaged(ply) end
    ply:Spawn()
    PW.Notify("PW_PlayerSpawned", ply)
    return true
end

function lib.SpawnAll(players)
    local match = assert(PW.Match)
    if not live() or match.GetAbortReason() ~= nil then return false end
    -- Previous-round bodies cannot block the side being reset. Do this before picking even the first slot.
    for _, ply in ipairs(players) do
        if IsValid(ply) and ply:Alive() and ply:GetObserverMode() == OBS_MODE_NONE then
            ply:Spectate(OBS_MODE_ROAMING)
        end
    end
    for _, ply in ipairs(players) do
        if not live() or match.GetAbortReason() ~= nil then return false end
        if IsValid(ply) and not leaving(ply) and not lib.Spawn(ply) then
            if live() and match.GetAbortReason() == nil then
                match.Abort("No safe spawn available for every participant")
            end
            return false
        end
    end
    return true
end

---Every player in join order (UserID), so standings with equal scores are deterministic.
---@return Player[]
local function sortedPlayers()
    local list = player.GetAll()
    table.sort(list, function(a, b) return a:UserID() < b:UserID() end)
    return list
end

---@param attacker Player
---@param victim Player
---@return boolean
local function isEnemy(attacker, victim)
    local check = PW.IsEnemy
    if check ~= nil then return check(attacker, victim) end
    return attacker ~= victim
end

---@param attacker Player
---@param dmg CTakeDamageInfo
---@return Weapon?
local function weaponOf(attacker, dmg)
    local ammo = rawget(PW, "WeaponAmmo") --[[@as PW.WeaponAmmoLib?]]
    if ammo ~= nil and ammo.DamageWeapon ~= nil then return (ammo.DamageWeapon(attacker, dmg)) end
    local inflictor = dmg:GetInflictor()
    if IsValid(inflictor) and inflictor:IsWeapon() then return inflictor --[[@as Weapon]] end
    return nil
end

---@param store PW.MatchRulesStore
local function reset(store)
    for ply in pairs(store.kills) do
        if IsValid(ply) then (ply --[[@as Player]]):SetNW2Int(lib._KillsKey, 0) end
    end
    for index in pairs(store.teamKills) do SetGlobal2Int(lib._TeamKillsKey .. index, 0) end
    store.kills, store.teamKills, store.respawnAt, store.points = {}, {}, {}, {}
    store.managed = {}
end

---@param weapon Weapon?
---@return boolean?
local function aiming(weapon)
    if weapon == nil or not IsValid(weapon) then return nil end
    local adapters = rawget(PW, "Adapters") --[[@as PW.AdaptersLib?]]
    if adapters == nil then return nil end
    ---@type any
    local ads = adapters.CallFor(weapon, "IsAiming", weapon)
    if type(ads) == "boolean" then return ads end
    return nil
end

---@param victim Player
---@param killer Player
---@param dmg CTakeDamageInfo
---@param weapon Weapon?
---@param headshot boolean
---@return table<string, any>
local function killContext(victim, killer, dmg, weapon, headshot)
    local streaks = PW.Streaks
    local streakKill = streaks ~= nil and streaks.IsDamage ~= nil and streaks.IsDamage()
    -- Older or disabled streak modules can identify damage without identifying the individual streak.
    local damageId = (streakKill and streaks ~= nil and rawget(streaks, "DamageStreakId") or nil)
        --[[@as (fun(): string?)?]]
    return {
        victim = victim, victimBot = victim:IsBot(), headshot = headshot,
        distance = killer:GetPos():Distance(victim:GetPos()) * 0.01905, ads = aiming(weapon),
        crouch = killer:Crouching(), airborne = not killer:IsOnGround(), explosive = dmg:IsDamageType(DMG_BLAST),
        streakKill = streakKill, streak = damageId ~= nil and damageId() or nil
    }
end

function lib.ScoreKill(victim, attacker, dmg)
    local isPlayer = IsValid(attacker) and attacker:IsPlayer()
    local killer = attacker --[[@as Player]]
    local headshot = victim:LastHitGroup() == HITGROUP_HEAD
    local events = lib._KillEvents({
        suicide = attacker == victim,
        player = isPlayer,
        enemy = isPlayer and isEnemy(killer, victim),
        headshot = headshot
    })
    if #events == 0 then return end
    local n = teamCount(PW.ActiveMode)
    local current = killer:Team()
    ---@type integer?
    local index = nil
    if current >= 1 and current <= n then index = current end
    local kills, teamKills = lib._Tally(PW._MatchRules, killer, index)
    killer:SetNW2Int(lib._KillsKey, kills)
    if index ~= nil then SetGlobal2Int(lib._TeamKillsKey .. index, teamKills or 0) end
    local score = PW.Score
    if score == nil then return end
    local weapon = weaponOf(killer, dmg)
    local opts = { weapon = weapon, context = killContext(victim, killer, dmg, weapon, headshot) }
    for _, id in ipairs(events) do score.Award(killer, id, opts) end
end

---@type Player[]
local noPlayers = {}

function lib.Check(mode, now, players)
    local started = mode._StartedAt
    if not isnumber(started) then return nil end
    local n = teamCount(mode)
    -- Team standings come from the team kills: the sorted player list (FFA only) is not built every tick (T-10.4).
    local list = players or (n == 0 and sortedPlayers() or noPlayers)
    return lib._Evaluate({
        standings = lib._Standings(n, PW._MatchRules, list),
        teams = n > 0,
        scorelimit = tonumber(mode:Setting("scorelimit")) or 0,
        timelimit = tonumber(mode:Setting("timelimit")) or 0,
        elapsed = now - started
    })
end

---Publishes the HUD's NW2 globals: the score key and the score limit of the running mode and no result yet.
---@param scoreKey string
---@param limit integer
local function publishHud(scoreKey, limit)
    SetGlobal2String(lib._ScoreKeyKey, scoreKey)
    SetGlobal2Int(lib._LimitKey, limit)
    SetGlobal2Int(lib._ResultWinnerKey, 0)
    SetGlobal2Bool(lib._ResultDrawKey, false)
    SetGlobal2Int(lib._ResultTeamsKey, 0)
end

---@param phase PW.PhaseName
---@param oldPhase PW.PhaseName
function MODULE:PW_PhaseChange(phase, oldPhase)
    if (phase == "LIVE" and oldPhase == "PREMATCH") or phase == "LOBBY" then reset(PW._MatchRules) end
    if phase == "PREMATCH" or phase == "LOBBY" then publishHud(lib._TeamKillsKey, 0) end
end

---@param result PW.MatchResult?
function MODULE:PW_MatchEnd(result)
    if result == nil then return end
    local winner, draw, teams = lib._ResultFields(result)
    SetGlobal2Int(lib._ResultWinnerKey, winner)
    SetGlobal2Bool(lib._ResultDrawKey, draw)
    SetGlobal2Int(lib._ResultTeamsKey, teams)
end

lib._InitialOrder = sortedPlayers

---@param ply Player
function lib._PrepareActor(ply)
    local tx = PW._Match.introActors
    if tx == nil or not spawnCurrent(ply, tx) then return false end
    local n = teamCount(PW.ActiveMode)
    if n == 0 then
        ply:SetTeam(lib.FreeTeam)
    elseif (ply:Team() < 1 or ply:Team() > n) and PW.Teams ~= nil then
        PW.Teams.PlaceLate(ply)
    end
    return spawnManaged(ply, tx)
end

---@param ply Player
local function activateActor(ply)
    if PW.Equipment ~= nil and IsValid(PW.Modules.Get("equipment")) then PW.Equipment._OnSpawn(ply) end
    if PW.Streaks ~= nil and IsValid(PW.Modules.Get("streaks")) then PW.Streaks._OnSpawn(ply) end
    if PW.Spawns ~= nil and IsValid(PW.Modules.Get("spawns")) then PW.Spawns._ProtectLife(ply) end
    -- Complete the already spawned life; never replay the native PlayerSpawn hook.
    if PW._Match.abortReason ~= nil or not IsValid(ply) then return end
    hook.Run("PlayerLoadout", ply)
    if PW._Match.abortReason == nil and IsValid(ply) then PW.Notify("PW_PlayerSpawned", ply) end
end

function MODULE:PW_MatchStart()
    publishHud(lib._HudScoreKey(PW.ActiveMode), lib._HudScoreLimit(PW.ActiveMode))
    local free = teamCount(PW.ActiveMode) == 0
    local players, tx = sortedPlayers(), PW._Match.introActors
    if tx == nil then
        if free then for _, ply in ipairs(players) do ply:SetTeam(lib.FreeTeam) end end
        lib.SpawnAll(players)
        return
    end
    ---@type Player[]
    local unstaged = {}
    for _, ply in ipairs(players) do
        if PW._Match.abortReason ~= nil then return end
        if not IsValid(ply) or leaving(ply) then continue end
        if tx.actors[ply] then
            activateActor(ply)
        elseif not assert(PW.Jip)._HoldLate(ply) and not tx.managed then
            if free then ply:SetTeam(lib.FreeTeam) end
            unstaged[#unstaged + 1] = ply
        end
    end
    if lib.SpawnAll(unstaged) and PW._Match.abortReason == nil then PW._Match.introActors = nil end
end

PW.HookFor(MODULE, "DoPlayerDeath", function(_, victim, attacker, dmg)
    if not live() then return end
    PW.Notify("PW_PlayerKilled", victim, attacker, dmg)
end)

PW.HookFor(MODULE, "EntityTakeDamage", function(_, target, dmg)
    local intro, isLive = PW.MatchIntro, live()
    local preparing = intro ~= nil and intro._Preparing()
    if not preparing and (not isLive or not target:IsPlayer()) then return end
    local attacker = (dmg --[[@as CTakeDamageInfo]]):GetAttacker()
    if preparing and intro ~= nil then
        if target:IsPlayer() and intro._LockedActor(target --[[@as Player]]) then return true end
        if IsValid(attacker) and attacker:IsPlayer() and intro._LockedActor(attacker --[[@as Player]]) then
            return true
        end
    end
    if not isLive or not target:IsPlayer() then return end
    if PW.Ask("PW_CanTakeDamage", target, attacker, dmg) == false then return true end
    -- Internal observation before the engine applies damage; listeners do not decide acceptance.
    hook.Run("_PW_PlayerDamageAccepted", target)
end)

---The death think of one dead player in LIVE: sets the respawn time on the first call, respawns once it is due.
---@param ply Player
local function deathThink(ply)
    if leaving(ply) then return end
    local store = PW._MatchRules
    local now = CurTime()
    if store.respawnAt[ply] == nil then
        local delay = PW.Ask("PW_RespawnDelay", ply)
        store.respawnAt[ply] = now + (isnumber(delay) and delay --[[@as number]] or lib._DefaultDelay)
    end
    if not lib._RespawnDue(now, store.respawnAt[ply]) or PW.Ask("PW_CanRespawn", ply) == false then return end
    if lib.Spawn(ply) or not live() then return end
    store.respawnAt[ply] = now + 1 -- A blocked respawn never retries every tick or ends the match.
end

PW.HookFor(MODULE, "PlayerDeathThink", function(_, ply)
    if not live() then return end
    deathThink(ply)
    return true
end)

-- Verified on the Deck: the engine runs no command for a dead player bot (no StartCommand, no PlayerPostThink), so
-- PlayerDeathThink never comes for it. The tick drives the same death think for every dead bot.
PW.HookFor(MODULE, "Tick", function()
    if not live() then return end
    -- Read at call time, not cached in a local, so a test can stub player.Iterator.
    local players = player.Iterator --[[@as fun(): (fun(): integer?, Player?)]]
    for _, ply in players() do
        local bot = ply --[[@as Player]]
        if not live() then break end
        if bot:IsBot() and not bot:Alive() then deathThink(bot) end
    end
end)

-- Base can kill players occupying the chosen entity on a forced selection, even outside LIVE.
PW.HookFor(MODULE, "IsSpawnpointSuitable", function(_, ply, point, force)
    if force then return GAMEMODE:IsSpawnpointSuitable(ply, point, false) end
end)

PW.HookFor(MODULE, "PlayerSelectSpawn", function(_, ply, transition)
    if transition then return end
    local store = PW._MatchRules
    local managed = store.managed[ply]
    if managed ~= nil then
        local point = store.points[ply]
        if point ~= nil then return placementMarker(point) or game.GetWorld() end
        return managed ~= true and managed or nil
    end
    if not live() then return end
    local jip = PW.Jip
    local parked = jip ~= nil and isentity(ply) and ply:GetNW2Bool(jip.NetBool)
    local withdrawing = leaving(ply)
    if not withdrawing and (parked or PW.Ask("PW_CanJoinInProgress", ply) == false) then return game.GetWorld() end
    local answer = not withdrawing and PW.Ask("PW_SelectSpawn", ply)
    local kind = lib._SpawnTarget(answer)
    if kind == "entity" then return answer end
    if kind == "point" then
        local point = answer --[[@as PW.SpawnPoint]]
        local marker = placementMarker(point)
        if marker ~= nil then store.points[ply] = point; return marker end
        answer = false
    end
    if answer ~= false then return end
    if jip == nil or jip._DeferBlockedSpawn == nil or not jip._DeferBlockedSpawn(ply) then
        local seq = PW.Phase._GetSeq()
        timer.Simple(0, function()
            if not IsValid(ply) or not live() or PW.Phase._GetSeq() ~= seq then return end
            ply:StripWeapons()
            ply:RemoveAllAmmo()
            ply:Spectate(OBS_MODE_ROAMING)
        end)
    end
    return game.GetWorld()
end)

PW.HookFor(MODULE, "PlayerDisconnected", function(_, ply)
    local store = PW._MatchRules
    store.points[ply], store.managed[ply] = nil, nil
    store.respawnAt[ply] = nil
end)

PW.HookFor(MODULE, "PlayerSpawn", function(_, ply)
    if not live() and not (PW.MatchIntro ~= nil and PW.MatchIntro._Spawning(ply)) then return end
    local store = PW._MatchRules
    store.respawnAt[ply] = nil
    if teamCount(PW.ActiveMode) == 0 and ply:Team() ~= lib.FreeTeam then ply:SetTeam(lib.FreeTeam) end
    local point = store.points[ply]
    if point == nil then return end
    store.points[ply] = nil
    ply:SetPos(point.pos)
    ply:SetEyeAngles(Angle(0, point.yaw or 0, 0))
end)
