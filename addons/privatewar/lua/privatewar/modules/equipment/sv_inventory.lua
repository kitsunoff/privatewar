-- Bounded applied plans, stable entries and owner-only replication.
local lib = PW.Equipment --[[@as PW.EquipmentLib]]
local module = MODULE

util.AddNetworkString(lib._StateNet)

---@return PW.EquipmentStore
local function store()
    return assert(PW._Equipment)
end

---@param ply Player
---@param value any
---@return integer
local function layoutOf(ply, value)
    if PW.Ask("PW_CanUseLoadoutKind", ply, "wildcards") == false then return 0 end
    local lethal, tactical = false, false
    if value == "double_lethal" then lethal = true end
    if value == "double_tactical" then tactical = true end
    if istable(value) then
        for i = 1, 2 do
            lethal = lethal or value[i] == "double_lethal"
            tactical = tactical or value[i] == "double_tactical"
        end
    end
    if lethal == tactical then return 0 end
    local registry = PW.Registries.wildcards
    local card = registry ~= nil and registry.Get(lethal and "double_lethal" or "double_tactical") or nil
    if card == nil or not card:IsValid() then return 0 end
    return lethal and 1 or 2
end

---@param ply Player
---@param loadout PW.Loadout
---@return PW.EquipmentPlan
local function planOf(ply, loadout)
    local layout = layoutOf(ply, loadout.wildcard)
    local plan = { layout = layout, ids = {} } --[[@as PW.EquipmentPlan]]
    for position = 1, 2 do
        local slot, index = lib._PositionOf(layout, position)
        local key = slot ~= nil and lib._EntryKey(slot, index) or nil
        if key == nil or slot == nil or index == nil then continue end
        local value = loadout[slot]
        local id = (istable(value) and value[index]) or (index == 1 and value)
        if isstring(id) and (index == 1 or plan.ids[slot] ~= id) then
            plan.ids[key] = id --[[@as string]]
        end
    end
    return plan
end

---@param a PW.EquipmentPlan?
---@param b PW.EquipmentPlan
---@return boolean
local function same(a, b)
    if a == nil or a.layout ~= b.layout then return false end
    for _, key in ipairs({ "lethal", "tactical", "lethal2", "tactical2" }) do
        if a.ids[key] ~= b.ids[key] then return false end
    end
    return true
end

---@return integer
local function nextGeneration()
    -- The counter survives a module reload; old client snapshots are not valid for the new owner state.
    local current = (rawget(PW, "_EquipmentSerial") or 0) --[[@as integer]]
    current = current % 4294967295 + 1
    rawset(PW, "_EquipmentSerial", current)
    return current
end

function lib._Entries(ply)
    return store().players[ply] --[[@as table<string, PW.EquipmentLiveEntry>?]]
end

function lib._Entry(ply, slot, index)
    local key, entries = lib._EntryKey(slot, index), lib._Entries(ply)
    return key ~= nil and entries ~= nil and entries[key] or nil
end

function lib._EntryCurrent(ply, entry)
    return lib._Entry(ply, entry.slot, entry.index) == entry and entry.instance:IsValid()
        and store().lookup(entry.id) == entry.instance._Definition
end

function lib._Layout(ply)
    local plan = store().plans[ply]
    return plan ~= nil and plan.layout or 0
end

function lib._Generation(ply) return store().generation[ply] end

function lib.Item(ply, slot, index)
    local entry = lib._Entry(ply, slot, index)
    return entry ~= nil and entry.id or nil
end

function lib.Count(ply, slot, index)
    local entry = lib._Entry(ply, slot, index)
    return entry ~= nil and entry.count or 0
end

function lib.Capacity(ply, slot, index)
    local entry = lib._Entry(ply, slot, index)
    return entry ~= nil and entry.cap or 0
end

function lib.Deadline(ply, slot, index)
    local entry = lib._Entry(ply, slot, index)
    return entry ~= nil and entry.due or nil
end

---@param entry PW.EquipmentLiveEntry?
---@return string
local function viewKey(entry)
    if entry == nil then return "-" end
    return string.format("%d:%s:%d:%d:%s", #entry.id, entry.id, entry.count, entry.cap, tostring(entry.due))
end

---@param entry PW.EquipmentLiveEntry?
local function writeEntry(entry)
    net.WriteBool(entry ~= nil)
    if entry == nil then return end
    net.WriteString(entry.id)
    net.WriteUInt(entry.count, 8)
    net.WriteUInt(entry.cap, 8)
    net.WriteBool(entry.due ~= nil)
    if entry.due ~= nil then net.WriteFloat(entry.due) end
end

---@param ply Player
---@param position integer
---@return PW.EquipmentLiveEntry?
local function atPosition(ply, position)
    local slot, index = lib.Position(ply, position)
    return slot ~= nil and lib._Entry(ply, slot, index) or nil
end

function lib._PushView(ply)
    if not isentity(ply) or not IsValid(ply) or not ply:IsPlayer() or ply:IsBot() then return end
    local s = store()
    local first, second = atPosition(ply, 1), atPosition(ply, 2)
    local generation, layout = lib._Generation(ply) or 0, lib._Layout(ply)
    local key = string.format("%d:%d:%s:%s", generation, layout, viewKey(first), viewKey(second))
    if s.sent[ply] == key then return end
    s.sent[ply] = key
    net.Start(lib._StateNet)
    net.WriteUInt(generation, 32)
    net.WriteUInt(layout, 2)
    writeEntry(first)
    writeEntry(second)
    net.Send(ply)
end

function lib._Publish(ply, entry)
    local s = store()
    s.publish(ply, entry.slot, entry.id, entry.count, entry.index)
    lib._PushView(ply)
end

---@param s PW.EquipmentStore
---@param ply Player
local function clearEntries(s, ply)
    local entries = lib._Entries(ply)
    s.players[ply], s.plans[ply], s.generation[ply], s.pending[ply] = nil, nil, nil, nil
    s.previous[ply], s.throwing[ply] = nil, nil
    if entries == nil then return end
    for _, entry in pairs(entries) do
        lib._CancelRestock(ply, entry)
        lib._StripEntry(ply, entry)
        s.publish(ply, entry.slot, "", 0, entry.index)
    end
    for _, entry in pairs(entries) do entry.instance:Remove() end
end

function lib._Clear(ply)
    local s = store()
    s.blocked[ply] = true
    s.life[ply], s.changing[ply] = nil, nil
    clearEntries(s, ply)
    lib._PushView(ply)
end

---@param ply Player
local function revoke(ply)
    if PW.Throwables ~= nil and PW.Throwables.Revoke ~= nil then PW.Throwables.Revoke(ply) end
    lib._DropRestock(ply)
    lib._Clear(ply)
    PW.Notify("PW_EquipmentRevoked", ply)
end

function lib.Revoke(ply)
    local s = store()
    if s.revoking[ply] then return end
    s.revoking[ply] = true
    local ok, reason = pcall(revoke, ply)
    s.revoking[ply] = nil
    if not ok then error(reason, 0) end
end

---@param ply Player
---@param id string
---@param slot string
---@param index integer
---@param classes table<string, boolean>
---@param ammoTypes table<string, boolean>
---@return PW.EquipmentLiveEntry?
local function entryOf(ply, id, slot, index, classes, ammoTypes)
    local def = store().lookup(id)
    if def == nil then return nil end
    local category = def.Category or def.Kind
    if category ~= nil and category ~= slot then return nil end
    -- The authoritative equipment registry must supply category metadata. Private lookup fixtures and legacy
    -- callers of the injectable store may instead supply an unclassified definition for a known slot.
    if category == nil and def._Registry ~= nil and def._Registry == PW.Registries.equipment then return nil end
    local class = lib._WeaponOf(def)
    local native, infinite = def.NativeAmmo ~= nil, def.NativeInfinite == true
    if (native and class == nil) or (infinite and not native) then return nil end
    local ammo = class ~= nil and lib._AmmoOf(class, def.NativeAmmo) or nil
    local limit = lib._AmmoLimit(ammo)
    local resource = ammo ~= nil and string.lower(ammo) or nil
    if class ~= nil and (resource == nil or limit == 0 or classes[string.lower(class)] or ammoTypes[resource]) then
        return nil
    end
    if infinite then limit = 1 end
    local instance = PW.Instance(def, ply)
    if not instance:IsValid() then return nil end
    local base = infinite and 1 or lib._Refill(def)
    local count = math.min(base, limit)
    if class ~= nil and resource ~= nil then classes[string.lower(class)], ammoTypes[resource] = true, true end
    return { id = id, slot = slot, index = index, count = count, cap = count, base = base, limit = limit,
        weapon = class, ammo = ammo, native = native, infinite = infinite, last = -math.huge, instance = instance,
        refillable = not infinite and def.Refillable == true }
end

---@param ply Player
---@param plan PW.EquipmentPlan
local function install(ply, plan)
    local s = store()
    if s.changing[ply] ~= nil then return end
    local transaction = {}
    s.changing[ply] = transaction
    clearEntries(s, ply)
    if s.changing[ply] ~= transaction then return end
    ---@type table<string, PW.EquipmentLiveEntry>
    local entries = {}
    ---@type table<string, boolean>, table<string, boolean>
    local classes, ammoTypes = {}, {}
    s.players[ply], s.plans[ply], s.generation[ply] = entries --[[@as table<string, PW.EquipmentEntry>]], plan,
        nextGeneration()
    s.life[ply] = s.life[ply] or {}
    for position = 1, 2 do
        local slot, index = lib._PositionOf(plan.layout, position)
        local key = slot ~= nil and lib._EntryKey(slot, index) or nil
        local id = key ~= nil and plan.ids[key] or nil
        if id == nil or key == nil or slot == nil or index == nil then continue end
        local entry = entryOf(ply, id, slot, index, classes, ammoTypes)
        if s.players[ply] ~= entries or not module:IsValid() then
            if s.changing[ply] == transaction then s.changing[ply] = nil end
            if entry ~= nil then entry.instance:Remove() end
            return
        end
        entries[key] = entry
        if entry ~= nil then s.publish(ply, slot, id, entry.count, index) end
    end
    s.changing[ply] = nil
    lib._PushView(ply)
end

function lib._Apply(ply, loadout)
    local s = store()
    if s.blocked[ply] or PW.Ask("PW_CanUseLoadoutKind", ply, "equipment") == false then return end
    local plan = planOf(ply, loadout)
    if not same(s.plans[ply], plan) then install(ply, plan) end
end

function lib._Equip(ply)
    local s = store()
    s.blocked[ply] = nil
    if PW.Ask("PW_CanUseLoadoutKind", ply, "equipment") == false then
        lib._Clear(ply)
        return
    end
    install(ply, planOf(ply, s.resolve(ply)))
end

function lib._OnSpawn(ply)
    local s = store()
    if s.phase() ~= "LIVE" then return false end
    if s.players[ply] ~= nil then
        lib._DropRestock(ply)
        s.life[ply] = nil
    end
    s.stockpile[ply] = nil
    lib._Equip(ply)
    return true
end

function lib._RetireEntry(ply, entry)
    local s = store()
    local key = assert(lib._EntryKey(entry.slot, entry.index))
    local entries = lib._Entries(ply)
    if entries == nil or entries[key] ~= entry then return end
    entries[key] = nil
    lib._CancelRestock(ply, entry)
    lib._StripEntry(ply, entry)
    s.publish(ply, entry.slot, "", 0, entry.index)
    entry.instance:Remove()
    lib._PushView(ply)
end

function lib._DisableItem(definition)
    for ply in pairs(store().players) do
        for _, entry in pairs(lib._Entries(ply) or {}) do
            if entry.instance._Definition == definition then lib._RetireEntry(ply, entry) end
        end
    end
end

---@type table<PW.EquipmentNativeReissueToken, PW.EquipmentNativeReissue>
local nativeReissues = setmetatable({}, { __mode = "k" })
---@type table<PW.EquipmentNativeReissue, true>
local completedIssues = setmetatable({}, { __mode = "k" })

---@param ply Player
---@param proof PW.EquipmentNativeReissue
---@return boolean
local function currentReissue(ply, proof)
    local s = store()
    return proof.owner == ply and proof.store == s and proof.generation == lib._Generation(ply)
        and module:IsValid() and not s.blocked[ply] and s.phase() == "LIVE" and s.alive(ply)
        and (PW._Match.phase ~= "LIVE" or PW._Match.abortReason == nil)
end

---@param ply Player
---@param entry PW.EquipmentLiveEntry
---@return PW.EquipmentNativeReissueRow?
local function captureRow(ply, entry)
    local weapon = entry.nativeWeapon
    if not entry.native or not entry.armed or entry.busy or entry.count <= 0 or entry.ammo == nil
        or weapon == nil or not IsValid(weapon) or weapon:IsMarkedForDeletion()
        or not lib._NativeResourceFree(ply, entry) or not lib.IsNativeOwned(ply, weapon)
        or weapon:IsMarkedForDeletion() or not lib._NativeAmmoMatches(weapon, entry.ammo) then
        return nil
    end
    if lib._NativeCount(ply, weapon, entry.ammo) == entry.count then
        return { weapon = weapon, count = entry.count }
    end
end

---@param ply Player
---@param row PW.EquipmentNativeReissueRow
---@return boolean
local function removedOriginal(ply, row)
    local old = row.weapon
    if not IsValid(old) then return true end
    local owner = old:GetOwner()
    return old:IsMarkedForDeletion() and (not IsValid(owner) or owner == ply)
end

function lib._CaptureNativeReissue(ply, applied)
    if not isentity(ply) or not IsValid(ply) then return nil end
    local s, generation = store(), lib._Generation(ply)
    if generation == nil then return nil end
    ---@type table<PW.EquipmentLiveEntry, PW.EquipmentNativeReissueRow>
    local rows = {}
    ---@type PW.EquipmentNativeReissue
    local proof = { owner = ply, store = s, generation = generation, applied = applied, rows = rows }
    if not currentReissue(ply, proof) then return nil end
    local pending = s.pending[ply]
    local previous = pending ~= nil and pending.nativeReissue or nil
    if previous ~= nil and not currentReissue(ply, previous) then previous = nil end
    for _, entry in pairs(lib._Entries(ply) or {}) do
        local row = captureRow(ply, entry)
        local carried = previous ~= nil and previous.rows[entry] or nil
        -- A second authorized Give may run before the first deferred inventory grant.
        if row == nil and carried ~= nil and entry.count == carried.count and entry.nativeWeapon == carried.weapon
            and removedOriginal(ply, carried) then row = carried end
        if row ~= nil and lib._EntryCurrent(ply, entry) then rows[entry] = row end
    end
    if next(rows) == nil or not currentReissue(ply, proof) then return nil end
    local token = {} --[[@as PW.EquipmentNativeReissueToken]]
    nativeReissues[token] = proof
    return token
end

function lib._TakeNativeReissue(ply, applied, token)
    local proof = token ~= nil and nativeReissues[token] or nil
    if token == nil or proof == nil or proof.owner ~= ply or proof.applied ~= applied then return nil end
    nativeReissues[token] = nil
    if not currentReissue(ply, proof) then return nil end
    completedIssues[proof] = true
    return proof
end

---@param ply Player
---@param entry PW.EquipmentLiveEntry
---@param row PW.EquipmentNativeReissueRow
---@return boolean
local function needsReissue(ply, entry, row)
    return entry.native == true and entry.armed == true and not entry.busy and entry.weapon ~= nil
        and entry.count == row.count and entry.nativeWeapon == row.weapon and lib._EntryCurrent(ply, entry)
        and removedOriginal(ply, row) and not ply:HasWeapon(entry.weapon)
end

function lib._ReissueNative(ply, proof)
    if not completedIssues[proof] or not currentReissue(ply, proof) then return end
    completedIssues[proof] = nil
    if PW.Ask("PW_CanUseLoadoutKind", ply, "equipment") == false then return end
    for entry, row in pairs(proof.rows) do
        proof.rows[entry] = nil
        if not currentReissue(ply, proof) or not needsReissue(ply, entry, row) then continue end
        entry.busy = true
        local called, restored, rollback = pcall(lib._StageAmmo, ply, entry, row.count, true, true)
        entry.busy = nil
        if not called or not restored then continue end
        if currentReissue(ply, proof) and lib._EntryCurrent(ply, entry) and entry.count == row.count then
            lib._Publish(ply, entry)
        elseif rollback ~= nil then
            rollback()
        end
    end
end

---@param ply Player
---@param entry PW.EquipmentLiveEntry
local function arm(ply, entry)
    if entry.busy then return end
    if entry.native and entry.armed then
        -- Reapplying the same kit is not a new life, and is not a refill receipt for a stripped disposable.
        if not lib._NativeResourceFree(ply, entry) then lib._RetireEntry(ply, entry) end
        return
    end
    entry.busy = true
    if not entry.armed then
        local deficit = math.max(0, entry.cap - entry.count)
        local composed = entry.infinite and entry.base
            or lib._ResolveCount(ply, entry.slot, entry.id, entry.base, entry.index)
        if PW.Ask("PW_CanUseLoadoutKind", ply, "equipment") == false or not lib._EntryCurrent(ply, entry) then
            entry.busy = nil
            return
        end
        entry.cap = math.min(entry.limit, composed + (entry.bonus or 0))
        entry.count = math.max(0, entry.cap - deficit)
        entry.armed = true
    end
    local granted = lib._MirrorSpawn(ply, entry)
    entry.busy = nil
    if granted and lib._EntryCurrent(ply, entry) then
        lib._SyncRestock(ply, entry)
        lib._Publish(ply, entry)
    elseif lib._Entry(ply, entry.slot, entry.index) == entry then
        lib._RetireEntry(ply, entry)
    end
end

function lib._GiveWeapons(ply)
    local s = store()
    if not IsValid(ply) or s.blocked[ply] or PW.Ask("PW_CanUseLoadoutKind", ply, "equipment") == false then return end
    for position = 1, 2 do
        local entry = atPosition(ply, position)
        if entry == nil then continue end
        if entry.slot == nil then
            -- Legacy callers of the injectable store may provide a pre-armed row directly.
            lib._MirrorSpawn(ply, entry)
        elseif lib._EntryCurrent(ply, entry) then
            arm(ply, entry)
        end
    end
end
