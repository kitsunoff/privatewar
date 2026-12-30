-- Server-only refill capabilities. Opaque references are resolved against current inventory at every boundary.
local lib = PW.Equipment --[[@as PW.EquipmentLib]]
local module = MODULE
local maxOpportunityAge = 1

---@class PW.EquipmentRefFacts
---@field owner Player
---@field slot string
---@field index integer
---@field generation integer
---@field store PW.EquipmentStore

---@class PW.EquipmentReceipt
---@field ref PW.EquipmentEntryRef
---@field key string
---@field evidence table
---@field untilTime number

---@type table<PW.EquipmentEntryRef, PW.EquipmentRefFacts>
local refs = setmetatable({}, { __mode = "k" })
---@type table<PW.EquipmentLiveEntry, PW.EquipmentEntryRef>
local entryRefs = setmetatable({}, { __mode = "kv" })
-- One private marker on the server-provided receipt, not an unbounded source-side history.
local issued = {}

---@param n any
---@param max integer
---@return boolean
local function integral(n, max)
    return isnumber(n) and n > 0 and n <= max and n % 1 == 0
end

---@param instance PW.Instance
---@return boolean
local function active(instance)
    return istable(instance) and PW._Instances.live[instance] == true and instance:IsValid()
end

function lib.EntryRef(ply, slot, index)
    local s = assert(PW._Equipment)
    if s.blocked[ply] then return nil end
    local entry = lib._Entry(ply, slot, index)
    local generation = lib._Generation(ply)
    if entry == nil or generation == nil or not lib._EntryCurrent(ply, entry) then return nil end
    local ref = entryRefs[entry]
    if ref ~= nil then return ref end
    ref = {}
    entryRefs[entry] = ref
    refs[ref] = { owner = ply, slot = slot, index = entry.index, generation = generation, store = s }
    return ref
end

---@param ref PW.EquipmentEntryRef
---@param owner Player
---@return PW.EquipmentLiveEntry?, PW.EquipmentRefFacts?
local function resolve(ref, owner)
    local facts = refs[ref]
    if facts == nil or facts.owner ~= owner or facts.store ~= PW._Equipment or facts.store.blocked[owner]
        or facts.generation ~= lib._Generation(owner) then return nil end
    local entry = lib._Entry(owner, facts.slot, facts.index)
    if entry == nil or not lib._EntryCurrent(owner, entry) or entryRefs[entry] ~= ref then return nil end
    return entry, facts
end

---@param owner Player
---@param entry PW.EquipmentLiveEntry
---@param ref PW.EquipmentEntryRef
---@param sourceActive fun(): boolean
---@return boolean
local function admissible(owner, entry, ref, sourceActive)
    local matchState = PW._Match
    return lib._Playable(owner, true) and (matchState.phase ~= "LIVE" or matchState.abortReason == nil)
        and sourceActive() and resolve(ref, owner) == entry and entry.refillable and entry.count < entry.cap
end

---@param owner Player
---@param entry PW.EquipmentLiveEntry
---@param ref PW.EquipmentEntryRef
---@param sourceActive fun(): boolean
---@param authorize fun(ref: PW.EquipmentEntryRef, evidence: any): number?
---@param bound integer
---@param evidence table
---@return integer, string
local function restore(owner, entry, ref, sourceActive, authorize, bound, evidence)
    if not admissible(owner, entry, ref, sourceActive) then return 0, "inactive" end
    local approved, amount = pcall(authorize, ref, evidence)
    if not approved or not integral(amount, bound) then return 0, "unauthorized" end
    if not admissible(owner, entry, ref, sourceActive) then return 0, "stale" end
    local delta = math.min(amount --[[@as integer]], entry.cap - entry.count)
    local ok, rollback = lib._StageAmmo(owner, entry, entry.count + delta, true, true)
    if not ok then return 0, "mirror" end
    if not admissible(owner, entry, ref, sourceActive) then
        if rollback ~= nil then rollback() end
        return 0, "stale"
    end
    entry.count = entry.count + delta
    return delta, "restored"
end

---@param owner Player
---@param instance PW.Instance
---@param policy PW.EquipmentRefillPolicy
---@param s PW.EquipmentStore
---@return PW.EquipmentRefillHandle
local function makeHandle(owner, instance, policy, s)
    local bound, authorize = policy.max, policy.authorize
    local retired = false
    local life = s.life[owner] or {}
    s.life[owner] = life
    local function sourceActive()
        return not retired and module:IsValid() and s == PW._Equipment and s.life[owner] == life and active(instance)
    end
    ---@type table<string, PW.EquipmentOpportunity>
    local pending = setmetatable({}, { __mode = "v" })
    ---@type table<PW.EquipmentOpportunity, PW.EquipmentReceipt>
    local receipts = setmetatable({}, { __mode = "k" })
    local handle = {}

    function handle:Retire()
        retired = true
        table.Empty(pending)
        table.Empty(receipts)
    end

    function handle:Issue(ref, evidence)
        if not sourceActive() or not istable(evidence) or rawget(evidence, issued) ~= nil then return nil end
        local entry = resolve(ref, owner)
        if entry == nil or entry.busy or not entry.refillable or entry.count >= entry.cap then return nil end
        local key = assert(lib._EntryKey(entry.slot, entry.index))
        local previous = pending[key]
        if previous ~= nil then receipts[previous] = nil end
        local token = {} --[[@as PW.EquipmentOpportunity]]
        rawset(evidence, issued, true)
        pending[key] = token
        receipts[token] = { ref = ref, key = key, evidence = evidence, untilTime = s.clock() + maxOpportunityAge }
        return token
    end

    function handle:TryRestore(ref, token)
        if not sourceActive() then return 0, "inactive" end
        local receipt = receipts[token]
        if receipt == nil or receipt.ref ~= ref or pending[receipt.key] ~= token then return 0, "receipt" end
        receipts[token], pending[receipt.key] = nil, nil
        if s.clock() > receipt.untilTime then return 0, "expired" end
        local entry = resolve(ref, owner)
        if entry == nil then return 0, "stale" end
        if entry.busy then return 0, "busy" end
        entry.busy = true
        local ok, delta, reason = pcall(restore, owner, entry, ref, sourceActive, authorize, bound, receipt.evidence)
        entry.busy = nil
        if not ok then return 0, "failed" end
        if delta > 0 then
            lib._SyncRestock(owner, entry)
            lib._Publish(owner, entry)
            PW.Notify("PW_EquipmentRestored", owner, entry.slot, entry.index, entry.id, delta)
        end
        return delta, reason
    end

    return handle --[[@as PW.EquipmentRefillHandle]]
end

function lib.RegisterRefillSource(instance, policy)
    if not module:IsValid() or not active(instance) or not istable(policy) or not integral(policy.max, 255)
        or not isfunction(policy.authorize) then return nil end
    local owner = instance._Owner --[[@as Player]]
    if not IsValid(owner) or not owner:IsPlayer() then return nil end
    return makeHandle(owner, instance, policy, assert(PW._Equipment))
end
