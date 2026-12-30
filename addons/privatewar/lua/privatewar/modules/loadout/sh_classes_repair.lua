-- Classes, pure part 2 (T-4.7; 05-loadout.md d.12): repair, availability, class refs and the card model of the
-- class list. Plain data in, plain data out; the context (catalogue lookup, budget, cap, bans) is injected.
-- Loaded by shared.lua through include; the decisions are listed in sh_classes.lua.

local lib = PW.Loadout --[[@as PW.LoadoutLib]]

local buildsKey = "builds"

---@param tbl table<string, any>
---@return string[]
local function sortedKeys(tbl)
    ---@type string[]
    local keys = {}
    for key in pairs(tbl) do
        if isstring(key) then keys[#keys + 1] = key end
    end
    table.sort(keys)
    return keys
end

---@param list string[]
---@param id string
---@param why string
local function note(list, id, why)
    list[#list + 1] = id .. " (" .. why .. ")"
end

---Why an item cannot stay in a slot, or nil when it can.
---@param slot PW.LoadoutSlot
---@param id string
---@param keptCount integer
---@param ctx PW.LoadoutContext
---@return string?
local function itemProblem(slot, id, keptCount, ctx)
    if keptCount >= (slot.count or 1) then return "too many in " .. slot.id end
    local entity = ctx.lookup(slot.kind, id)
    if entity == nil then return "not available" end
    if not lib._Matches(slot, entity) then return "does not fit " .. slot.id end
    if slot.kind == "weapons" and (ctx.bannedWeapons or {})[id] then return "banned" end
    if ctx.isUnlocked ~= nil and not ctx.isUnlocked(slot.kind, id) then return "locked" end
    return nil
end

---@param slot PW.LoadoutSlot
---@param value any
---@param ctx PW.LoadoutContext
---@param removed string[]?
---@param blocked? table<string, boolean> ids already used by ordinary perks
---@param forIssue? boolean check the live dependencies of each wildcard
---@return string[]
local function repairSlot(slot, value, ctx, removed, blocked, forIssue)
    ---@type string[]
    local kept = {}
    local items = lib._Items(value)
    if items == nil then
        if removed ~= nil then note(removed, slot.id, "not a list of ids") end
        return kept
    end
    -- Keep duplicates in ordinary perk slots visible as validation errors, as with wrong perk groups.
    -- A trusted grant still applies the first-occurrence rule through _DistinctLoadout.
    local repairConflicts = (slot.kind ~= "perks" or slot.deferred)
        and (slot.distinct or slot.distinctResources or slot.kind == "wildcards")
    for _, id in ipairs(items) do
        local problem = itemProblem(slot, id, #kept, ctx)
        if problem == nil and blocked ~= nil and blocked[id] then problem = "already equipped as a spawn perk" end
        if problem == nil and repairConflicts then
            local def = ctx.lookup(slot.kind, id) or {}
            if forIssue and slot.kind == "wildcards" then problem = lib._WildcardDependency(def) end
            problem = problem or lib._ConflictingListPick(slot, id, def, kept, ctx.lookup)
        end
        if problem == nil then
            kept[#kept + 1] = id
        elseif removed ~= nil then
            note(removed, id, problem)
        end
    end
    return kept
end

---@param weaponId string
---@param weapon table<string, any>
---@param build table<string, any>
---@param ctx PW.LoadoutContext
---@param removed string[]
---@return table<string, string|false>
local function repairBuild(weaponId, weapon, build, ctx, removed)
    local entries = istable(weapon.Attachments) and weapon.Attachments or {}
    local banned = ctx.bannedAttachments or {}
    ---@type table<string, string|false>
    local kept = {}
    for _, buildSlot in ipairs(sortedKeys(build)) do
        local option = build[buildSlot]
        if option == false then
            kept[buildSlot] = false
        elseif isstring(option) then
            local entry = entries[option] --[[@as any]]
            if banned[option] then
                note(removed, option, "banned")
            elseif istable(entry) and entry.Hidden == true then
                note(removed, option, "not available")
            else
                kept[buildSlot] = option --[[@as string]]
            end
        end
    end
    -- T-4.8: the adapter's options and static Validate, progression unlocks and its count limit (sh_gunsmith.lua).
    local clean, problems = lib._ValidateBuild(weaponId, weapon, kept, ctx)
    for _, problem in ipairs(problems) do note(removed, problem.option, problem.why) end
    return clean
end

---@param slots table<string, PW.LoadoutSlot>
---@param loadout PW.Loadout
---@param repaired PW.Loadout
---@param ctx PW.LoadoutContext
---@param removed string[]
local function repairBuilds(slots, loadout, repaired, ctx, removed)
    local builds = loadout[buildsKey]
    if not istable(builds) then return end
    ---@type table<string, table<string, string|false>>
    local kept = {}
    for _, slotId in ipairs(sortedKeys(builds --[[@as table<string, any>]])) do
        local slot, build = slots[slotId], (builds --[[@as table<string, any>]])[slotId]
        local items = repaired[slotId] ~= nil and lib._Items(repaired[slotId]) or nil
        if slot ~= nil and slot.kind == "weapons" and items ~= nil and istable(build) then
            local weapon = ctx.lookup("weapons", items[1]) or {}
            local clean = repairBuild(items[1], weapon, build --[[@as table<string, any>]], ctx, removed)
            if next(clean) ~= nil then kept[slotId] = clean end
        end
    end
    if next(kept) ~= nil then repaired[buildsKey] = kept end
end

---@param slot PW.LoadoutSlot
---@param kept string[]
---@return string|string[]|nil
local function slotValue(slot, kept)
    if #kept == 0 then return nil end
    if (slot.count or 1) == 1 then return kept[1] end
    return kept
end

---@param declared table<string, PW.LoadoutSlot>
---@param loadout PW.Loadout
---@param ctx PW.LoadoutContext
---@param removed string[]?
---@param issue? boolean
---@return string|string[]|nil
local function repairWildcards(declared, loadout, ctx, removed, issue)
    local slot = declared[lib.WildcardSlot]
    local value = loadout[lib.WildcardSlot]
    if slot == nil or value == nil then return nil end
    local kept = repairSlot(slot, value, ctx, removed, nil, issue)
    return slotValue(slot, kept)
end

---@param declared table<string, PW.LoadoutSlot>
---@param id string
---@param value any
---@param removed string[]
local function removedSlot(declared, id, value, removed)
    if declared[id] == nil then return note(removed, id, "unknown slot") end
    local items = lib._Items(value)
    if items == nil then return note(removed, id, "not a list of ids") end
    for _, item in ipairs(items) do note(removed, item, "slot " .. id .. " displaced by a wildcard") end
end

function lib._RepairClass(declared, loadout, ctx)
    ---@type PW.Loadout
    local repaired = {}
    ---@type string[]
    local removed = {}
    ---@type PW.LoadoutSlot[]
    local deferred = {}
    ---@type string[]
    local cardRemoved = {}
    local wildcard = lib.WildcardSlot
    repaired[wildcard] = repairWildcards(declared, loadout, ctx, cardRemoved)
    local slots = lib._EffectiveSlots(declared, repaired, ctx.lookup, ctx.maxattachments)
    for _, id in ipairs(sortedKeys(loadout)) do
        if id == buildsKey then continue end
        if id == wildcard and declared[id] ~= nil then
            for _, problem in ipairs(cardRemoved) do removed[#removed + 1] = problem end
            continue
        end
        local slot = slots[id]
        if slot == nil then
            removedSlot(declared, id, loadout[id], removed)
        elseif slot.deferred then
            deferred[#deferred + 1] = slot
        else
            repaired[id] = slotValue(slot, repairSlot(slot, loadout[id], ctx, removed))
        end
    end
    if #deferred > 0 then
        local ordinary = lib._PerkPickSet(slots, repaired, false)
        for _, slot in ipairs(deferred) do
            repaired[slot.id] = slotValue(slot, repairSlot(slot, loadout[slot.id], ctx, removed, ordinary))
        end
    end
    repairBuilds(slots, loadout, repaired, ctx, removed)
    return repaired, removed
end

---@param slot PW.LoadoutSlot
---@param ctx PW.LoadoutContext
---@param value any
---@param occupied? table<string, boolean>
---@return string|string[]|nil
local function appliedSlot(slot, ctx, value, occupied)
    local before = lib._Items(value)
    if before == nil then return nil end
    local after = repairSlot(slot, value, ctx, nil, occupied)
    if #before == #after then return isstring(value) and value or before end
    return slotValue(slot, after)
end

function lib._AppliedLoadout(declared, loadout, lookup)
    local wildcard = lib.WildcardSlot
    ---@type PW.LoadoutContext
    local ctx = { lookup = lookup, budget = 0, maxattachments = 0 }
    local cards = repairWildcards(declared, loadout, ctx, nil, true)
    ---@type PW.Loadout
    local active = {}
    if cards ~= nil then active[wildcard] = cards end
    local slots = lib._EffectiveSlots(declared, active, lookup)
    local out = table.Copy(loadout) --[[@as PW.Loadout]]
    for id, value in pairs(loadout) do
        local slot = slots[id]
        if id == wildcard then
            if cards == nil then
                out[id] = nil
            elseif not lib.SameApplied({ [wildcard] = value }, active) then
                out[id] = cards
            end
        elseif id ~= buildsKey then
            if slot == nil then
                out[id] = nil
            elseif slot.kind == "equipment" then
                out[id] = appliedSlot(slot, ctx, value)
            elseif slot.deferred then
                out[id] = nil -- Ordinary slots are the only source of overlap checks below.
            end
        end
    end
    out = lib._DistinctLoadout(out, declared, lookup)
    for _, slot in pairs(slots) do
        if slot.deferred then
            out[slot.id] = appliedSlot(slot, ctx, loadout[slot.id], lib._PerkPickSet(slots, out, false))
        end
    end
    -- A grant that did not change any picks keeps the original notification payload identity.
    return lib.SameApplied(loadout, out) and loadout or out
end

function lib._ClassStatus(slots, loadout, ctx, check)
    local repaired, removed = lib._RepairClass(slots, loadout, ctx)
    ---@type PW.LoadoutClassStatus
    local status = { loadout = repaired, removed = removed, available = true }
    local items = false
    for key in pairs(repaired) do
        if key ~= buildsKey then items = true end
    end
    if not items then
        status.available, status.reason = false, "the class is empty"
        return status
    end
    local final = check or function(value) return lib._Validate(slots, value, ctx.lookup, ctx) end
    local ok, err = final(repaired)
    if not ok then status.available, status.reason = false, err or "not available" end
    return status
end

function lib._ParseRef(ref)
    if not isstring(ref) then return nil, nil end
    local preset = string.match(ref, "^preset:([%l%d_]+)$")
    if preset ~= nil then return "preset", preset end
    local scoped = string.match(ref, "^playlist:(playlist_[1-5])$")
    if scoped ~= nil then return "playlist", scoped end
    local custom = tonumber(string.match(ref, "^custom:(%d%d?)$") or "")
    if custom ~= nil and custom >= 1 then return "custom", math.floor(custom) end
    return nil, nil
end

-- Cards and rows ----------------------------------------------------------------------------------------------------

function lib._ClassCards(state, customOnly)
    state = lib.HumanClassState(state, customOnly)
    ---@type PW.UICard[]
    local cards = {}
    for index, entry in ipairs(state.entries) do
        local badge = (not entry.available and "N/A") or (entry.ref == state.selected and "IN USE") or nil
        local text = entry.reason
        if text == nil and #entry.removed > 0 then text = "Removed: " .. table.concat(entry.removed, ", ") end
        cards[index] = {
            id = entry.ref, title = entry.name, badge = badge, text = text,
            tags = lib._ParseRef(entry.ref) == "custom" and "Custom class" or "Preset"
        }
    end
    return cards
end

---@param kind string
---@param id string
---@return string
local function registryName(kind, id)
    local registries = rawget(PW, "Registries") --[[@as table<string, PW.Registry>?]]
    local registry = registries ~= nil and registries[kind] or nil
    local entity = registry ~= nil and registry.Get(id) or nil
    local name = entity ~= nil and entity.Name or nil
    return isstring(name) and name --[[@as string]] or id
end

---Slot ids of a loadout: declared slots in declaration order, then the rest sorted.
---@param loadout PW.Loadout
---@return string[]
local function slotOrder(loadout)
    ---@type string[]
    local ids = {}
    ---@type table<string, boolean>
    local seen = { [buildsKey] = true }
    for _, id in ipairs(PW._Loadout.order) do
        if loadout[id] ~= nil then ids[#ids + 1] = id end
        seen[id] = true
    end
    for _, id in ipairs(sortedKeys(loadout)) do
        if not seen[id] then ids[#ids + 1] = id end
    end
    return ids
end

function lib._ClassRows(entry, nameOf)
    local name = nameOf or registryName
    ---@type { [1]: string, [2]: string }[]
    local rows = {}
    local loadout = entry.loadout
    local slots = lib._EffectiveSlots(PW._Loadout.slots, loadout, lib._RegistryLookup)
    for _, slotId in ipairs(slotOrder(loadout)) do
        local slot = slots[slotId]
        ---@type string[]
        local names = {}
        for index, id in ipairs(lib._Items(loadout[slotId]) or {}) do
            names[index] = name(slot ~= nil and slot.kind or "", id)
        end
        rows[#rows + 1] = { string.upper(slotId), table.concat(names, ", ") }
    end
    local builds = loadout[buildsKey]
    for _, slotId in ipairs(istable(builds) and sortedKeys(builds --[[@as table<string, any>]]) or {}) do
        local count = 0
        for _, option in pairs((builds --[[@as table<string, table<string, any>>]])[slotId]) do
            if isstring(option) then count = count + 1 end
        end
        rows[#rows + 1] = { string.upper(slotId) .. " ATTACHMENTS", tostring(count) }
    end
    return rows
end
