local lib, module = assert(PW.MatchIntro), MODULE

local function finish()
    lib._PendingAt = nil
    if lib._End < 0 then return end
    -- The phase transition owns release, even if a frame skips over the countdown deadline.
    lib._End = -1
    SetGlobal2Float(lib.EndKey, -1)
    assert(PW.Match)._NotifyDuringPhase("PW_IntroFreezeEnd", 1)
end

---@param store PW.MatchStore
local function update(store)
    local at = lib._PendingAt
    if at == nil or store.phase ~= "PREMATCH" or store.seq ~= lib._Sequence then return end
    local now = store.clock()
    if now < at then return end
    lib._PendingAt = nil
    if now >= store.endsAt then return end -- No start/end pair for a completely missed window.
    lib._End = store.endsAt
    SetGlobal2Float(lib.StartKey, at)
    SetGlobal2Float(lib.EndKey, lib._End)
    SetGlobal2Int(lib.SeqKey, store.seq)
    assert(PW.Match)._NotifyDuringPhase("PW_IntroFreezeStart", lib._End - at, 1)
end

---@param phase PW.PhaseName
---@param oldPhase PW.PhaseName
function MODULE:PW_PhaseChange(phase, oldPhase)
    finish()
    local store, mode = PW._Match, PW.ActiveMode --[[@as PW.Mode?]]
    if phase ~= "PREMATCH" or oldPhase ~= "PREMATCH" or not store.countdown or mode == nil then return end
    local now = store.clock()
    local duration = math.min(store.endsAt - now, tonumber(PW.Setting("match.introfreeze")) or 0)
    if duration <= 0 then return end
    lib._PendingAt, lib._Sequence = store.endsAt - duration, store.seq
    SetGlobal2Int(lib.RoundKey, 1)
    SetGlobal2String(lib.ModeKey, mode.Name or "")
    local ui = PW.UI
    local badge = ui ~= nil and ui.Monogram({ Name = mode.Name, Short = mode.Short }) or mode.Short
    SetGlobal2String(lib.BadgeKey, badge or "")
    SetGlobal2Bool(lib.FFAKey, mode.Teams == 0)
    update(store)
end

---@param ply Player
function lib._Spawning(ply)
    return PW._Match.introActors ~= nil and PW._Match.introActors.spawning == ply
end

function lib._Preparing()
    return PW._Match.introActors ~= nil and PW._Match.phase == "PREMATCH"
end

---@param ply Player
function lib._LockedActor(ply)
    local tx = PW._Match.introActors
    return tx ~= nil and PW._Match.phase == "PREMATCH" and (tx.actors[ply] == true or tx.spawning == ply)
end

local function ownersReady()
    return module:IsValid() and IsValid(PW.Modules.Get("match_rules")) and IsValid(PW.Modules.Get("lobby"))
        and IsValid(PW.Modules.Get("loadout")) and IsValid(PW.Modules.Get("teams"))
end

-- The round boundary reconciles quota first; after this snapshot later joins cannot enter the prepared roster.
function lib._PinRoster()
    local tx, manager = PW._Match.introActors, PW.BotsManager
    if tx == nil or not tx.preparing or not tx.managed then return end
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and (manager == nil or not manager.IsLeaving(ply)) then tx.actors[ply] = false end
    end
    tx.rostered = true
end

---@param store PW.MatchStore
function lib._TickActors(store)
    local mode, rules = PW.ActiveMode, PW.MatchRules
    if mode == nil or mode._IntroActors == nil or mode._IntroActors ~= mode.ClassName or rules == nil then return end
    if lib.Window() == nil or store.clock() >= store.endsAt then return end
    local tx = store.introActors
    if not ownersReady() then
        if tx ~= nil then assert(PW.Match).Abort("an intro actor owner became unavailable") end
        return
    end
    if tx == nil then
        tx = { actors = {}, preparing = true, managed = mode.TeamPolicy == "managed" }
        local cancel = mode._CancelFirst
        if cancel ~= nil then tx.cancel = function() cancel(mode) end end
        store.introActors = tx
        if PW.Teams ~= nil then PW.Teams._AssignInitial() end
        if #store.queue > 0 then return end
        if PW.Spawns ~= nil and IsValid(PW.Modules.Get("spawns")) then PW.Spawns._ResetLife() end
        PW.Call(mode, "_PrepareFirst")
        tx.preparing = false
        if #store.queue > 0 then return end
    elseif tx.managed then
        return -- Protected round rosters admit only at their existing round boundary.
    end
    local initial = not tx.scanned
    tx.scanned = true
    local players = initial and rules._InitialOrder() or player.GetAll()
    if initial then
        -- On a rotation, old bodies must not consume the new roster's spawn capacity.
        for _, ply in ipairs(players) do
            if #store.queue > 0 then return end
            if IsValid(ply) and ply:Alive() and ply:GetObserverMode() == OBS_MODE_NONE then
                ply:Spectate(OBS_MODE_ROAMING)
            end
        end
    end
    local manager = PW.BotsManager
    for _, ply in ipairs(players) do
        if #store.queue > 0 then return end
        local eligible = tx.managed and tx.actors[ply] == false or (not tx.managed and tx.actors[ply] == nil)
        if eligible and IsValid(ply) and (manager == nil or not manager.IsLeaving(ply))
            and (initial or ((ply:IsBot() or store.ready[ply]) and not assert(PW.Jip)._HoldLate(ply))) then
            if #store.queue > 0 then return end
            tx.spawning = ply
            local placed = rules._PrepareActor(ply)
            if #store.queue > 0 then return end
            if not placed or not IsValid(ply) or not ply:Alive() or ply:GetObserverMode() ~= OBS_MODE_NONE then
                assert(PW.Match).Abort("No safe spawn available for an intro participant")
                return
            end
            tx.actors[ply], tx.spawning = true, nil
        end
    end
end

---@param store PW.MatchStore
---@param ply Player
local function unspawn(store, ply)
    local jip = PW.Jip
    if jip == nil then return end
    local ok, err = pcall(jip._UnspawnActor, ply)
    if not ok then pcall(store.log, "intro actor cleanup failed: " .. tostring(err)) end
end

---@param destination string
function lib._LeaveActors(destination)
    local store = PW._Match
    local tx = store.introActors
    if tx == nil then return true end
    if destination == "LIVE" then
        finish()
        if store.abortReason ~= nil then return false end
        if not ownersReady() then
            assert(PW.Match).Abort("an intro actor owner became unavailable")
            return false
        end
        for ply, spawned in pairs(tx.actors) do
            if not spawned or not IsValid(ply) or not ply:Alive() or ply:GetObserverMode() ~= OBS_MODE_NONE then
                assert(PW.Match).Abort("a prepared actor lost its first life before LIVE")
                return false
            end
        end
        return true
    end
    finish()
    store.introActors = nil
    -- A disabled definition must still retire the private state it prepared.
    if tx.cancel ~= nil then
        local ok, err = pcall(tx.cancel)
        if not ok then pcall(store.log, "intro rollback failed: " .. tostring(err)) end
    end
    for ply, spawned in pairs(tx.actors) do if spawned then unspawn(store, ply) end end
    if tx.spawning ~= nil then unspawn(store, tx.spawning) end
    return true
end

PW.HookFor(module, "Tick", function() update(PW._Match) end)
local blockedActions = { "PlayerUse", "CanPlayerSuicide", "PlayerCanPickupWeapon", "PlayerCanPickupItem",
    "PlayerSwitchFlashlight" }
for _, name in ipairs(blockedActions) do
    PW.HookFor(module, name, function(_, ply) if lib._LockedActor(ply) then return false end end)
end
PW.HookFor(module, "PlayerDisconnected", function(_, ply)
    local tx = PW._Match.introActors
    if not lib._Preparing() or tx == nil or (tx.actors[ply] == nil and tx.spawning ~= ply) then return end
    tx.actors[ply] = nil
    if tx.managed then assert(PW.Match).Abort("a prepared round participant disconnected before LIVE") end
end)
