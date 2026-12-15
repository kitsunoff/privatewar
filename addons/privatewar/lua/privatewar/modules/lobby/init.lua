-- Lobby rules, server glue (T-8.4; 08-lobby.md d.4). Thin wrappers around the pure decision in shared.lua:
--   PlayerInitialSpawn: a human joining during LIVE with lobby.joininprogress off is remembered as a spectator and
--     told to the client (NW2 bool). With the setting on, nothing happens here: the teams module places the player in
--     the smaller team on spawn and the bots manager kicks a bot of that team.
--   PlayerSpawn: a spectator is parked in roaming observer mode after the other PlayerSpawn listeners ran (the teams
--     module would otherwise have placed the player, the base gamemode would have spawned one).
--   PW_CanRespawn: false for a spectator, so a round or respawn rule never brings the player in.
--   PW_PhaseChange: entering LOBBY or PREMATCH releases every spectator; the match start spawns everybody.
--     Initial and returning LOBBY entry clean up every body (bots too) after the other listeners. PlayerSpawn uses
--     that same cleanup for later arrivals: no team, weapons or ammo, roaming observer, never another Spawn call.
-- Engine calls are fields of the store, so the tests drive everything with fakes.

local lib = PW.Jip --[[@as PW.JipLib]]

---@return PW.PhaseName
local function enginePhase()
    local match = PW.Match
    if match == nil then return "LOBBY" end
    return match.GetPhase()
end

---@return boolean
local function engineEnabled()
    return PW.Setting("lobby.joininprogress") ~= false
end

---@param ply Player
---@return boolean
local function engineIsHuman(ply)
    return not ply:IsBot()
end

---@param fn fun()
local function engineDefer(fn)
    timer.Simple(0, fn)
end

---@param ply Player
local function enginePark(ply)
    if not IsValid(ply) then return end
    ply:SetTeam(TEAM_SPECTATOR)
    ply:StripWeapons()
    ply:SetNoTarget(true)
    if assert(lib.RefreshSpectator)(ply) then return end
    ply:Spectate(OBS_MODE_ROAMING)
end

include("privatewar/modules/lobby/sv_spectator.lua")

---@param ply Player
local function engineUnpark(ply)
    if not IsValid(ply) then return end
    ply:UnSpectate()
    ply:SetNoTarget(false)
    ply:SetTeam(TEAM_UNASSIGNED)
end

---Common initial/returning lobby body state, independent of the base PlayerSpawn and without recursive spawning.
---@param ply Player
local function engineUnspawn(ply)
    if not IsValid(ply) then return end
    ply:SetTeam(TEAM_UNASSIGNED)
    ply:StripWeapons()
    ply:RemoveAllAmmo()
    ply:Spectate(OBS_MODE_ROAMING)
end

---@param ply Player
---@param spectating boolean
local function engineMark(ply, spectating)
    if IsValid(ply) then ply:SetNW2Bool(lib.NetBool, spectating) end
end

function lib._NewStore(opts)
    opts = opts or {}
    return {
        spectators = setmetatable({}, { __mode = "k" }),
        phase = opts.phase or enginePhase,
        enabled = opts.enabled or engineEnabled,
        isHuman = opts.isHuman or engineIsHuman,
        defer = opts.defer or engineDefer,
        park = opts.park or enginePark,
        unpark = opts.unpark or engineUnpark,
        mark = opts.mark or engineMark,
        players = opts.players or player.GetAll,
        unspawn = opts.unspawn or engineUnspawn
    }
end

PW._Jip = PW._Jip or lib._NewStore()
-- A store made by older code (pw_reload keeps it) gets the fields added since.
PW._Jip.players = PW._Jip.players or player.GetAll
-- Replace the old engine default on pw_reload too: it called Spawn, which would now re-enter lobby cleanup.
PW._Jip.unspawn = engineUnspawn

lib._UnspawnActor = engineUnspawn

---@param store PW.JipStore
---@param ply Player
local function rememberSpectator(store, ply)
    store.spectators[ply] = true
    store.mark(ply, true)
end

local owner = MODULE
function lib._DeferBlockedSpawn(ply)
    local store = PW._Jip
    if not owner:IsValid() or store.phase() ~= "LIVE" or not IsValid(ply) then return false end
    rememberSpectator(store, ply)
    return true -- The usual PlayerSpawn hook parks this player after engine initialization.
end

function lib._OnJoin(store, ply, late)
    local phase, tx = store.phase(), PW._Match.introActors
    if tx ~= nil and tx.actors[ply] ~= nil then return "normal" end -- Already admitted, possibly not spawned.
    if late or (phase == "PREMATCH" and tx ~= nil and tx.scanned) then phase = "LIVE" end
    local decision = lib._Decide({ phase = phase, enabled = store.enabled(), human = store.isHuman(ply) })
    if (tx ~= nil and tx.rostered) or (phase == "LIVE" and PW.Ask("PW_CanJoinInProgress", ply) == false) then
        decision = "spectate"
    end
    if decision == "spectate" then rememberSpectator(store, ply) end
    return decision
end

---@param ply Player
function lib._HoldLate(ply)
    if PW._Jip.spectators[ply] ~= nil then return true end
    if lib._OnJoin(PW._Jip, ply, true) ~= "spectate" then return false end
    enginePark(ply)
    return true
end

function lib.Admit(ply)
    local s = PW._Jip
    if not IsValid(ply) or s.spectators[ply] == nil then return false end
    s.spectators[ply] = nil
    s.mark(ply, false)
    s.unpark(ply)
    return true
end

function lib._OnSpawn(store, ply)
    if store.phase() == "LOBBY" then
        store.defer(function()
            if store.phase() == "LOBBY" then store.unspawn(ply) end
        end)
    end
    if store.spectators[ply] == nil then return false end
    store.defer(function()
        if store.spectators[ply] ~= nil then store.park(ply) end
    end)
    return true
end

function lib._CanRespawn(store, ply)
    return store.spectators[ply] == nil
end

function lib._OnPhase(store, phase)
    if not lib._ReleasesOn(phase) then return end
    for ply in pairs(store.spectators) do
        store.unpark(ply)
        store.mark(ply, false)
    end
    store.spectators = setmetatable({}, { __mode = "k" })
end

function lib._OnLobby(store, phase, oldPhase)
    if not lib._Unspawns(phase, oldPhase) then return 0 end
    local list = store.players()
    store.defer(function()
        if store.phase() ~= "LOBBY" then return end
        for _, ply in ipairs(list) do store.unspawn(ply) end
    end)
    return #list
end

---@param phase PW.PhaseName
---@param oldPhase? PW.PhaseName
function MODULE:PW_PhaseChange(phase, oldPhase)
    lib._OnPhase(PW._Jip, phase)
    lib._OnLobby(PW._Jip, phase, oldPhase)
end

---@param ply Player
---@return boolean?
function MODULE:PW_CanRespawn(ply)
    if lib._CanRespawn(PW._Jip, ply) then return nil end
    return false
end

---@param ply Player
PW.HookFor(MODULE, "PlayerInitialSpawn", function(_, ply)
    lib._OnJoin(PW._Jip, ply)
end)

---@param ply Player
---@param transition boolean?
---@return boolean
local function prematchBot(ply, transition)
    local intro = PW.MatchIntro
    return not transition and PW._Jip.phase() == "PREMATCH" and ply:IsBot()
        and not (intro ~= nil and intro._Spawning(ply))
end

PW.HookFor(MODULE, "PlayerSelectSpawn", function(_, ply, transition)
    -- Native quota creation otherwise puts each new bot on the same limited map starts as the last one.
    if prematchBot(ply, transition) then return game.GetWorld() end
end)

PW.HookFor(MODULE, "PlayerSpawn", function(_, ply, transition)
    local store = PW._Jip
    if prematchBot(ply, transition) then
        -- Park before the next native creation. The TeamBased base also keeps unassigned players spectators.
        store.unspawn(ply)
    end
    lib._OnSpawn(store, ply)
end)
