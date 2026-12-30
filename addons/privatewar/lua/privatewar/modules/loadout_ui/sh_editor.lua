-- LOADOUT tab editors, pure part 2 (T-7.4; 05-loadout.md d.1-d.5): the class editor model. The rows are the
-- positions of the effective slot set (PW.Loadout._EffectiveSlots: the wildcards of the class change it), the
-- choices of a row are the enabled items of the slot's kind that fit its filter and, for a perk slot with a group,
-- the group; costs and the budget use PW.Loadout._Cost and _Validate, so the editor and the server agree. The
-- catalogue, the settings and the unlock checks come in through the input (PW.LoadoutUIEditorInput).

local lib = PW.LoadoutUI --[[@as PW.LoadoutUILib]]

local buildsKey = "builds"

---@return PW.LoadoutLib
local function loadout()
    return PW.Loadout --[[@as PW.LoadoutLib]]
end

---"perk1" -> "PERK 1", "close_quarters" -> "CLOSE QUARTERS".
---@param id string
---@return string
local function spell(id)
    local text = string.gsub(string.gsub(id, "_", " "), "(%a)(%d+)$", "%1 %2")
    return string.upper(text)
end

function lib.SlotLabel(slot, index)
    local label = slot.label
    local usable = isstring(label) and label ~= "" and string.sub(label --[[@as string]], 1, 1) ~= "#"
    local text = usable and string.upper(label --[[@as string]]) or spell(slot.id)
    if (slot.count or 1) > 1 then text = text .. " #" .. index end
    return text
end

---The level an Unlock field asks for: an integer, { level = N } or nothing (0).
---@param unlock any
---@return number
local function required(unlock)
    local unlocks = PW.Unlocks
    if unlocks ~= nil then return unlocks._Spec(unlock).level or 0 end
    if isnumber(unlock) then return unlock --[[@as number]] end
    if istable(unlock) and isnumber((unlock --[[@as table<string, any>]]).level) then
        return (unlock --[[@as table<string, any>]]).level
    end
    return 0
end
lib._Required = required

function lib.LockText(entity, requirement)
    local unlocks = PW.Unlocks
    if unlocks == nil then return "LOCKED", "Locked", nil end
    local req = requirement or unlocks._StaticRequirement(entity, false)
    local badge, text = unlocks.LockText(req)
    return badge or "LOCKED", text or "Locked", req.hint ~= text and req.hint or nil
end

---@param ctx PW.LoadoutContext
---@param kind string
---@param id string
---@return PW.UnlockRequirement?
local function requirementOf(ctx, kind, id)
    return ctx.requirement ~= nil and ctx.requirement(kind, id) or nil
end

---@param entity table<string, any>
---@param id string
---@return string
local function nameOf(entity, id)
    return isstring(entity.Name) and entity.Name or id
end

-- Display order of the slot kinds (the brief of T-7.4: weapons, equipment, perks by group, wildcards, streaks);
-- other kinds follow; within a kind perk groups ascend, then the declaration order holds.
local kindRank = { weapons = 1, equipment = 2, perks = 3, wildcards = 4, streaks = 5 }

---@param order string[]
---@param slots table<string, PW.LoadoutSlot>
---@return string[]
local function slotOrder(order, slots)
    ---@type table<string, integer>
    local position = {}
    for index, id in ipairs(order) do position[id] = position[id] or index end
    ---@type string[]
    local ids = {}
    for id in pairs(slots) do
        if isstring(id) and id ~= buildsKey then ids[#ids + 1] = id end
    end
    table.sort(ids, function(a, b)
        local rankA = slots[a].deferred and kindRank.streaks or kindRank[slots[a].kind] or 9
        local rankB = slots[b].deferred and kindRank.streaks or kindRank[slots[b].kind] or 9
        if rankA ~= rankB then return rankA < rankB end
        local groupA, groupB = slots[a].group, slots[b].group
        if isnumber(groupA) and isnumber(groupB) and groupA ~= groupB then return groupA < groupB end
        local posA, posB = position[a] or math.huge, position[b] or math.huge
        if posA ~= posB then return posA < posB end
        return a < b
    end)
    return ids
end

---The Pick X cost of one pick, through the same arithmetic as the server.
---@param slots table<string, PW.LoadoutSlot>
---@param slot PW.LoadoutSlot
---@param id string
---@param ctx PW.LoadoutContext
---@return number
local function itemCost(slots, slot, id, ctx)
    return loadout()._Cost(slots, { [slot.id] = id }, ctx)
end

---@param slot PW.LoadoutSlot
---@param entity table<string, any>
---@param cost number
---@return string
local function costText(slot, entity, cost)
    if slot.free then return "FREE" end
    if slot.kind == "streaks" then
        return isnumber(entity.Kills) and (entity.Kills .. " KILLS") or "FREE"
    end
    return tostring(cost)
end

---@param slot PW.LoadoutSlot
---@param entity table<string, any>
---@return boolean
local function groupFits(slot, entity)
    return slot.kind ~= "perks" or slot.group == nil or entity.Group == slot.group
end

---Why a pick is not valid in a slot, or nil.
---@param slot PW.LoadoutSlot
---@param id string
---@param ctx PW.LoadoutContext
---@return string?
local function itemProblem(slot, id, ctx)
    local entity = ctx.lookup(slot.kind, id)
    if entity == nil then return "Not available" end
    if not loadout()._Matches(slot, entity) then return "Does not fit this slot" end
    if not groupFits(slot, entity) then return "A group " .. tostring(entity.Group or "?") .. " perk" end
    if slot.kind == "wildcards" then
        local missing = loadout()._WildcardDependency(entity)
        if missing ~= nil then return id .. " " .. missing end
    end
    if slot.kind == "weapons" and (ctx.bannedWeapons or {})[id] then return "Banned in this match" end
    if ctx.isUnlocked ~= nil and not ctx.isUnlocked(slot.kind, id) then
        local _, reason = lib.LockText(entity, requirementOf(ctx, slot.kind, id))
        if reason:sub(1, 1) == "#" then return reason end
        return "Locked: " .. string.lower(string.sub(reason, 1, 1)) .. string.sub(reason, 2)
    end
    return nil
end

---@param index integer
---@param earn? "kills"|"score"
---@return string
local function rewardText(index, earn)
    local rule = earn == "score" and "score" or "kills"
    local streaks = rawget(PW, "Streaks") --[[@as table<string, any>?]]
    local threshold = streaks ~= nil and streaks._SpecialistCost or nil
    local amount = isfunction(threshold) and threshold(index, rule) or index * (rule == "score" and 300 or 3)
    return amount .. (rule == "score" and " POINTS" or " KILLS")
end

---@param slots table<string, PW.LoadoutSlot>
---@param slot PW.LoadoutSlot
---@param index integer
---@param id? string
---@param ctx PW.LoadoutContext
---@param earn? "kills"|"score"
---@return PW.LoadoutUIRow
local function makeRow(slots, slot, index, id, ctx, earn)
    local entity = id ~= nil and ctx.lookup(slot.kind, id) or nil
    local cost = (id ~= nil and entity ~= nil) and itemCost(slots, slot, id --[[@as string]], ctx) or 0
    return {
        id = (slot.count or 1) > 1 and (slot.id .. "#" .. index) or slot.id,
        slot = slot.id, index = index, kind = slot.kind, label = lib.SlotLabel(slot, index), group = slot.group,
        item = id, itemName = id ~= nil and nameOf(entity or {}, id --[[@as string]]) or "EMPTY",
        cost = cost, costText = slot.deferred and rewardText(index, earn) or
            (entity ~= nil and costText(slot, entity, cost) or ""),
        gunsmith = slot.kind == "weapons" and index == 1 and id ~= nil,
        problem = id ~= nil and itemProblem(slot, id --[[@as string]], ctx) or nil
    }
end

function lib.Editor(input)
    local ctx = input.ctx
    local slots = loadout()._EffectiveSlots(input.declared, input.loadout, ctx.lookup, ctx.maxattachments)
    ---@type PW.LoadoutUIRow[]
    local rows = {}
    ---@type boolean
    local pending = false
    local earn = input.earn or (PW.Setting("streaks.earn") == "score" and "score" or "kills")
    for _, slotId in ipairs(slotOrder(input.order, slots)) do
        local slot = slots[slotId]
        local items = loadout()._Items(input.loadout[slotId]) or {}
        pending = pending or slot.deferred == true
        for index = 1, slot.count or 1 do
            rows[#rows + 1] = makeRow(slots, slot, index, items[index], ctx, earn)
        end
    end
    local cost = loadout()._Cost(input.declared, input.loadout, ctx)
    local ok, err = loadout()._Validate(input.declared, input.loadout, ctx.lookup, ctx)
    local continuity = pending and loadout()._PerkPickSet(slots, input.loadout, false)["continuity"] == true
    ---@type PW.LoadoutUIEditor
    local model = {
        rows = rows, slots = slots, cost = cost, meter = lib.Budget(cost, ctx.budget), earnedPerks = pending
    }
    if not ok then model.check = err end
    if continuity then model.warning = "Continuity does not work with Specialist." end
    return model
end

---@param slot PW.LoadoutSlot
---@param entity table<string, any>
---@param id string
---@param ctx PW.LoadoutContext
---@param taken table<string, boolean>
---@param cross table<string, boolean>
---@param option PW.LoadoutUIOption
local function lockOption(slot, entity, id, ctx, taken, cross, option)
    if taken[id] then
        option.locked, option.reason, option.lockText = true, "Already picked", "PICKED"
    elseif cross[id] then
        local reason = slot.deferred and "Already equipped as a spawn perk" or "Already picked as a Specialist reward"
        option.locked, option.reason, option.lockText = true, reason, "PICKED"
    elseif slot.kind == "weapons" and (ctx.bannedWeapons or {})[id] then
        option.locked, option.reason, option.lockText = true, "Banned in this match", "BANNED"
    elseif ctx.isUnlocked ~= nil and not ctx.isUnlocked(slot.kind, id) then
        option.locked = true
        option.lockText, option.reason, option.hint = lib.LockText(entity, requirementOf(ctx, slot.kind, id))
    else
        local reason = slot.kind == "wildcards" and loadout()._WildcardDependency(entity) or nil
        if reason ~= nil then option.locked, option.reason, option.lockText = true, reason, "UNAVAILABLE" end
        for other in pairs(taken) do
            reason = reason or loadout()._ConflictingPick(slot, id, entity, other, ctx.lookup(slot.kind, other))
            if reason ~= nil then
                option.locked, option.reason, option.lockText = true, reason, option.lockText or "CONFLICT"
                break
            end
        end
    end
end

---@param option PW.LoadoutUIOption
---@param kind string
---@param isNew? fun(key: string): boolean
local function markNew(option, kind, isNew)
    local unlocks = PW.Unlocks
    if unlocks == nil or isNew == nil then return end
    local key = unlocks.KeyOf({ kind = kind, id = option.id })
    option.key, option.new = key, key ~= nil and isNew(key)
end

---@param input PW.LoadoutUIEditorInput
---@param row PW.LoadoutUIRow
---@param slots table<string, PW.LoadoutSlot>
---@param id string
---@return string
local function wildcardPreview(input, row, slots, id)
    local draft = lib.SetItem(input, row.id, id)
    local ctx = input.ctx
    local effective = loadout()._EffectiveSlots(input.declared, draft, ctx.lookup, ctx.maxattachments)
    ---@type string[]
    local removed = {}
    for slotId, slot in pairs(slots) do
        if effective[slotId] == nil and input.loadout[slotId] ~= nil then
            removed[#removed + 1] = lib.SlotLabel(slot, 1)
        end
    end
    table.sort(removed)
    local meter = lib.Budget(loadout()._Cost(input.declared, draft, ctx), ctx.budget)
    local prefix = #removed > 0 and "Replaces selected " .. table.concat(removed, ", ") .. ". " or ""
    return prefix .. "Projected Pick X: " .. meter.text
end

function lib.Options(input, row, slots)
    local slot, ctx = slots[row.slot], input.ctx
    ---@type string[]
    local selectedWeapons = {}
    for _, id in ipairs({ "primary", "secondary" }) do
        local value = input.loadout[id]
        if isstring(value) then selectedWeapons[#selectedWeapons + 1] = value --[[@as string]] end
    end
    ---@type PW.LoadoutUIOption[]
    local options = { { id = "", name = "NONE", cost = 0, costText = "", selected = row.item == nil, locked = false } }
    if slot == nil then return options end
    ---@type table<string, boolean>
    local taken = {}
    for index, id in ipairs(loadout()._Items(input.loadout[row.slot]) or {}) do
        if index ~= row.index then taken[id] = true end
    end
    local cross = slot.kind == "perks" and loadout()._PerkPickSet(slots, input.loadout, not slot.deferred) or {}
    for _, entity in ipairs(input.list(slot.kind)) do
        local id = entity.ClassName
        if isstring(id) and loadout()._Matches(slot, entity) and groupFits(slot, entity) then
            local cost = itemCost(slots, slot, id, ctx)
            ---@type PW.LoadoutUIOption
            local option = {
                id = id, name = nameOf(entity, id), cost = cost, costText = costText(slot, entity, cost),
                selected = row.item == id, locked = false,
                description = isstring(entity.Description) and entity.Description or nil
            }
            lockOption(slot, entity, id, ctx, taken, cross, option)
            markNew(option, slot.kind, input.isNew)
            if slot.kind == "perks" then option.description = lib.PerkDescription(entity, selectedWeapons) end
            if slot.kind == "wildcards" and not option.locked and not option.selected then
                option.hint = wildcardPreview(input, row, slots, id)
            end
            options[#options + 1] = option
        end
    end
    return options
end

function lib.Budget(cost, budget)
    if budget <= 0 then
        return { cost = cost, budget = 0, state = "unlimited", text = cost .. " (no limit)", fraction = 0 }
    end
    local state = (cost > budget and "over") or (cost == budget and "full") or "ok"
    return { cost = cost, budget = budget, state = state, text = cost .. " / " .. budget,
        fraction = math.min(cost / budget, 1) }
end

---@param slot PW.LoadoutSlot
---@param items string[]
---@return string|string[]|nil
local function stored(slot, items)
    if #items == 0 then return nil end
    if (slot.count or 1) == 1 and #items == 1 then return items[1] end
    return items
end

---@param slot PW.LoadoutSlot
---@param value any
---@param ctx PW.LoadoutContext
---@param blocked? table<string, boolean>
---@return string|string[]|nil
local function normalizeSlot(slot, value, ctx, blocked)
    ---@type string[]
    local kept = {}
    for _, id in ipairs(loadout()._Items(value) or {}) do
        if #kept >= (slot.count or 1) then break end
        if blocked ~= nil and blocked[id] then continue end
        if slot.kind == "perks" and not slot.deferred then
            kept[#kept + 1] = id -- Ordinary perk repeats stay visible for validation, as in server repair.
            continue
        end
        local def = ctx.lookup(slot.kind, id) or {}
        local conflict = loadout()._ConflictingListPick(slot, id, def, kept, ctx.lookup)
        if conflict == nil then kept[#kept + 1] = id end
    end
    return stored(slot, kept)
end

function lib.Normalize(input, value)
    local ctx = input.ctx
    local wildcard = loadout().WildcardSlot
    ---@type PW.Loadout
    local out = {}
    local cardSlot = input.declared[wildcard]
    if cardSlot ~= nil then out[wildcard] = normalizeSlot(cardSlot, value[wildcard], ctx) end
    local slots = loadout()._EffectiveSlots(input.declared, out, ctx.lookup, ctx.maxattachments)
    ---@type PW.LoadoutSlot[]
    local deferred = {}
    for key, entry in pairs(value) do
        local slot = key ~= buildsKey and slots[key] or nil
        if slot == nil or key == wildcard then continue end
        if slot.deferred then deferred[#deferred + 1] = slot else out[key] = normalizeSlot(slot, entry, ctx) end
    end
    if #deferred > 0 then
        local occupied = loadout()._PerkPickSet(slots, out, false)
        for _, slot in ipairs(deferred) do out[slot.id] = normalizeSlot(slot, value[slot.id], ctx, occupied) end
    end
    local builds = value[buildsKey]
    ---@type table<string, any>
    local keptBuilds = {}
    for slotId, build in pairs(istable(builds) and builds --[[@as table<string, any>]] or {}) do
        local slot = slots[slotId]
        if slot ~= nil and slot.kind == "weapons" and out[slotId] ~= nil and istable(build) then
            keptBuilds[slotId] = table.Copy(build)
        end
    end
    if next(keptBuilds) ~= nil then out[buildsKey] = keptBuilds end
    return out
end

function lib.SetItem(input, rowId, id)
    local slotId, position = string.match(rowId, "^(.-)#(%d+)$")
    local index = tonumber(position) or 1
    slotId = slotId or rowId
    local copy = table.Copy(input.loadout) --[[@as PW.Loadout]]
    local ctx = input.ctx
    local slot = loadout()._EffectiveSlots(input.declared, copy, ctx.lookup, ctx.maxattachments)[slotId]
    if slot == nil or index < 1 or index > (slot.count or 1) then return lib.Normalize(input, copy) end
    local items = loadout()._Items(copy[slotId]) or {}
    local old = items[index]
    ---@type (string|false)[]
    local positions = {}
    for at = 1, math.max(slot.count or 1, #items, index) do positions[at] = items[at] or false end
    positions[index] = (id ~= nil and id ~= "") and id or false
    ---@type string[]
    local list = {}
    for _, item in ipairs(positions) do
        if item then list[#list + 1] = item --[[@as string]] end
    end
    copy[slotId] = stored(slot, list)
    local builds = copy[buildsKey]
    if slot.kind == "weapons" and index == 1 and old ~= positions[index] and istable(builds) then
        (builds --[[@as table<string, any>]])[slotId] = nil
        if next(builds --[[@as table]]) == nil then copy[buildsKey] = nil end
    end
    return lib.Normalize(input, copy)
end
