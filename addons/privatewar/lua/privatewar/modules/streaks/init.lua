-- Streaks module, server glue (T-4.6). Per-player state: the counter, the inventory of earned and unused streaks and
-- the streak set of the loadout. Score events in LIVE feed the counter (PW_ScoreEvent); death resets it unless
-- streaks.persist or the question PW_StreaksPersist keeps it; the inventory stays until the match ends. Use (the key
-- message, or a bot directly) takes a streak out of the inventory and makes a PW.Instance of it (OnEquip is the
-- activation) that ends after Duration. Engine calls are fields of the store, so the tests drive it with fakes.

local lib = PW.Streaks --[[@as PW.StreaksLib]]

include("privatewar/modules/streaks/sv_reveal.lua")
include("privatewar/modules/streaks/sv_ai.lua")
include("privatewar/modules/streaks/sv_ai_placement.lua")
include("privatewar/modules/streaks/sv_ai_fire.lua")
include("privatewar/modules/streaks/sv_specialist.lua")

---@param id string
---@return PW.Streak?
local function defaultLookup(id)
    local registries = rawget(PW, "Registries") --[[@as table<string, PW.Registry>?]]
    local registry = registries ~= nil and registries.streaks or nil
    if registry == nil then return nil end
    local def = registry.Get(id)
    if def == nil or not def:IsValid() then return nil end
    return def --[[@as PW.Streak]]
end

---@param ply Player
---@return PW.Loadout
local function defaultResolve(ply)
    local loadout = rawget(PW, "Loadout") --[[@as PW.LoadoutLib?]]
    if loadout == nil then return {} end
    return (loadout.Resolve(ply))
end

---@param ply Player
---@param key string
---@param value any
local function defaultPublish(ply, key, value)
    if not isentity(ply) or not IsValid(ply) then return end
    if isnumber(value) then
        ply:SetNW2Int(key, math.floor(value --[[@as number]]))
    else
        ply:SetNW2String(key, tostring(value))
    end
end

---@return string
local function defaultPhase()
    local match = rawget(PW, "Match") --[[@as PW.MatchLib?]]
    if match == nil then return "LOBBY" end
    return match.GetPhase()
end

function lib._NewStore(opts)
    opts = opts or {}
    return {
        players = setmetatable({}, { __mode = "k" }),
        depth = 0,
        lookup = opts.lookup or defaultLookup,
        resolve = opts.resolve or defaultResolve,
        publish = opts.publish or defaultPublish,
        phase = opts.phase or defaultPhase,
        alive = opts.alive or function(ply) return IsValid(ply) and ply:Alive() end,
        setting = opts.setting or function(key) return PW.Setting("streaks." .. key) end,
        persist = opts.persist or function(ply) return PW.Ask("PW_StreaksPersist", ply) == true end,
        read = opts.read or function() return net.ReadUInt(lib.WireBits) end
    }
end

PW._Streaks = PW._Streaks or lib._NewStore()
lib._Instances = lib._Instances or setmetatable({}, { __mode = "k" })

---@return PW.StreaksStore
local function store()
    return PW._Streaks --[[@as PW.StreaksStore]]
end

---@param s PW.StreaksStore
---@param ply Player
---@return PW.StreakPlayer
local function stateOf(s, ply)
    local st = s.players[ply]
    if st == nil then
        st = { progress = 0, inventory = {}, set = {} }
        s.players[ply] = st
    end
    return st
end

---@param s PW.StreaksStore
---@param ply Player
---@param st PW.StreakPlayer
local function publishAll(s, ply, st)
    local parked = st.specialistTrack
    s.publish(ply, lib.ProgressKey, parked and 0 or st.progress)
    s.publish(ply, lib.InventoryKey, parked and "" or lib._EncodeInventory(st.inventory))
    s.publish(ply, lib.SetKey, parked and "" or lib._EncodeSet(st.set))
end

---@param s PW.StreaksStore
---@param ply Player
---@param st PW.StreakPlayer
local function refreshSet(s, ply, st)
    local earn = s.setting("earn") == "score" and "score" or "kills"
    st.set = lib._Set(s.resolve(ply), s.lookup, earn)
    s.publish(ply, lib.SetKey, lib._EncodeSet(st.set))
end

function lib._OnSpawn(ply)
    local s = store()
    local perks = PW.Perks
    -- Staged match actors commit their real life here without another engine PlayerSpawn.
    if perks ~= nil and perks._InvalidateApplied ~= nil then perks._InvalidateApplied(ply) end
    if s.deathSnapshots ~= nil then s.deathSnapshots[ply] = nil end
    local last = s.players[ply]
    if last ~= nil then
        last.applied = nil
        lib._RetireSpecialist(ply)
    end
    if PW.Ask("PW_CanUseLoadoutKind", ply, "streaks") == false then return false end
    if s.phase() ~= "LIVE" then return false end
    local st = stateOf(s, ply)
    if not st.specialistTrack then refreshSet(s, ply, st) end
    publishAll(s, ply, st)
    return true
end

function MODULE:PW_LoadoutGiven(ply, applied)
    local s = store()
    if not istable(applied) or s.phase() ~= "LIVE" or s.specialistEnding then return end
    local st = stateOf(s, ply)
    local loadout = PW.Loadout
    local same = (loadout ~= nil and rawget(loadout, "SameApplied") or nil)
        --[[@as (fun(a: PW.Loadout, b: PW.Loadout): boolean)?]]
    if st.applied ~= nil and same ~= nil and same(st.applied, applied) then return end
    local parked = st.specialistTrack == true
    local specialist = lib._HasSpecialist(applied)
    if parked then
        lib._RetireSpecialist(ply)
        if s.players[ply] ~= st or st.applied ~= nil then return end
    end
    local classicAllowed = not specialist and PW.Ask("PW_CanUseLoadoutKind", ply, "streaks") ~= false
    if parked and not specialist and not classicAllowed then return end
    local current = table.Copy(applied)
    st.applied, st.specialistTrack = current, specialist
    if specialist or parked then st.progress = 0 end
    if specialist then
        st.set = {}
        publishAll(s, ply, st)
        lib._BeginSpecialist(ply, current)
    elseif classicAllowed then
        st.set = lib._Set(applied, s.lookup, s.setting("earn") == "score" and "score" or "kills")
        publishAll(s, ply, st)
    end
end

function lib._OnScore(ply, eventId, points, context)
    local s = store()
    if s.phase() ~= "LIVE" or s.specialistEnding then return {} end
    local fromStreak = s.depth > 0 or (istable(context) and context.streakKill == true)
    if not lib._Counts(s.setting("chain") == true, fromStreak) then return {} end
    local applied = s.players[ply]
    if applied ~= nil and applied.specialistTrack then
        lib._EarnSpecialist(ply, eventId, points)
        return {}
    end
    if PW.Ask("PW_CanUseLoadoutKind", ply, "streaks") == false then return {} end
    local gain = lib._Gain(s.setting("earn") == "score" and "score" or "kills", eventId, points)
    if gain <= 0 then return {} end
    local st = stateOf(s, ply)
    if #st.set == 0 and st.applied == nil then refreshSet(s, ply, st) end
    local before = st.progress
    st.progress = before + gain
    local earned = lib._Crossed(st.set, before, st.progress)
    for _, id in ipairs(earned) do lib._Push(st.inventory, id, lib.MaxInventory) end
    s.publish(ply, lib.ProgressKey, st.progress)
    if #earned > 0 then s.publish(ply, lib.InventoryKey, lib._EncodeInventory(st.inventory)) end
    return earned
end

function lib.SnapshotDeath(ply)
    local s = store()
    local st = s.players[ply]
    if st ~= nil and st.specialistTrack then return false end
    s.deathSnapshots = s.deathSnapshots or setmetatable({}, { __mode = "k" })
    if s.deathSnapshots[ply] ~= nil then return s.deathSnapshots[ply] end
    local persist = s.setting("persist") == true or s.persist(ply)
    local perks = rawget(PW, "Perks") --[[@as PW.PerksLib?]]
    if perks ~= nil and #perks.Get(ply) > 0 then s.deathSnapshots[ply] = persist end
    return persist
end

function lib._OnDeath(ply)
    local s = store()
    local st = s.players[ply]
    if st == nil then return end
    if st.specialistTrack then
        lib._RetireSpecialist(ply)
        return
    end
    local persist = lib.SnapshotDeath(ply)
    st.progress = lib._AfterDeath(st.progress, persist)
    s.publish(ply, lib.ProgressKey, st.progress)
end

function lib._Clear(ply)
    local s = store()
    if s.deathSnapshots ~= nil then s.deathSnapshots[ply] = nil end
    if s.players[ply] == nil then return end
    lib._RetireSpecialist(ply)
    s.players[ply] = nil
    publishAll(s, ply, { progress = 0, inventory = {}, set = {} })
end

function lib._Reset()
    for ply in pairs(store().players) do lib._Clear(ply) end
end

function lib.Progress(ply)
    local st = store().players[ply]
    return st ~= nil and not st.specialistTrack and st.progress or 0
end

function lib.Inventory(ply)
    local st = store().players[ply]
    return st ~= nil and not st.specialistTrack and st.inventory or {}
end

function lib.Set(ply)
    local st = store().players[ply]
    return st ~= nil and not st.specialistTrack and st.set or {}
end

function lib.Give(ply, id)
    if PW.Ask("PW_CanUseLoadoutKind", ply, "streaks") == false then return false end
    local s = store()
    if s.lookup(id) == nil then return false end
    local st = stateOf(s, ply)
    if st.specialistTrack then return false end
    lib._Push(st.inventory, id, lib.MaxInventory)
    s.publish(ply, lib.InventoryKey, lib._EncodeInventory(st.inventory))
    return true
end

---@param inst PW.StreakInstance
local function finish(inst)
    lib._Instances[inst] = nil
    inst:Remove()
end

function lib.EndEffects(ply)
    for inst in pairs(lib._Instances) do
        if inst._Owner == ply then finish(inst) end
    end
    lib._RemoveEffects(ply)
end

function lib.Revoke(ply)
    lib.EndEffects(ply)
    lib._Clear(ply)
end

---Makes the activation instance and ends it after Duration.
---@param ply Player
---@param def PW.Streak
---@param plan? table
---@return boolean
local function activate(ply, def, plan)
    local source = def
    if plan ~= nil then
        -- The bridge installs data before construction without changing the registered definition.
        source = setmetatable({ IsValid = function()
            return not isfunction(def.IsValid) or def:IsValid()
        end, OnEquip = function(self, owner)
            self.Activation, self._Definition, self.OnEquip = plan, def, def.OnEquip
            PW.Call(self, "OnEquip", owner)
        end }, { __index = def }) --[[@as PW.Streak]]
    end
    local inst = PW.Instance(source, ply) --[[@as PW.StreakInstance]]
    if not inst:IsValid() then inst:Remove() return false end
    lib._Instances[inst] = true
    local duration = tonumber(def.Duration) or lib.DefaultDuration
    inst:Timer(math.max(0, duration), 1, function(self) finish(self --[[@as PW.StreakInstance]]) end)
    return true
end

---@type table<Player, true>
local activating = setmetatable({}, { __mode = "k" })

---@param ply Player
---@param id string
---@return boolean
local function use(ply, id)
    if PW.Ask("PW_CanUseLoadoutKind", ply, "streaks") == false then return false end
    local s = store()
    if s.phase() ~= "LIVE" or not s.alive(ply) then return false end
    -- Starting a new streak can attack without a user command; keep the held inventory until play opens.
    local intro = PW.MatchIntro
    if intro ~= nil and intro.Freezes(ply) then return false end
    local st = s.players[ply]
    local index = st ~= nil and lib._Find(st.inventory, id) or nil
    if st == nil or st.specialistTrack or index == nil then return false end
    local def = s.lookup(id)
    if def == nil then return false end
    local plan = nil
    if def.Prepare ~= nil then
        plan = PW.Call(def, "Prepare", ply)
        if not istable(plan) then
            if PW.Devices ~= nil then
                PW.Devices.Feedback(ply, def.AIFlight and "NO FLIGHT PATH - AIM AT AN OPEN AREA"
                    or "DEPLOYMENT BLOCKED - FIND CLEAR LEVEL GROUND")
            end
            return false
        end
    end
    if s.players[ply] ~= st or st.specialistTrack or st.inventory[index] ~= id then return false end
    if not activate(ply, def, plan) then return false end
    table.remove(st.inventory, index)
    if s.players[ply] == st and not st.specialistTrack then
        s.publish(ply, lib.InventoryKey, lib._EncodeInventory(st.inventory))
    end
    return true
end

function lib.Use(ply, id)
    if activating[ply] then return false end
    activating[ply] = true
    local ok, result = pcall(use, ply, id)
    activating[ply] = nil
    if not ok then print("[PW] streak activation failed: " .. tostring(result)) return false end
    if result then PW.Notify("PW_StreakActivated", ply, id) end
    return result
end

function lib.Ready(bot)
    if PW.Ask("PW_CanUseLoadoutKind", bot, "streaks") == false then return nil end
    local s = store()
    local st = s.players[bot]
    if st == nil or st.specialistTrack then return nil end
    for _, id in ipairs(st.inventory) do
        local def = s.lookup(id)
        if def ~= nil and (def.BotShouldUse == nil or PW.Call(def, "BotShouldUse", bot) == true) then
            if s.players[bot] == st and not st.specialistTrack then return id end
            return nil
        end
    end
    return nil
end

function lib.IsDamage()
    return store().depth > 0
end

function lib.DamageStreakId()
    local s = store()
    return s.depth > 0 and s.damageId or nil
end

---@param id string?
---@param fn fun(...: any)
---@param ... any
local function runDamage(id, fn, ...)
    local s = store()
    local previous = s.damageId
    s.damageId = id or previous
    s.depth = s.depth + 1
    local ok, err = pcall(fn, ...)
    s.depth = s.depth - 1
    s.damageId = previous
    if not ok then print("[PW] streaks: streak damage failed: " .. tostring(err)) end
end

---@param source string|fun(...: any)
---@param ... any
local function streakDamage(source, ...)
    if type(source) == "string" then
        runDamage(source, ...)
    else
        runDamage(nil, source, ...)
    end
end

lib.StreakDamage = streakDamage --[[@as PW.StreakDamageFn]]

function lib._Receive(ply)
    local s = store()
    local st = s.players[ply]
    if st == nil or st.specialistTrack then return false end
    local index = s.read()
    local id = st.inventory[index]
    if id == nil then return false end
    return (lib.Use --[[@as fun(ply: Player, id: string): boolean]])(ply, id)
end

function lib._RegisterNet(owner)
    local netLib = assert(PW.Net)
    netLib.Receive(lib.NetName, { who = "any", phases = { "LIVE" }, rate = 4, maxLen = 1, owner = owner or MODULE },
        function(ply) lib._Receive(ply) end)
end

lib._RegisterNet()

function MODULE:PW_ScoreEvent(ply, eventId, points, _xp, _weapon, context)
    for _, id in ipairs(lib._OnScore(ply, eventId, points, context)) do PW.Notify("PW_StreakEarned", ply, id) end
end

function MODULE:PW_PhaseChange(phase, oldPhase)
    if phase == "LIVE" and oldPhase == "PREMATCH" then
        store().specialistEnding = false
        lib._Reset()
    elseif phase == "LOBBY" then
        store().specialistRound = nil
    end
end

function MODULE:PW_MatchEnd()
    store().specialistEnding, store().specialistRound = true, nil
    for inst in pairs(lib._Instances) do finish(inst) end
    lib._Reset()
    local reveal = PW._Reveal
    if reveal ~= nil then reveal.jams = {} end
end

function MODULE:PW_RoundPreparing()
    lib._SpecialistBoundary("preparing")
    for inst in pairs(lib._Instances) do finish(inst) end
    lib._ResetEffects()
end

function MODULE:PW_RoundEnd() lib._SpecialistBoundary("intermission") end
function MODULE:PW_RoundStart() lib._SpecialistBoundary("open") end

function MODULE:PW_PlayerTeamChanged(ply)
    if ply ~= nil then lib._RetireSpecialist(ply) end
    lib._ResetEffects()
end

PW.HookFor(MODULE, "PlayerSpawn", function(_, ply)
    lib._OnSpawn(ply)
end)

PW.HookFor(MODULE, "PostPlayerDeath", function(_, ply)
    lib._OnDeath(ply)
end)

PW.HookFor(MODULE, "PlayerDisconnected", function(_, ply)
    lib.Revoke(ply)
end)
