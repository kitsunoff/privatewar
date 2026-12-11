-- Progression, server glue (T-4.9; 06-progression.md d.1). The session state of every human player (total XP and XP
-- per weapon class, the shape T-4.10 stores), the listener of PW_ScoreEvent, the NW2 publication for the HUD and the
-- server views of the unlock checks. Storage and transfer (10 s deltas, join upload, levels for the client, match
-- summary) are sv_storage.lua. Engine edges (settings, NW2, notifications, net senders, the classes refresh) are
-- fields of the store, so the tests drive everything with fakes.
--
-- Notifications (no return value): PW_ProgressionXP(ply, xp, weaponClass?), PW_ProgressionLevelUp(ply, level,
-- oldLevel), PW_ProgressionWeaponLevelUp(ply, weaponClass, level, oldLevel).

local lib = PW.Progression --[[@as PW.ProgressionLib]]

include("privatewar/modules/progression/sv_storage.lua")
include("privatewar/modules/progression/sv_wallet.lua")
include("privatewar/modules/progression/sv_entitlements.lua")
include("privatewar/modules/progression/sv_pass_receipts.lua")
include("privatewar/modules/progression/sv_pacing.lua")

---@param ply Player
---@param level integer
---@param into integer
---@param need integer
local function defaultPublish(ply, level, into, need)
    ply:SetNW2Int(lib._KeyLevel, level)
    ply:SetNW2Int(lib._KeyInto, into)
    ply:SetNW2Int(lib._KeyNeed, need)
end

---@param eventId string
---@return boolean
local function defaultIsMedal(eventId)
    local event = lib._RegistryLookup("score_events", eventId)
    return event ~= nil and event.Medal == true
end

---The medals of this match from the medals module (T-4.11), nil when it is not loaded or not enabled.
---@param ply Player
---@return table<string, integer>?
local function defaultMedalsOf(ply)
    local medals = rawget(PW, "Medals") --[[@as PW.MedalsLib?]]
    if medals == nil or not isfunction(medals.Get) or rawget(PW, "_Medals") == nil then return nil end
    return medals.Get(ply)
end

---The running mode's id for the summary (PW.ActiveMode is kept until LOBBY), "" without one.
---@return string
local function defaultModeOf()
    local mode = rawget(PW, "ActiveMode") --[[@as PW.Entity?]]
    return mode ~= nil and isstring(mode.ClassName) and mode.ClassName or ""
end

local function noop() end

---@return table
local function weakKeys()
    return setmetatable({}, { __mode = "k" })
end

function lib._NewStore(opts)
    opts = opts or {}
    return {
        players = weakKeys(), pending = weakKeys(), batches = weakKeys(), matches = weakKeys(), uploaded = weakKeys(),
        unlocksUploaded = weakKeys(), passReceipts = weakKeys(), passReceiptOffers = weakKeys(),
        expiredReceiptOffers = weakKeys(), lastReceiptNonce = 0,
        sendPassReceipt = opts.sendPassReceipt or noop,
        canPayPassTier = opts.canPayPassTier or function() return false end,
        read = opts.read or function(id) return PW.Setting(id) end,
        publish = opts.publish or defaultPublish,
        notify = opts.notify or function(name, ...) PW.Notify(name, ...) end,
        sendDelta = opts.sendDelta or noop, sendLevels = opts.sendLevels or noop,
        sendSummary = opts.sendSummary or noop, refresh = opts.refresh or noop,
        isMedal = opts.isMedal or defaultIsMedal, medalsOf = opts.medalsOf or defaultMedalsOf,
        modeOf = opts.modeOf or defaultModeOf, core = opts.core,
        ownedActive = opts.ownedActive or function() return lib._OwnedActive() end
    }
end

do -- a reload keeps the sessions and the batching, the functions are new
    local previous = rawget(PW, "_Progression") --[[@as PW.ProgressionStore?]]
    local store = lib._NewStore(lib._LiveEdges())
    if previous ~= nil then
        store.players = previous.players
        store.pending = previous.pending or store.pending
        store.batches = previous.batches or store.batches
        store.matches = previous.matches or store.matches
        store.uploaded = previous.uploaded or store.uploaded
        store.unlocksUploaded = previous.unlocksUploaded or store.unlocksUploaded
        store.passReceipts = previous.passReceipts or store.passReceipts
        store.lastReceiptNonce = previous.lastReceiptNonce or 0
        store.expiredReceiptOffers = previous.expiredReceiptOffers or store.expiredReceiptOffers
        -- Old callbacks close over the old store. Retire their claims rather than running them after reload.
        for ply, offer in pairs(previous.passReceiptOffers or {}) do
            local expired = store.expiredReceiptOffers[ply] or {}
            expired[offer.claim], store.expiredReceiptOffers[ply] = true, expired
        end
        store.nextFlush = previous.nextFlush
    end
    PW._Progression = store
end

---@param store PW.ProgressionStore
---@param ply Player
---@return PW.ProgressionState
local function stateOf(store, ply)
    local state = store.players[ply]
    if state == nil then
        state = { xp = 0, weapons = {}, currency = 0, owned = {} }
        store.players[ply] = state
    end
    -- A session kept across a reload may predate the wallet and unlock fields.
    state.currency = state.currency or 0
    state.owned = state.owned or {}
    state.grants = state.grants or {}
    state.claims = state.claims or {}
    return state
end

lib._StateOf = stateOf

function lib._StoreParams(store)
    return lib._Params(store.read, store.core ~= nil and store.core() or nil)
end

---The account level, XP into it and XP to the next of a state (the floor of a migrated save included).
---@param params PW.ProgressionParams
---@param state PW.ProgressionState
---@return integer, integer, integer
local function playerLevel(params, state)
    return lib._PlayerLevel(params, state.xp, state.floor ~= nil and state.floor.level or nil)
end

---@param params PW.ProgressionParams
---@param state PW.ProgressionState
---@param weaponClass string
---@return integer
local function weaponLevel(params, state, weaponClass)
    local floor = state.floor ~= nil and state.floor.weapons[weaponClass] or nil
    local level = lib._WeaponLevel(params, state.weapons[weaponClass] or 0, weaponClass, floor)
    return level
end

---@param store PW.ProgressionStore
---@param ply Player
local function publishLevel(store, ply)
    local level, into, need = playerLevel(lib._StoreParams(store), stateOf(store, ply))
    store.publish(ply, level, into, need)
end

function lib._Level(store, ply)
    local level = playerLevel(lib._StoreParams(store), stateOf(store, ply))
    return level
end

function lib._WeaponLevelOf(store, ply, weaponClass)
    return weaponLevel(lib._StoreParams(store), stateOf(store, ply), weaponClass)
end

function lib._GetState(store, ply)
    return table.Copy(stateOf(store, ply)) --[[@as PW.ProgressionState]]
end

---@param value any
---@return number
local function sane(value)
    if not isnumber(value) then return 0 end
    local number = value --[[@as number]]
    if number ~= number or number < 0 or number == math.huge then return 0 end
    return math.floor(number)
end

function lib._SetState(store, ply, state)
    local source = istable(state) and state or {}
    local current = stateOf(store, ply)
    ---@type table<string, number>
    local weapons = {}
    local list = istable(source.weapons) and source.weapons or {}
    for class, xp in pairs(list --[[@as table<any, any>]]) do
        if isstring(class) and sane(xp) > 0 then weapons[class] = sane(xp) end
    end
    store.players[ply] = {
        xp = sane(source.xp), weapons = weapons,
        currency = lib._CheckXP(source.currency, lib.MaxCurrency) or 0,
        owned = lib._CheckOwned(source.owned, lib.MaxOwned), grants = current.grants, claims = current.claims,
        floor = lib._CheckFloor(source.floor, weapons), rested = lib._CheckRested(source.rested)
    }
    publishLevel(store, ply)
end

---@param store PW.ProgressionStore
---@param ply Player
---@param weaponClass string
---@param amount number
---@param params PW.ProgressionParams
---@return boolean levelled the weapon level grew
local function addWeapon(store, ply, weaponClass, amount, params)
    local state = stateOf(store, ply)
    local before = weaponLevel(params, state, weaponClass)
    state.weapons[weaponClass] = (state.weapons[weaponClass] or 0) + amount
    local after = weaponLevel(params, state, weaponClass)
    if after > before then store.notify("PW_ProgressionWeaponLevelUp", ply, weaponClass, after, before) end
    return after > before
end

function lib._PrepareXP(store, amount)
    local params = lib._StoreParams(store)
    return math.floor(sane(amount) * params.xpScale), params
end

-- No engine edges here: preparation resolves settings, and the caller has already committed the claim.
function lib._StageClaimXP(store, ply, scaled, params)
    local state = stateOf(store, ply)
    local before = playerLevel(params, state)
    lib._Track(store, ply, scaled, nil, before)
    lib._TrackSource(store, ply, lib.SourceRewards, scaled)
    state.xp = state.xp + scaled
    return before
end

function lib._NotifyClaimXP(store, ply, scaled, before, params)
    store.notify("PW_ProgressionXP", ply, scaled)
    local after = playerLevel(params, stateOf(store, ply))
    if after > before then store.notify("PW_ProgressionLevelUp", ply, after, before) end
    publishLevel(store, ply)
    if after > before then lib._LevelsChanged(store, ply) end
end

---Adds scaled XP to the player and, with a class, to the weapon. While the rested pool lasts the account part is
---doubled (sh_rested.lua; the weapon part is not) and the pool drains by the bonus. The gain joins the next delta and
---this match's record under its source; a level change resends the levels and re-checks the classes (T-4.10).
---@param store PW.ProgressionStore
---@param ply Player
---@param amount number
---@param weaponClass string?
---@param source string score event id or lib.SourceOther
---@param matchAward? boolean
local function gain(store, ply, amount, weaponClass, source, matchAward)
    local scaled, params = lib._PrepareXP(store, amount)
    if scaled <= 0 then return end
    lib._Track(store, ply, scaled, weaponClass)
    lib._TrackSource(store, ply, source, scaled)
    local state = stateOf(store, ply)
    local bonus, drain = lib._RestedBonus(state.rested or 0, scaled, params.matchXp)
    state.rested = (state.rested or 0) - drain
    lib._TrackRested(store, ply, bonus, drain)
    local before = playerLevel(params, state)
    state.xp = state.xp + scaled + bonus
    store.notify("PW_ProgressionXP", ply, scaled + bonus, weaponClass, matchAward == true)
    local after = playerLevel(params, state)
    if after > before then store.notify("PW_ProgressionLevelUp", ply, after, before) end
    local weaponUp = weaponClass ~= nil and addWeapon(store, ply, weaponClass, scaled, params)
    publishLevel(store, ply)
    if after > before or weaponUp then lib._LevelsChanged(store, ply) end
end

---The class of a valid weapon entity, nil otherwise.
---@param weapon Weapon?
---@return string?
local function classOf(weapon)
    if weapon == nil or not IsValid(weapon) then return nil end
    local class = weapon:GetClass()
    if isstring(class) and class ~= "" then return class end
    return nil
end

function lib._OnScoreEvent(store, ply, eventId, _, xp, weapon)
    -- Only a real Player earns: other score receivers (stand-ins without IsBot) are ignored.
    if not IsValid(ply) or not isfunction(ply.IsBot) or ply:IsBot() then return end
    if isstring(eventId) and store.isMedal(eventId) then lib._CountMedal(store, ply, eventId) end
    gain(store, ply, xp, classOf(weapon), isstring(eventId) and eventId ~= "" and eventId or lib.SourceOther, true)
end

function lib.GetState(ply)
    return lib._GetState(PW._Progression, ply)
end

function lib.SetState(ply, state)
    lib._SetState(PW._Progression, ply, state)
end

function lib.AddXP(ply, amount, weaponClass)
    gain(PW._Progression, ply, amount, weaponClass, lib.SourceOther)
end

-- Unlock checks (the public IsUnlocked, LockedOptions, AttachmentLimit and GetWeaponLevel are in shared.lua) --------

function lib._ViewOf(store, ply, lookup)
    local params = lib._StoreParams(store)
    local cap = store.read("loadout.maxattachments")
    local owned = nil
    if store.ownedActive() then
        owned = function(key) return lib._GetOwned(store, ply)[key] == true end
    end
    ---@type PW.ProgressionView
    local view = {
        level = lib._Level(store, ply),
        weaponLevel = function(weaponId) return lib._WeaponLevelOf(store, ply, weaponId) end,
        lookup = lookup, unlockAll = params.unlockAll, maxAttachments = isnumber(cap) and cap --[[@as number]] or 5,
        owned = owned,
        granted = function(key)
            local grants = stateOf(store, ply).grants
            return grants ~= nil and grants[key] ~= nil
        end
    }
    return (PW.Unlocks --[[@as PW.UnlocksLib]])._BindPolicy(view, ply)
end

-- Hooks --------------------------------------------------------------------------------------------------------------

---@param ply Player
---@param eventId string
---@param points number
---@param xp number
---@param weapon Weapon?
function MODULE:PW_ScoreEvent(ply, eventId, points, xp, weapon)
    lib._OnScoreEvent(PW._Progression, ply, eventId, points, xp, weapon)
end

PW.HookFor(MODULE, "PlayerInitialSpawn", function(_, ply)
    local player = ply --[[@as Player]]
    if IsValid(player) and not player:IsBot() then publishLevel(PW._Progression, player) end
end)
