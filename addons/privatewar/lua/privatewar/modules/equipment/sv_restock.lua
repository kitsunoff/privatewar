-- Independent Restock deadlines and exact earned Stockpile expansion. Neither path reruns an item effect.
local lib = PW.Equipment --[[@as PW.EquipmentLib]]
local interval = 30
local serial = 0

---@class PW.RestockReceipt
---@field entry PW.EquipmentLiveEntry
---@field due number

---@class PW.RestockHandoff
---@field at number
---@field generation integer?
---@field deadlines table<PW.EquipmentLiveEntry, { due: number?, paused: number? }>

---@type table<PW.EquipmentLiveEntry, PW.RestockReceipt>
local authorizing = setmetatable({}, { __mode = "k" })
---@type table<Player, PW.RestockHandoff>
local handoffs = setmetatable({}, { __mode = "k" })

---@return PW.EquipmentStore
local function store() return assert(PW._Equipment) end

---@param ply Player
---@param instance PW.Instance
---@return boolean
local function earned(ply, instance)
    local perks = PW.Perks
    local has = perks ~= nil and rawget(perks, "IsEarned") or nil
    return isfunction(has) and has(ply, instance) == true
end

---@param ply Player
---@param source PW.EquipmentRestock
---@return boolean
local function active(ply, source)
    if PW.Ask("PW_CanUseLoadoutKind", ply, "perks") == false or not source.instance:IsValid()
        or store().restock[ply] ~= source then return false end
    return source.instance.PerkSource ~= "specialist" or earned(ply, source.instance)
end

function lib._CancelRestock(_, entry)
    if entry.wake ~= nil then timer.Remove(entry.wake) end
    entry.wake, entry.due, entry.paused = nil, nil, nil
    authorizing[entry] = nil
end

---@param ply Player
---@param entry PW.EquipmentLiveEntry
---@param source PW.EquipmentRestock
---@param due number
local function wake(ply, entry, source, due)
    entry.wake, entry.due = nil, nil
    local intro = PW.MatchIntro
    if intro ~= nil and intro.Freezes(ply) then
        entry.paused = math.max(0, due - store().clock())
        lib._PushView(ply)
        return
    end
    if not active(ply, source) or not lib._Playable(ply, true) or entry.count >= entry.cap then
        lib._PushView(ply)
        return
    end
    local ref = lib.EntryRef(ply, entry.slot, entry.index)
    if ref == nil then lib._PushView(ply) return end
    local proof = { entry = entry, due = due }
    authorizing[entry] = proof
    local opportunity = source.handle:Issue(ref, proof)
    local restored = opportunity ~= nil and source.handle:TryRestore(ref, opportunity) or 0
    authorizing[entry] = nil
    if restored == 0 and lib._EntryCurrent(ply, entry) then
        lib._SyncRestock(ply, entry)
        lib._PushView(ply)
    end
end

---@param ply Player
---@param entry PW.EquipmentLiveEntry
---@param source PW.EquipmentRestock
---@param at number
local function schedule(ply, entry, source, at)
    local s = store()
    if entry.wake ~= nil then timer.Remove(entry.wake) end
    serial = serial + 1
    local name = "pw_restock_" .. tostring(lib._Generation(ply)) .. "_" .. serial
    entry.wake, entry.due, entry.paused = name, at, nil
    timer.Create(name, math.max(0, at - s.clock()), 1, function()
        if store() ~= s or entry.wake ~= name or s.restock[ply] ~= source or not lib._EntryCurrent(ply, entry) then
            return
        end
        if s.clock() < at then schedule(ply, entry, source, at) else wake(ply, entry, source, at) end
    end)
end

function lib._SyncRestock(ply, entry)
    if not entry.refillable or entry.count >= entry.cap then lib._CancelRestock(ply, entry) return end
    local s = store()
    local source = s.restock[ply]
    if source == nil or not active(ply, source) or entry.due ~= nil or entry.paused ~= nil
        or not lib._Playable(ply, true) or not lib._EntryCurrent(ply, entry) then return end
    schedule(ply, entry, source, s.clock() + interval)
end

function lib._PauseRestock(ply, entry, pause)
    local s = store()
    local source = s.restock[ply]
    if pause and entry.due ~= nil then
        local remaining = math.max(0, entry.due - s.clock())
        lib._CancelRestock(ply, entry)
        entry.paused = remaining
        lib._PushView(ply)
    elseif not pause and entry.paused ~= nil and source ~= nil and active(ply, source) and lib._Playable(ply, true) then
        schedule(ply, entry, source, s.clock() + entry.paused)
        lib._PushView(ply)
    end
end

---@param ply Player
---@param instance PW.Instance
---@return PW.EquipmentRestock?
local function sourceFor(ply, instance)
    ---@type PW.EquipmentRestock?
    local source
    local handle = lib.RegisterRefillSource(instance, { max = 1, authorize = function(ref, evidence)
        local proof = evidence --[[@as PW.RestockReceipt]]
        if source == nil or store().restock[ply] ~= source or not active(ply, source) then return nil end
        local entry = proof.entry
        if authorizing[entry] ~= proof or proof.due > store().clock() then return nil end
        if lib.EntryRef(ply, entry.slot, entry.index) == ref and entry.refillable then return 1 end
    end })
    if handle == nil then return nil end
    source = { handle = handle, instance = instance }
    return source
end

function lib._StartRestock(ply, instance)
    local s = store()
    if s.restock[ply] ~= nil or instance._Owner ~= ply or instance.ClassName ~= "restock" then return end
    local source = sourceFor(ply, instance)
    if source == nil then return end
    s.restock[ply] = source
    if instance.PerkSource == "specialist" and not earned(ply, instance) then return end
    local handoff = handoffs[ply]
    handoffs[ply] = nil
    for _, entry in pairs(lib._Entries(ply) or {}) do
        local saved = handoff ~= nil and handoff.at == s.clock() and handoff.generation == lib._Generation(ply)
            and handoff.deadlines[entry] or nil
        if saved ~= nil and instance.PerkSource ~= "specialist" and entry.count < entry.cap then
            if saved.due ~= nil then schedule(ply, entry, source, saved.due) end
            entry.paused = saved.paused
        else
            lib._SyncRestock(ply, entry)
        end
    end
    lib._PushView(ply)
end

function lib._DropRestock(ply)
    local s = store()
    local source = s.restock[ply]
    s.restock[ply], handoffs[ply] = nil, nil
    if source == nil then return end
    source.handle:Retire()
    for _, entry in pairs(lib._Entries(ply) or {}) do lib._CancelRestock(ply, entry) end
    lib._PushView(ply)
end

function lib._StopRestock(ply, instance)
    local s = store()
    local source = s.restock[ply]
    if source == nil or source.instance ~= instance then return end
    ---@type PW.RestockHandoff
    local handoff = { at = s.clock(), generation = lib._Generation(ply), deadlines = {} }
    if instance.PerkSource ~= "specialist" then
        for _, entry in pairs(lib._Entries(ply) or {}) do
            if entry.due ~= nil or entry.paused ~= nil then
                handoff.deadlines[entry] = { due = entry.due, paused = entry.paused }
            end
        end
    end
    lib._DropRestock(ply)
    if next(handoff.deadlines) ~= nil then
        handoffs[ply] = handoff
        timer.Simple(0, function()
            if handoffs[ply] == handoff then handoffs[ply] = nil end
        end)
    end
end

---@param ply Player
---@param instance PW.Instance
---@return boolean
local function validStockpile(ply, instance)
    return instance.ClassName == "stockpile" and instance._Owner == ply and lib._Playable(ply, true)
        and PW.Ask("PW_CanUseLoadoutKind", ply, "perks") ~= false and instance:IsValid() and earned(ply, instance)
end

---@param ply Player
---@param entry PW.EquipmentLiveEntry
---@param instance PW.Instance
---@return boolean
local function expand(ply, entry, instance)
    if entry.busy or entry.cap >= entry.limit or not lib._EntryCurrent(ply, entry) then return false end
    entry.busy = true
    local ok, rollback = lib._StageAmmo(ply, entry, entry.count + 1, true, true)
    local allowed = ok and validStockpile(ply, instance) and lib._EntryCurrent(ply, entry)
    entry.busy = nil
    if not allowed then
        if rollback ~= nil then rollback() end
        return false
    end
    entry.cap, entry.count = entry.cap + 1, entry.count + 1
    if not entry.armed then entry.bonus = 1 end
    lib._Publish(ply, entry)
    return true
end

function lib.ExpandStockpile(ply, instance)
    local s = store()
    if s.stockpile[ply] or instance.ClassName ~= "stockpile" or instance._Owner ~= ply then return false end
    local life = s.life[ply]
    s.stockpile[ply] = true
    if not validStockpile(ply, instance) or s.life[ply] ~= life then
        if s.life[ply] == life then s.stockpile[ply] = nil end
        return false
    end
    local granted = false
    for position = 1, 2 do
        local slot, index = lib.Position(ply, position)
        local entry = slot ~= nil and lib._Entry(ply, slot, index) or nil
        if entry ~= nil and validStockpile(ply, instance) and expand(ply, entry, instance) then granted = true end
    end
    return granted
end

---@param ply Player
---@param id string
---@param instance PW.Instance
function MODULE:PW_SpecialistPerkEarned(ply, id, instance)
    if id == "stockpile" then
        lib.ExpandStockpile(ply, instance)
    elseif id == "restock" then
        local s = store()
        local source = s.restock[ply]
        if source == nil then lib._StartRestock(ply, instance) end
        if s.restock[ply] == nil or s.restock[ply].instance ~= instance then return end
        for _, entry in pairs(lib._Entries(ply) or {}) do lib._SyncRestock(ply, entry) end
        lib._PushView(ply)
    end
end
