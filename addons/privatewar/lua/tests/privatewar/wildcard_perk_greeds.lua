local loadout = assert(PW.Loadout)
local ui = assert(PW.LoadoutUI)
local declared = PW._Loadout.slots
local greed2, greed3 = "perk2_greed", "perk3_greed"

---@return Player
local function actor()
    return {} --[[@as Player]]
end

---@param value PW.Loadout
---@return PW.LoadoutUIEditorInput
local function inputFor(value)
    return {
        loadout = value, declared = declared, order = PW._Loadout.order,
        ctx = loadout._Context(function() return nil end, loadout._RegistryLookup),
        list = function(kind) return assert(PW.Registries[kind]).GetEnabledList() end
    }
end

---@param rows PW.LoadoutUIRow[]
---@param id string
---@return PW.LoadoutUIRow?
local function findRow(rows, id)
    for _, row in ipairs(rows) do
        if row.id == id then return row end
    end
end

---@param options PW.LoadoutUIOption[]
---@param id string
---@return PW.LoadoutUIOption?
local function findOption(options, id)
    for _, option in ipairs(options) do
        if option.id == id then return option end
    end
end

return {
    groupName = "PW Perk 2 and Perk 3 Greed",
    cases = {
        {
            name = "Two distinct pairs are legal, each wildcard and perk costs one, and a third wildcard is rejected",
            func = function()
                local value = { wildcard = { greed2, greed3 }, perk1 = "ready_up",
                    perk2 = { "adrenaline", "scavenger" }, perk3 = { "ghost", "quiet_steps" }, streak1 = "uav" }
                local ctx = inputFor(value).ctx
                expect(loadout.Validate(actor(), value)).to.beTrue()
                expect(loadout._Cost(declared, value, ctx)).to.equal(7)
                ctx.budget = 6
                expect(loadout._Validate(declared, value, ctx.lookup, ctx)).to.beFalse()
                ctx.budget = 7
                expect(loadout._Validate(declared, value, ctx.lookup, ctx)).to.beTrue()
                local slots = loadout._EffectiveSlots(declared, value, ctx.lookup)
                expect(slots.perk2.count).to.equal(2)
                expect(slots.perk3.count).to.equal(2)
                expect(slots.wildcard.count).to.equal(2)
                for id, slot in pairs(declared) do
                    if id ~= "perk2" and id ~= "perk3" then expect(slots[id]).to.deepEqual(slot) end
                end
                expect(declared.perk2.count or 1).to.equal(1)
                expect(declared.perk3.count or 1).to.equal(1)
                expect(loadout._WildcardStats(value.wildcard, ctx.lookup)).to.deepEqual({})
                local ok, reason = loadout.Validate(actor(), { wildcard = { greed2, greed3, "perk_greed" } })
                expect(ok).to.beFalse()
                expect(reason).to.equal("slot wildcard holds at most 2")
                expect(loadout.Validate(actor(), { wildcard = { greed2, greed3 },
                    perk1 = { "ready_up", "flak_jacket" } })).to.beFalse()
            end
        },
        {
            name = "New Greeds reject cross-group picks and repeated perks even with unlimited budget",
            func = function()
                local crossed = { { wildcard = greed2, perk2 = { "adrenaline", "ghost" } },
                    { wildcard = greed3, perk3 = { "quiet_steps", "adrenaline" } } }
                for _, value in ipairs(crossed) do
                    expect(loadout.Validate(actor(), value)).to.beFalse()
                end
                local duplicates = { { wildcard = greed2, perk2 = { "adrenaline", "adrenaline" } },
                    { wildcard = greed3, perk3 = { "ghost", "ghost" } } }
                for _, value in ipairs(duplicates) do
                    local expected = table.Copy(value) --[[@as PW.Loadout]]
                    local input = inputFor(value)
                    input.ctx.budget = 0
                    local ok, reason = loadout.Validate(actor(), value)
                    expect(ok).to.beFalse()
                    expect(reason).to.exist()
                    local status = loadout._ClassStatus(declared, value, input.ctx)
                    expect(status.available).to.beFalse()
                    expect(status.reason).to.equal(reason)
                    expect(status.removed).to.deepEqual({})
                    expect(value).to.deepEqual(expected)
                    -- Repair represents a single pick in the two-position wildcard slot as a list.
                    expected.wildcard = { value.wildcard }
                    expect(status.loadout).to.deepEqual(expected)
                    expect(ui.Editor(input).check).to.equal(reason)
                end
                local ok, reason = loadout.Validate(actor(), { wildcard = { greed2, greed2 }, perk2 = "adrenaline" })
                expect(ok).to.beFalse()
                expect(reason).to.equal("wildcard perk2_greed is picked twice")
                expect(loadout.Validate(actor(), { wildcard = { "perk_greed", greed3 },
                    perk1 = { "ready_up", "ready_up" }, perk3 = { "ghost", "quiet_steps" } })).to.beTrue()
            end
        },
        {
            name = "Editor lists both registry wildcards and permits only eligible different perks in their extra rows",
            func = function()
                local input = inputFor({ perk2 = "adrenaline", perk3 = "quiet_steps" })
                local model = ui.Editor(input)
                local row = assert(findRow(model.rows, "wildcard#1"))
                local choices = ui.Options(input, row, model.slots)
                expect(assert(findOption(choices, "perk_greed")).name).to.equal("Perk 1 Greed")
                expect(assert(findOption(choices, greed2)).name).to.equal("Perk 2 Greed")
                expect(assert(findOption(choices, greed3)).name).to.equal("Perk 3 Greed")
                input.loadout = ui.SetItem(input, row.id, greed2)
                input.loadout = ui.SetItem(input, "wildcard#2", greed3)
                model = ui.Editor(input)
                local second2 = assert(findRow(model.rows, "perk2#2"))
                choices = ui.Options(input, second2, model.slots)
                expect(assert(findOption(choices, "adrenaline")).locked).to.beTrue()
                expect(assert(findOption(choices, "scavenger")).locked).to.beFalse()
                expect(findOption(choices, "ghost")).to.beNil()
                local second3 = assert(findRow(model.rows, "perk3#2"))
                choices = ui.Options(input, second3, model.slots)
                expect(assert(findOption(choices, "quiet_steps")).locked).to.beTrue()
                expect(assert(findOption(choices, "ghost")).locked).to.beFalse()
                expect(assert(findOption(choices, "continuity")).locked).to.beFalse()
                expect(findOption(choices, "adrenaline")).to.beNil()
                input.loadout = ui.SetItem(input, second2.id, "scavenger")
                input.loadout = ui.SetItem(input, second3.id, "ghost")
                expect(ui.Editor(input).cost).to.equal(6)
                expect(ui.Editor(input).check).to.beNil()
                input.loadout = ui.SetItem(input, "wildcard#1", nil)
                expect(input.loadout.perk2).to.equal("adrenaline")
                expect(input.loadout.perk3).to.deepEqual({ "quiet_steps", "ghost" })
                expect(ui.Editor(input).cost).to.equal(4)
            end
        },
        {
            name = "Distinct issuance resolves slot rules only for a repeated id and is safe to apply again",
            func = function()
                local lookups = 0
                ---@type PW.LoadoutLookup
                local function lookup(kind, id)
                    lookups = lookups + 1
                    return loadout._RegistryLookup(kind, id)
                end
                local raw = { wildcard = greed2, perk2 = { "scavenger", "adrenaline", "scavenger" } }
                local clean = loadout._DistinctLoadout(raw, declared, lookup)
                expect(clean.perk2).to.deepEqual({ "scavenger", "adrenaline" })
                expect(raw.perk2).to.deepEqual({ "scavenger", "adrenaline", "scavenger" })
                expect(lookups).to.equal(1)
                expect(loadout._DistinctLoadout(clean, declared, lookup) == clean).to.beTrue()
                expect(lookups).to.equal(1)
            end
        },
        {
            name = "Repair keeps legal pairs and trims extras only when their wildcard is gone or unavailable",
            func = function()
                local value = { wildcard = { greed2, greed3 }, perk2 = { "adrenaline", "scavenger" },
                    perk3 = { "ghost", "quiet_steps" } }
                local input = inputFor(value)
                local ctx = input.ctx
                local repaired, removed = loadout._RepairClass(declared, value, ctx)
                expect(repaired).to.deepEqual(value)
                expect(removed).to.deepEqual({})
                local without = { wildcard = greed2, perk2 = value.perk2, perk3 = value.perk3 }
                repaired, removed = loadout._RepairClass(declared, without, ctx)
                expect(repaired.perk2).to.deepEqual(value.perk2)
                expect(repaired.perk3).to.equal("ghost")
                expect(removed).to.deepEqual({ "quiet_steps (too many in perk3)" })
                ctx.lookup = function(kind, id)
                    if kind == "wildcards" and id == greed2 then return nil end
                    return loadout._RegistryLookup(kind, id)
                end
                expect(loadout._Validate(declared, value, ctx.lookup, ctx)).to.beFalse()
                local ok, reason = loadout._Validate(declared, { wildcard = greed2 }, ctx.lookup, ctx)
                expect(ok).to.beFalse()
                expect(reason).to.equal("perk2_greed is not in the kind wildcards")
                repaired, removed = loadout._RepairClass(declared, value, ctx)
                expect(repaired.perk2).to.equal("adrenaline")
                expect(repaired.perk3).to.deepEqual(value.perk3)
                expect(repaired.wildcard).to.deepEqual({ greed3 })
                expect(removed).to.deepEqual({ "scavenger (too many in perk2)", "perk2_greed (not available)" })
                expect(loadout._Validate(declared, repaired, ctx.lookup, ctx)).to.beTrue()
            end
        }
    }
}
