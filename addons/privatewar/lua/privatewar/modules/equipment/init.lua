-- Server equipment owner. Applied entry identity, spend admission and inventory retirement live here.
local lib = PW.Equipment --[[@as PW.EquipmentLib]]
local module = MODULE

-- A new module generation cannot keep any live entitlement, delayed grant or inventory from the old one.
if PW._Equipment ~= nil and lib.Revoke ~= nil then
    for ply in pairs(PW._Equipment.players) do lib.Revoke(ply) end
end

include("privatewar/modules/equipment/sh_counts.lua")
include("privatewar/modules/equipment/sv_grenades.lua")
include("privatewar/modules/equipment/sv_native.lua")
include("privatewar/modules/equipment/sv_inventory.lua")
include("privatewar/modules/equipment/sv_refill.lua")
include("privatewar/modules/equipment/sv_restock.lua")

---@param ply Player
---@return PW.Loadout
local function defaultResolve(ply)
    local loadout = PW.Loadout
    if loadout == nil then return {} end
    return (loadout.Resolve(ply))
end

---@param ply Player
---@param slot string
---@param id string
---@param count integer
---@param index integer?
local function defaultPublish(ply, slot, id, count, index)
    if not IsValid(ply) or (index or 1) ~= 1 then return end
    if not isentity(ply) or ply:GetNW2String(lib._ItemKey(slot), "") ~= id then
        ply:SetNW2String(lib._ItemKey(slot), id)
    end
    if not isentity(ply) or ply:GetNW2Int(lib._CountKey(slot), 0) ~= count then
        ply:SetNW2Int(lib._CountKey(slot), count)
    end
end

---@return string
local function defaultPhase()
    local match = PW.Match
    return match ~= nil and match.GetPhase() or "LOBBY"
end

---@param ply Player
---@return boolean
local function defaultAlive(ply)
    return IsValid(ply) and ply:Alive()
end

function lib._NewStore(opts)
    opts = opts or {}
    return {
        players = setmetatable({}, { __mode = "k" }), plans = setmetatable({}, { __mode = "k" }),
        generation = setmetatable({}, { __mode = "k" }), blocked = setmetatable({}, { __mode = "k" }),
        life = setmetatable({}, { __mode = "k" }), changing = setmetatable({}, { __mode = "k" }),
        revoking = setmetatable({}, { __mode = "k" }),
        restock = setmetatable({}, { __mode = "k" }), stockpile = setmetatable({}, { __mode = "k" }),
        sent = setmetatable({}, { __mode = "k" }), pending = setmetatable({}, { __mode = "k" }),
        previous = setmetatable({}, { __mode = "k" }), throwing = setmetatable({}, { __mode = "k" }),
        lookup = opts.lookup or lib._Lookup, resolve = opts.resolve or defaultResolve,
        publish = opts.publish or defaultPublish, clock = opts.clock or CurTime, phase = opts.phase or defaultPhase,
        alive = opts.alive or defaultAlive, afterThrow = opts.afterThrow or lib._AfterThrow
    }
end

PW._Equipment = lib._NewStore()

---@return PW.EquipmentStore
local function store()
    return assert(PW._Equipment)
end

---@param ply Player
---@return boolean
local function roleAllows(ply)
    return PW.Ask("PW_CanUseLoadoutKind", ply, "equipment") ~= false
end

function lib._Playable(ply, strictObserver)
    local s = store()
    if not module:IsValid() or s.phase() ~= "LIVE" or not s.alive(ply) or s.blocked[ply] or s.changing[ply] then
        return false
    end
    if strictObserver or s.alive == defaultAlive then
        if ply.GetObserverMode ~= nil and ply:GetObserverMode() ~= OBS_MODE_NONE then return false end
        if ply.GetNW2Bool ~= nil and ply:GetNW2Bool("pw_spectating", false) then return false end
    end
    local intro = PW.MatchIntro
    return (intro == nil or not intro.Freezes(ply)) and roleAllows(ply)
end

function lib._UsableEntry(ply, slot, index)
    local s = store()
    if lib._EntryKey(slot, index) == nil or not lib._Playable(ply) then return nil end
    if s.players[ply] == nil then lib._Equip(ply) end
    return lib._Entry(ply, slot, index)
end

---@param used any
---@param undo any
local function undoUse(used, undo)
    if used == true and isfunction(undo) then pcall(undo) end
end

function lib._Spend(ply, _, entry, opts)
    local s, now = store(), store().clock()
    if entry.native or entry.busy or not lib._EntryCurrent(ply, entry) or not lib._CanUse(entry, now, lib.Cooldown) then
        return false
    end
    entry.busy = true
    local used, undo = PW.Call(entry.instance, "OnUse", ply, opts)
    local current = used ~= false and lib._Playable(ply) and lib._EntryCurrent(ply, entry) and store() == s
    if not current then
        undoUse(used, undo)
        entry.busy = nil
        if not entry.instance:IsValid() then lib._RetireEntry(ply, entry) end
        return false
    end
    local count = entry.count - 1
    local staged, ok, rollback = pcall(lib._StageAmmo, ply, entry, count)
    if not staged or not ok or not lib._EntryCurrent(ply, entry) then
        if rollback ~= nil then pcall(rollback) end
        undoUse(used, undo)
        entry.busy = nil
        return false
    end
    entry.count, entry.last, entry.busy = count, now, nil
    lib._SyncRestock(ply, entry)
    lib._Publish(ply, entry)
    return true
end

function lib.Use(ply, slot, opts, index)
    local entry = lib._UsableEntry(ply, slot, index)
    if entry == nil or entry.native or entry.busy or not lib._CanUse(entry, store().clock(), lib.Cooldown) then
        return false
    end
    if entry.weapon ~= nil then return lib._BotThrow(ply, slot, entry, opts) end
    return lib._Spend(ply, slot, entry, opts)
end

function lib._ClientUse(ply, slot, index, generation, ordinary)
    local entry = lib._UsableEntry(ply, slot, index)
    if entry == nil or entry.weapon ~= nil then return false end
    if generation ~= nil and generation ~= lib._Generation(ply) then return false end
    if ordinary and lib._Layout(ply) ~= 0 then return false end
    return lib._Spend(ply, slot, entry, nil)
end

local netLib = assert(PW.Net)
netLib.Receive("pw_equipment_use", { who = "any", phases = { "LIVE" }, rate = 4, maxLen = 1, owner = MODULE },
    function(ply, bits)
        if bits ~= 2 or lib._Layout(ply) ~= 0 then return end
        local slot = lib.Slots[net.ReadUInt(2)]
        if slot ~= nil then lib._ClientUse(ply, slot, nil, nil, true) end
    end)

netLib.Receive(lib._PositionNet, { who = "any", phases = { "LIVE" }, rate = 4, maxLen = 5, owner = MODULE },
    function(ply, bits)
        if bits ~= 33 then return end
        local position, generation = net.ReadUInt(1) + 1, net.ReadUInt(32)
        if generation == 0 or generation ~= lib._Generation(ply) or lib._Layout(ply) == 0 then return end
        local slot, index = lib.Position(ply, position)
        if slot ~= nil then lib._ClientUse(ply, slot, index, generation) end
    end)

---@param ply Player
---@param loadout PW.Loadout
---@param nativeReissue? PW.EquipmentNativeReissueToken
function MODULE:PW_LoadoutGiven(ply, loadout, nativeReissue)
    local s = store()
    if not istable(loadout) or not roleAllows(ply) then return end
    if s.phase() ~= "LIVE" or not IsValid(ply) or not s.alive(ply) then return end
    lib._Apply(ply, loadout)
    local request = { nativeReissue = lib._TakeNativeReissue(ply, loadout, nativeReissue) }
    s.pending[ply] = request
    timer.Simple(0, function()
        if store() ~= s or s.pending[ply] ~= request then return end
        s.pending[ply] = nil
        if s.phase() ~= "LIVE" or not IsValid(ply) or not s.alive(ply) then return end
        lib._GiveWeapons(ply)
        if request.nativeReissue ~= nil then lib._ReissueNative(ply, request.nativeReissue) end
    end)
end

---@param ply Player
local function endLife(ply)
    lib._DropRestock(ply)
    lib._Clear(ply)
    store().stockpile[ply] = nil
end

function MODULE:PW_MatchEnd()
    local s = store()
    for ply in pairs(s.players) do endLife(ply) end
    for ply in pairs(s.restock) do lib._DropRestock(ply) end
    table.Empty(s.pending)
    table.Empty(s.stockpile)
    table.Empty(s.life)
end

function MODULE:PW_RoundEnd()
    local s = store()
    for ply in pairs(s.players) do
        s.blocked[ply], s.pending[ply] = true, nil
        for _, entry in pairs(lib._Entries(ply) or {}) do lib._CancelRestock(ply, entry) end
        lib._PushView(ply)
    end
    table.Empty(s.pending)
end

function MODULE:PW_RoundPreparing()
    local s = store()
    for ply in pairs(s.players) do lib.Revoke(ply) end
end

function MODULE:PW_PlayerTeamChanged(ply)
    if not roleAllows(ply) then
        lib.Revoke(ply)
    elseif PW.Ask("PW_CanUseLoadoutKind", ply, "perks") == false then
        lib._DropRestock(ply)
    end
end

---@param pause boolean
local function pauseAll(pause)
    for ply in pairs(store().players) do
        for _, entry in pairs(lib._Entries(ply) or {}) do lib._PauseRestock(ply, entry, pause) end
    end
end

function MODULE:PW_IntroFreezeStart() pauseAll(true) end
function MODULE:PW_IntroFreezeEnd() pauseAll(false) end
function MODULE:PW_MatchStart() pauseAll(false) end

PW.HookFor(MODULE, "PlayerSwitchWeapon", function(_, ply, old, new)
    if IsValid(new) and lib._IsQuietGrant(ply, new:GetClass()) then return true end
    lib._Remember(ply, old, new)
end)
PW.HookFor(MODULE, "PlayerCanPickupWeapon", function(_, ply, wep)
    if IsValid(wep) and ply:Alive() and lib._NativePickupConflict(ply, wep) then return false end
end)
PW.HookFor(MODULE, "PlayerSpawn", function(_, ply) lib._OnSpawn(ply) end)
PW.HookFor(MODULE, "DoPlayerDeath", function(_, ply) lib._DropOnDeath(ply) end)
PW.HookFor(MODULE, "PostPlayerDeath", function(_, ply) endLife(ply) end)
PW.HookFor(MODULE, "PlayerDisconnected", function(_, ply) endLife(ply) end)
PW.HookFor(MODULE, "ShutDown", function(_) module:PW_MatchEnd() end)

local function retireModule()
    for ply in pairs(store().players) do lib.Revoke(ply) end
    module:PW_MatchEnd()
end

-- These stay callable when the ordinary module subscription has already been removed.
hook.Add("PW_EntityDisabled", "PW.Equipment.Cleanup", function(kind, id, definition)
    local s = store()
    if kind == "modules" and id == "equipment" then
        if definition == module then retireModule() end
    elseif kind == "equipment" then
        lib._DisableItem(definition)
    elseif kind == "wildcards" and (id == "double_lethal" or id == "double_tactical") then
        local layout = id == "double_lethal" and 1 or 2
        for ply, plan in pairs(s.plans) do
            if plan.layout == layout then lib.Revoke(ply) end
        end
    end
end)

hook.Add("PW_RegistriesLoaded", "PW.Equipment.RetireRemoved", function()
    if PW.Modules.Get("equipment") ~= module then retireModule() end
end)
