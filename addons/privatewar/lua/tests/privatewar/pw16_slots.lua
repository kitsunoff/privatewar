-- PW16 class rules, exercised with the real wildcard definitions and small catalogue fixtures.
-- Inherited T-4.1 through T-4.7 coverage stays in loadout, loadout_budget, wildcards, perks,
-- equipment, streaks and loadout_classes. Equipment grants and Specialist scoring have their own suites.

local catalogue = {
    weapons = { pwt_rifle = { Category = "ar", Cost = 7 }, pwt_sidearm = { Category = "pistol" } },
    equipment = {
        pwt_frag = { Category = "lethal", Weapon = "pwt_frag_swep" },
        pwt_mine = { Category = "lethal", Weapon = "pwt_mine_swep" },
        pwt_charge = { Category = "lethal", Weapon = "pwt_charge_swep" },
        pwt_alias = { Category = "lethal", Weapon = "pwt_frag_swep" },
        pwt_flash = { Category = "tactical", Weapon = "pwt_flash_swep" },
        pwt_heal = { Category = "tactical" }, pwt_speed = { Category = "tactical", Cost = 2 }
    },
    perks = {
        ready_up = { Group = 1 }, stockpile = { Group = 1 }, restock = { Group = 1 },
        fleet_foot = { Group = 1, Cost = 4 }, flash_guard = { Group = 1, Cost = 2 },
        soft_landing = { Group = 1, Cost = 3 }, continuity = { Group = 3 }
    },
    streaks = { pwt_uav = { Kills = 4 } }
}

---@type PW.LoadoutLookup
local function lookup(kind, id)
    if kind == "wildcards" then return PW.Loadout._RegistryLookup(kind, id) end
    local group = catalogue[kind]
    return group ~= nil and group[id] or nil
end

---@param budget? number
---@return PW.LoadoutContext
local function context(budget)
    return { lookup = lookup, budget = budget or 10, maxattachments = 5 }
end

---@param value PW.Loadout
---@param ctx? PW.LoadoutContext
---@return boolean, string?
local function validate(value, ctx)
    ctx = ctx or context()
    return PW.Loadout._Validate(PW._Loadout.slots, value, ctx.lookup, ctx)
end

---@param lines string[]
---@param id string
---@param reason string
---@return boolean
local function reported(lines, id, reason)
    for _, line in ipairs(lines) do
        if line:find(id, 1, true) and line:lower():find(reason, 1, true) then return true end
    end
    return false
end

return {
    groupName = "PW16 wildcard loadout rules",
    cases = {
        {
            name = "Registry: Double Lethal, Double Tactical and Specialist each cost one point",
            func = function()
                for _, id in ipairs({ "double_lethal", "double_tactical", "specialist" }) do
                    local def = lookup("wildcards", id)
                    expect(def).to.exist()
                    expect(isfunction((def or {}).ModifySlots)).to.beTrue()
                    expect(PW.Loadout._Cost(PW._Loadout.slots, { wildcard = id }, context())).to.equal(1)
                end
            end
        },
        {
            name = "Dual equipment: only the selected category has two distinct positions; empty and single are legal",
            func = function()
                for _, case in ipairs({
                    { card = "double_lethal", slot = "lethal", other = "tactical", a = "pwt_frag", b = "pwt_mine" },
                    { card = "double_tactical", slot = "tactical", other = "lethal", a = "pwt_flash", b = "pwt_heal" }
                }) do
                    local declared = PW._Loadout.slots
                    local snapshot = table.Copy(declared)
                    local slots = PW.Loadout._EffectiveSlots(declared, { wildcard = case.card }, lookup)
                    expect((slots[case.slot] or {}).count).to.equal(2)
                    expect((slots[case.slot] or {}).distinct).to.beTrue()
                    expect((slots[case.slot] or {}).filter).to.deepEqual({ case.slot })
                    expect(slots[case.other]).to.beNil()
                    expect(slots.wildcard.count).to.equal(2)
                    expect(declared).to.deepEqual(snapshot)
                    expect(validate({ wildcard = case.card })).to.beTrue()
                    expect(validate({ wildcard = case.card, [case.slot] = case.a })).to.beTrue()
                    expect(validate({ wildcard = case.card, [case.slot] = { case.a, case.b } })).to.beTrue()
                    expect(validate({ [case.slot] = { case.a, case.b } })).to.beFalse()
                end
            end
        },
        {
            name = "Dual equipment: reject the other category, wrong kind, duplicates, excess and malformed arrays",
            func = function()
                local ctx = context(0)
                for _, value in ipairs({
                    { wildcard = "double_lethal", lethal = { "pwt_frag", "pwt_mine" }, tactical = "pwt_flash" },
                    { wildcard = "double_tactical", tactical = { "pwt_flash", "pwt_heal" }, lethal = "pwt_frag" },
                    { wildcard = "double_lethal", lethal = { "pwt_frag", "pwt_flash" } },
                    { wildcard = "double_lethal", lethal = { "pwt_frag", "stockpile" } },
                    { wildcard = "double_lethal", lethal = { "pwt_frag", "pwt_frag" } },
                    { wildcard = "double_lethal", lethal = { "pwt_frag", "pwt_mine", "pwt_charge" } },
                    { wildcard = "double_lethal", lethal = { [1] = "pwt_frag", [4] = "pwt_mine" } },
                    { wildcard = "double_tactical", tactical = { "pwt_flash", hidden = "pwt_heal" } },
                    { wildcard = { "double_tactical", "double_tactical" }, tactical = "pwt_flash" },
                    { wildcard = { "double_tactical", "specialist", "perk_greed" } }
                }) do
                    expect(validate(value --[[@as PW.Loadout]], ctx)).to.beFalse()
                end
            end
        },
        {
            name = "Dual equipment: reject conflicts before transforms and repair the first legal card in either order",
            func = function()
                local orders = { { "double_lethal", "double_tactical" }, { "double_tactical", "double_lethal" } }
                for _, cards in ipairs(orders) do
                    local raw = { wildcard = cards, lethal = { "pwt_mine", "pwt_frag" },
                        tactical = { "pwt_heal", "pwt_flash" } }
                    local slots = PW._Loadout.slots
                    local snapshot = table.Copy(raw)
                    local ok, why = validate(raw)
                    expect(ok).to.beFalse()
                    expect((why or ""):lower():find("conflict", 1, true)).to.exist()
                    local invalid = PW.Loadout._EffectiveSlots(slots, raw, lookup)
                    expect(invalid.lethal).to.deepEqual(slots.lethal)
                    expect(invalid.tactical).to.deepEqual(slots.tactical)
                    local fixed, removed = PW.Loadout._RepairClass(slots, raw, context())
                    local slot = cards[1] == "double_lethal" and "lethal" or "tactical"
                    local other = slot == "lethal" and "tactical" or "lethal"
                    expect(PW.Loadout._Items(fixed.wildcard)).to.deepEqual({ cards[1] })
                    expect(fixed[slot]).to.deepEqual(raw[slot])
                    expect(fixed[other]).to.beNil()
                    expect(reported(removed, cards[2], "conflict")).to.beTrue()
                    expect(reported(removed, raw[other][1], "")).to.beTrue()
                    expect(validate(fixed)).to.beTrue()
                    expect(raw).to.deepEqual(snapshot)
                end
            end
        },
        {
            name = "Dual equipment: shared grenade SWEP and shared ammo are separate resource conflicts",
            func = function()
                stub(weapons, "GetStored").with(function(class)
                    if class == "pwt_frag_swep" or class == "pwt_charge_swep" then
                        return { Primary = { Ammo = "pwt_shared_ammo" } }
                    end
                    if class == "pwt_mine_swep" then return { Primary = { Ammo = "pwt_mine_ammo" } } end
                end)
                local classPair = { wildcard = "double_lethal", lethal = { "pwt_frag", "pwt_alias" } }
                local classOk, classWhy = validate(classPair)
                expect(classOk).to.beFalse()
                expect((classWhy or ""):lower():find("weapon", 1, true)).to.exist()
                local ammoPair = { wildcard = "double_lethal", lethal = { "pwt_frag", "pwt_charge" } }
                local ammoOk, ammoWhy = validate(ammoPair)
                expect(ammoOk).to.beFalse()
                expect((ammoWhy or ""):lower():find("ammo", 1, true)).to.exist()
                local raw = { wildcard = "double_lethal",
                    lethal = { "pwt_frag", "pwt_alias", "pwt_charge", "pwt_mine" } }
                local fixed, removed = PW.Loadout._RepairClass(PW._Loadout.slots, raw, context())
                expect(fixed.lethal).to.deepEqual({ "pwt_frag", "pwt_mine" })
                expect(reported(removed, "pwt_alias", "weapon")).to.beTrue()
                expect(reported(removed, "pwt_charge", "ammo")).to.beTrue()
                expect(validate(fixed)).to.beTrue()
            end
        },
        {
            name = "Repair: a locked or unavailable wildcard never shapes the server copy; originals are unchanged",
            func = function()
                local raw = { wildcard = { "double_lethal", "double_tactical" }, lethal = "pwt_frag",
                    tactical = { "pwt_heal", "pwt_flash" } }
                local snapshot = table.Copy(raw)
                local ctx = context()
                ctx.isUnlocked = function(kind, id) return kind ~= "wildcards" or id ~= "double_lethal" end
                local repaired, removed = PW.Loadout._RepairClass(PW._Loadout.slots, raw, ctx)
                expect(PW.Loadout._Items(repaired.wildcard)).to.deepEqual({ "double_tactical" })
                expect(repaired.tactical).to.deepEqual(raw.tactical)
                expect(repaired.lethal).to.beNil()
                expect(reported(removed, "double_lethal", "locked")).to.beTrue()
                ctx.lookup = function(kind, id)
                    if kind == "wildcards" then return nil end
                    return lookup(kind, id)
                end
                repaired, removed = PW.Loadout._RepairClass(PW._Loadout.slots, raw, ctx)
                expect(repaired.wildcard).to.beNil()
                expect(repaired.lethal).to.equal("pwt_frag")
                expect(repaired.tactical).to.equal("pwt_heal")
                expect(reported(removed, "double_tactical", "not available")).to.beTrue()
                expect(raw).to.deepEqual(snapshot)
            end
        },
        {
            name = "Repair: keep the first legal unique dual picks and report each removal",
            func = function()
                local raw = { wildcard = { "double_lethal", "double_lethal" }, lethal = {
                    "pwt_missing", "pwt_mine", "pwt_mine", "pwt_flash", "pwt_frag", "pwt_charge"
                } }
                local ctx = context()
                ctx.isUnlocked = function(kind, id) return kind ~= "equipment" or id ~= "pwt_frag" end
                local fixed, removed = PW.Loadout._RepairClass(PW._Loadout.slots, raw, ctx)
                expect(fixed.lethal).to.deepEqual({ "pwt_mine", "pwt_charge" })
                expect(PW.Loadout._Items(fixed.wildcard)).to.deepEqual({ "double_lethal" })
                expect(reported(removed, "pwt_missing", "not available")).to.beTrue()
                expect(reported(removed, "pwt_mine", "twice") or reported(removed, "pwt_mine", "duplicate")).to.beTrue()
                expect(reported(removed, "pwt_flash", "fit")).to.beTrue()
                expect(reported(removed, "pwt_frag", "locked")).to.beTrue()
                expect(reported(removed, "double_lethal", "")).to.beTrue()
                expect(validate(fixed)).to.beTrue()
                raw.lethal = { "pwt_mine", "pwt_frag", "pwt_charge" }
                fixed, removed = PW.Loadout._RepairClass(PW._Loadout.slots, raw, context())
                expect(fixed.lethal).to.deepEqual({ "pwt_mine", "pwt_frag" })
                expect(reported(removed, "pwt_charge", "too many")).to.beTrue()
            end
        },
        {
            name = "Budget: charge both picks and the card, not displaced equipment; a lower budget marks N/A",
            func = function()
                local slots, ctx = PW._Loadout.slots, context()
                local classic = { primary = "pwt_rifle", lethal = "pwt_frag", tactical = "pwt_flash" }
                expect(PW.Loadout._Cost(slots, classic, ctx)).to.equal(9)
                local dual = { primary = "pwt_rifle", tactical = { "pwt_flash", "pwt_heal" },
                    wildcard = "double_tactical" }
                expect(PW.Loadout._Cost(slots, dual, ctx)).to.equal(10)
                local incompatible = table.Copy(dual)
                incompatible.lethal = "pwt_frag"
                expect(PW.Loadout._Cost(slots, incompatible, ctx)).to.equal(10)
                expect(PW.Loadout._ClassStatus(slots, dual, ctx).available).to.beTrue()
                local status = PW.Loadout._ClassStatus(slots, dual, context(9))
                expect(status.available).to.beFalse()
                expect((status.reason or ""):find("budget", 1, true)).to.exist()
                expect(status.loadout.tactical).to.deepEqual(dual.tactical)
                expect(#status.removed).to.equal(0)
                expect(validate(dual, context(0))).to.beTrue()
                stub(PW, "Ask").with(function(name, item)
                    if name == "PW_LoadoutCost" and item.id == "pwt_heal" then return 2 end
                end)
                expect(PW.Loadout._Cost(slots, dual, ctx)).to.equal(11)
                expect(validate(dual, ctx)).to.beFalse()
            end
        },
        {
            name = "Specialist: three free same-group perks replace Classic slots, with the card as point ten",
            func = function()
                local value = { primary = "pwt_rifle", secondary = "pwt_sidearm", perk1 = "ready_up",
                    wildcard = "specialist", specialist = { "fleet_foot", "soft_landing", "flash_guard" } }
                local declared, ctx = PW._Loadout.slots, context()
                expect(PW.Loadout.GetSlot("specialist")).to.beNil()
                local slots = PW.Loadout._EffectiveSlots(declared, value, lookup)
                expect((slots.specialist or {}).kind).to.equal("perks")
                expect((slots.specialist or {}).count).to.equal(3)
                expect((slots.specialist or {}).group).to.beNil()
                expect(slots.streak1).to.beNil()
                expect(slots.streak2).to.beNil()
                expect(slots.streak3).to.beNil()
                expect(validate(value)).to.beTrue()
                expect(PW.Loadout._Cost(declared, value, ctx)).to.equal(10)
                expect(validate(value, context(9))).to.beFalse()
                expect(validate(value, context(0))).to.beTrue()
                local fixed, removed = PW.Loadout._RepairClass(declared, value, ctx)
                expect(fixed.specialist).to.deepEqual(value.specialist)
                expect(#removed).to.equal(0)
                local ordinary = assert(PW.Perks)._PerkIds({ "perk1", "specialist" }, slots, value)
                expect(ordinary).to.deepEqual({ "ready_up" })
            end
        },
        {
            name = "Specialist: refuse missing card, wrong kind, duplicates, Greed overlap, excess and malformed lists",
            func = function()
                for _, value in ipairs({
                    { specialist = { "stockpile" } },
                    { wildcard = "specialist", specialist = { "pwt_uav" } },
                    { wildcard = "specialist", specialist = { "stockpile", "stockpile" } },
                    { wildcard = "specialist", specialist = { "stockpile" }, perk1 = "stockpile" },
                    { wildcard = { "specialist", "perk_greed" }, perk1 = { "ready_up", "stockpile" },
                        specialist = { "soft_landing", "stockpile" } },
                    { wildcard = "specialist",
                        specialist = { "fleet_foot", "flash_guard", "stockpile", "soft_landing" } },
                    { wildcard = "specialist", specialist = { [1] = "stockpile", [7] = "soft_landing" } },
                    { wildcard = "specialist", specialist = { "stockpile", milestone = "soft_landing" } },
                    { wildcard = "specialist", streak1 = "pwt_uav", specialist = { "stockpile" } }
                }) do
                    expect(validate(value --[[@as PW.Loadout]], context(0))).to.beFalse()
                end
                expect(validate({ wildcard = "specialist" })).to.beTrue()
                expect(validate({ wildcard = "specialist", specialist = "stockpile" })).to.beTrue()
            end
        },
        {
            name = "Specialist repair: keep spawn perks, prune invalid rewards, and restore Classic without the card",
            func = function()
                local raw = { wildcard = { "specialist", "perk_greed" }, perk1 = { "ready_up", "stockpile" },
                    specialist = { "stockpile", "flash_guard", "pwt_missing", "fleet_foot", "soft_landing" },
                    streak1 = "pwt_uav" }
                local snapshot = table.Copy(raw)
                ---@type PW.LoadoutContext
                local ctx = { lookup = lookup, budget = 10, maxattachments = 5,
                    isUnlocked = function(kind, id) return kind ~= "perks" or id ~= "flash_guard" end }
                local fixed, removed = PW.Loadout._RepairClass(PW._Loadout.slots, raw, ctx)
                expect(fixed.perk1).to.deepEqual(raw.perk1)
                expect(fixed.specialist).to.deepEqual({ "fleet_foot", "soft_landing" })
                expect(fixed.streak1).to.beNil()
                expect(reported(removed, "stockpile", "")).to.beTrue()
                expect(reported(removed, "flash_guard", "locked")).to.beTrue()
                expect(reported(removed, "pwt_missing", "not available")).to.beTrue()
                expect(validate(fixed)).to.beTrue()
                fixed, removed = PW.Loadout._RepairClass(PW._Loadout.slots, raw, {
                    lookup = lookup, budget = 10, maxattachments = 5,
                    isUnlocked = function(kind, id) return kind ~= "wildcards" or id ~= "specialist" end
                })
                expect(PW.Loadout._Items(fixed.wildcard)).to.deepEqual({ "perk_greed" })
                expect(fixed.streak1).to.equal("pwt_uav")
                expect(fixed.specialist).to.beNil()
                expect(reported(removed, "specialist", "locked")).to.beTrue()
                expect(raw).to.deepEqual(snapshot)
            end
        },
        {
            name = "Composition: one dual card fits with Greed or Specialist, never a third wildcard or equipment pick",
            func = function()
                local greedy = { wildcard = { "double_tactical", "perk_greed" }, perk1 = { "restock", "stockpile" },
                    tactical = { "pwt_heal", "pwt_speed" } }
                expect(validate(greedy)).to.beTrue()
                expect(PW.Loadout._Cost(PW._Loadout.slots, greedy, context())).to.equal(7)
                ---@type PW.Loadout
                local specialist = { wildcard = { "specialist", "double_tactical" },
                    perk1 = "restock", specialist = { "stockpile", "soft_landing", "fleet_foot" },
                    tactical = { "pwt_heal", "pwt_speed" } }
                expect(validate(specialist)).to.beTrue()
                expect(PW.Loadout._Cost(PW._Loadout.slots, specialist, context())).to.equal(6)
                specialist.tactical = { "pwt_heal", "pwt_speed", "pwt_flash" }
                expect(validate(specialist)).to.beFalse()
            end
        },
        {
            name = "Availability: disabled equipment, perks or streaks prevent their cards without a silent fallback",
            func = function()
                local get = PW.Modules.Get
                local unavailable = "equipment"
                stub(PW.Modules, "Get").with(function(id)
                    if id == unavailable then return { IsValid = function() return false end } end
                    return get(id)
                end)
                for _, check in ipairs({
                    { owner = "equipment", card = "double_lethal" },
                    { owner = "equipment", card = "double_tactical" },
                    { owner = "perks", card = "specialist" },
                    { owner = "streaks", card = "specialist" }
                }) do
                    unavailable = check.owner
                    local value = { primary = "pwt_rifle", wildcard = check.card }
                    local valid, reason = validate(value)
                    expect(valid).to.beFalse()
                    expect((reason or ""):lower():find(check.owner, 1, true)).to.exist()
                    local status = PW.Loadout._ClassStatus(PW._Loadout.slots, value, context())
                    expect(status.available).to.beFalse()
                    expect((status.reason or ""):lower():find(check.owner, 1, true)).to.exist()
                    expect(value.wildcard).to.equal(check.card)
                end
            end
        }
    }
}
