-- Differential coverage for precise selected-option metadata, never a player verdict cache.

---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value")
    return value
end

---@param class string
---@param id string
---@param option string
---@return boolean
local function legacy(class, id, option)
    local slots = PW.Adapters.CallFor(class, "GetSlots", class, nil) --[[@as PW.Slot[]?]]
    for _, slot in ipairs(slots or {}) do
        if slot.id == id and slot.cosmetic == true then return true end
    end
    local options = PW.Adapters.CallFor(class, "GetOptions", class, id) --[[@as PW.Option[]?]]
    for _, entry in ipairs(options or {}) do
        if entry.id == option and entry.cosmetic == true then return true end
    end
    return false
end

---@class PW.SelectionMetadataSample
---@field class string
---@field slot string
---@field option string
---@field cosmetic boolean

---@param entry PW.BotClassEntry
---@param selected PW.SelectionMetadataSample[]
local function appendSelected(entry, selected)
    for slot, build in pairs(entry.loadout.builds --[[@as table<string, PW.Build>]]) do
        local class = entry.loadout[slot] --[[@as string]]
        for id, option in pairs(build) do
            if isstring(option) then
                local name = option --[[@as string]]
                selected[#selected + 1] = {
                    class = class, slot = id, option = name, cosmetic = legacy(class, id, name)
                }
            end
        end
    end
end

local sampleSize = 32

---@param adapter PW.Adapter
---@param class string
---@param slot string
---@param option string
---@return boolean
local function validatesExactly(adapter, class, slot, option)
    local clean, rejected = PW.Adapters.Call(adapter, "Validate", class, { [slot] = option }) --[[@as any, any]]
    return clean ~= nil and rejected ~= nil and next(rejected) == nil
        and clean[slot] == option and next(clean) == slot and next(clean, slot) == nil
end

---@param adapter PW.Adapter
---@param class string
---@param slot PW.Slot
---@param selected PW.SelectionMetadataSample[]
---@param counts integer[]
---@param classCounts integer[]
local function sampleSlot(adapter, class, slot, selected, counts, classCounts)
    local options = must(PW.Adapters.Call(adapter, "GetOptions", class, slot.id) --[[@as PW.Option[]?]])
    table.sort(options, function(a, b) return a.id < b.id end)
    local slotCounts = { 0, 0 }
    local previous = nil
    for _, option in ipairs(options) do
        local cosmetic = slot.cosmetic == true or option.cosmetic == true
        local arm = cosmetic and 1 or 2
        -- Keep room for the other arm and distribute tuples across weapons and slots.
        if option.id ~= previous and counts[arm] < sampleSize - 1 and classCounts[arm] < 4 and slotCounts[arm] < 2
            and validatesExactly(adapter, class, slot.id, option.id) then
            selected[#selected + 1] = { class = class, slot = slot.id, option = option.id, cosmetic = cosmetic }
            counts[arm], classCounts[arm], slotCounts[arm] = counts[arm] + 1, classCounts[arm] + 1, slotCounts[arm] + 1
            if #selected == sampleSize then return end
        end
        previous = option.id
    end
end

---@param adapter PW.Adapter
---@param class string
---@param selected PW.SelectionMetadataSample[]
---@param counts integer[]
local function sampleWeapon(adapter, class, selected, counts)
    local slots = must(PW.Adapters.Call(adapter, "GetSlots", class, nil) --[[@as PW.Slot[]?]])
    table.sort(slots, function(a, b) return a.id < b.id end)
    local classCounts, previous = { 0, 0 }, nil
    for _, slot in ipairs(slots) do
        if slot.id ~= previous then
            sampleSlot(adapter, class, slot, selected, counts, classCounts)
            if #selected == sampleSize then return end
        end
        previous = slot.id
    end
end

---@param adapter PW.Adapter
---@return PW.SelectionMetadataSample[]
local function catalogueSelections(adapter)
    local classes = must(PW.Adapters.Call(adapter, "ListWeapons") --[[@as PW.WeaponInfo[]?]])
    table.sort(classes, function(a, b) return a.class < b.class end)
    ---@type PW.SelectionMetadataSample[]
    local selected = {}
    local counts, previous = { 0, 0 }, nil
    for _, weapon in ipairs(classes) do
        if weapon.class ~= previous then
            sampleWeapon(adapter, weapon.class, selected, counts)
            if #selected == sampleSize then return selected end
        end
        previous = weapon.class
    end
    return selected
end

---@param selected PW.SelectionMetadataSample[]
---@param stubFn fun(owner: table, key: any): GLuaTest_Stub
---@return integer
local function parityDiscoveryCalls(selected, stubFn)
    local calls, call = 0, PW.Adapters.Call
    stubFn(PW.Adapters, "Call").with(function(owner, method, ...)
        if method == "GetSlots" or method == "GetOptions" or method == "ListWeapons" then calls = calls + 1 end
        return call(owner, method, ...)
    end)
    local lib = must(PW.Loadout)
    local check = must(lib._LiveContext(lib._RegistryLookup).isCosmetic)
    for _, row in ipairs(selected) do
        assert(check(row.class, row.slot, row.option) == row.cosmetic,
            string.format("cosmetic metadata differs for %s/%s/%s", row.class, row.slot, row.option))
    end
    return calls
end

local cases = {
    {
        name = "Selection metadata fixture: sorts and deduplicates IDs, requiring exact validation",
        func = function()
            ---@param values string[]
            ---@return table<string, string>[]
            local function ids(values)
                ---@type table<string, string>[]
                local rows = {}
                for _, id in ipairs(values) do rows[#rows + 1] = { id = id } end
                return rows
            end
            ---@type PW.Adapter
            local adapter = { ClassName = "fixture" } --[[@as any]]
            stub(PW.Adapters, "Call").with(function(owner, method, _, value)
                expect(owner).to.equal(adapter)
                if method == "ListWeapons" then return { { class = "z" }, { class = "a" }, { class = "a" } } end
                if method == "GetSlots" then return ids({ "2", "1", "1" }) end
                if method == "GetOptions" then return ids({ "c", "b", "b", "a", "0" }) end
                local id, option = next(value)
                if option == "0" then return value, { [id] = "rejected" } end
                if option == "a" then return { [id] = "changed" }, {} end
                return value, {}
            end)
            local rows = catalogueSelections(adapter)
            expect(rows).to.deepEqual({
                { class = "a", slot = "1", option = "b", cosmetic = false },
                { class = "a", slot = "1", option = "c", cosmetic = false },
                { class = "a", slot = "2", option = "b", cosmetic = false },
                { class = "a", slot = "2", option = "c", cosmetic = false },
                { class = "z", slot = "1", option = "b", cosmetic = false },
                { class = "z", slot = "1", option = "c", cosmetic = false },
                { class = "z", slot = "2", option = "b", cosmetic = false },
                { class = "z", slot = "2", option = "c", cosmetic = false }
            })
        end
    },
    {
        name = "Selection metadata fixture: bounds the sample and leaves room for late cosmetics",
        func = function()
            ---@type PW.Adapter
            local adapter = { ClassName = "fixture" } --[[@as any]]
            stub(PW.Adapters, "Call").with(function(_, method, class, value)
                if method == "ListWeapons" then
                    ---@type table<string, string>[]
                    local rows = {}
                    for i = 12, 1, -1 do rows[#rows + 1] = { class = string.format("%02d", i) } end
                    return rows
                end
                if method == "GetSlots" then
                    return { { id = "1", cosmetic = class == "12" }, { id = "2" }, { id = "3" } }
                end
                if method == "GetOptions" then
                    return { { id = "a" }, { id = "b", cosmetic = class == "11" }, { id = "c" } }
                end
                return value, {}
            end)
            local rows = catalogueSelections(adapter)
            expect(#rows).to.equal(32)
            expect(rows[31].cosmetic).to.beFalse()
            expect(rows[32]).to.deepEqual({ class = "11", slot = "1", option = "b", cosmetic = true })
        end
    },
    {
        name = "Selection metadata: definitive false is used without enumerating lists; nil keeps legacy fallback",
        func = function()
            ---@type boolean?
            local answer = false
            local precise, lists = 0, 0
            stub(PW.Adapters, "CallFor").with(function(_, method)
                if method == "IsSelectionCosmetic" then precise = precise + 1 return answer end
                lists = lists + 1
                if method == "GetSlots" then return { { id = "1", cosmetic = true } } end
                return {}
            end)
            local lib = must(PW.Loadout)
            local check = must(lib._LiveContext(lib._RegistryLookup).isCosmetic)
            expect(check("fixture", "1", "camo")).to.beFalse()
            expect(precise).to.equal(1)
            expect(lists).to.equal(0)
            answer = nil
            expect(check("fixture", "1", "camo")).to.beTrue()
            expect(lists).to.equal(1)
        end
    },
    {
        name = "Selection metadata: missing adapter and legacy adapter retain the exact list-based answer",
        func = function()
            ---@type PW.Adapter?
            local old = nil
            stub(PW.Adapters, "For").with(function() return old end)
            local lib = must(PW.Loadout)
            local check = must(lib._LiveContext(lib._RegistryLookup).isCosmetic)
            expect(check("missing", "1", "anything")).to.beFalse()
            old = { ClassName = "legacy", GetSlots = function() return {} end,
                GetOptions = function() return { { id = "camo", cosmetic = true } } end } --[[@as any]]
            expect(check("legacy", "1", "camo")).to.beTrue()
            expect(check("legacy", "1", "other")).to.beFalse()
        end
    },
    {
        name = "Selection metadata: mounted ARC9 selected builds agree with legacy without discovery-list calls",
        skip = function() return PW.Arc9 == nil or ARC9 == nil end,
        func = function()
            local adapter = must(PW.WeaponAdapters.Get("arc9")) --[[@as PW.Adapter]]
            assert(adapter.Validate ~= nil, "expected the mounted ARC9 validator")
            local selected = catalogueSelections(adapter)
            assert(#selected > 30, "expected more than 30 distinct valid ARC9 selections, got " .. #selected)
            local cosmetic = 0
            for _, row in ipairs(selected) do
                assert(PW.Adapters.For(row.class) == adapter, "ARC9 does not own " .. row.class)
                row.cosmetic = legacy(row.class, row.slot, row.option)
                if row.cosmetic then cosmetic = cosmetic + 1 end
            end
            assert(cosmetic > 0 and cosmetic < #selected, "expected cosmetic and non-cosmetic ARC9 selections")
            expect(parityDiscoveryCalls(selected, stub)).to.equal(0)
        end
    },
    {
        name = "Selection metadata: actual generated ARC9 selections agree with legacy without discovery-list calls",
        skip = function() return PW.Arc9 == nil or ARC9 == nil end,
        func = function()
            ---@type PW.SelectionMetadataSample[]
            local selected = {}
            for _, entry in ipairs(must(PW._Arc9BotLoadouts).entries) do
                appendSelected(entry, selected)
            end
            assert(#selected > 0, "expected at least one actual generated ARC9 selection")
            expect(parityDiscoveryCalls(selected, stub)).to.equal(0)
        end
    },
    {
        name = "Selection metadata: live blacklist swaps, in-place attachment/category/slot mutations and memo reset",
        skip = function() return PW.Arc9 == nil or ARC9 == nil end,
        cleanup = function(test)
            if test.blacklist ~= nil then must(ARC9).Blacklist = test.blacklist end
            if test.memo ~= nil then must(PW._Arc9).memo = test.memo end
        end,
        func = function(test)
            local arc, lib = must(ARC9), must(PW.Arc9)
            local arcAdapter = must(PW.WeaponAdapters.Get("arc9")) --[[@as PW.Adapter]]
            stub(PW.Adapters, "For").with(function() return arcAdapter end)
            test.blacklist, test.memo = arc.Blacklist, must(PW._Arc9).memo
            local slotCategory = { "fixture" }
            ---@type PW.Arc9SlotTable[]
            local slots = { { Category = slotCategory }, { Category = "universal_camo" },
                { Category = "fixture", Installed = "parent" } }
            ---@type table<string, table<string, any>>
            local atts = { camo = { Category = "fixture", CosmeticOnly = true },
                other = { Category = "fixture" }, parent = { Attachments = { { Category = "fixture" } } } }
            local blacklist = { other = true }
            arc.Blacklist = blacklist
            stub(arc, "GetAttTable").with(function(id) return atts[id] end)
            stub(arc, "GetAttsForCats").with(function(category)
                return table.HasValue(istable(category) and category or { category }, "fixture")
                    and { "camo", "other" } or {}
            end)
            stub(weapons, "GetStored").with(function() return { Attachments = slots } end)
            stub(lib, "ClassSlots").with(function() return slots end)
            -- Legacy is the reference with fresh discovery for each mutation, not stale revision/count verdicts.
            local loadout = must(PW.Loadout)
            local check = must(loadout._LiveContext(loadout._RegistryLookup).isCosmetic)
            local function compare(id, option, expected)
                -- Ask before refreshing the reference memo: same-count mutations must be seen immediately.
                expect(check("fixture", id, option)).to.equal(expected)
                must(PW._Arc9).memo = { values = {} }
                local old = legacy("fixture", id, option)
                expect(old).to.equal(expected)
                expect(check("fixture", id, option)).to.equal(old)
            end
            compare("1", "camo", true)
            blacklist.other, blacklist.camo = nil, true -- same count, same identity
            compare("1", "camo", false)
            blacklist.camo, blacklist.other = nil, true
            compare("1", "camo", true)
            atts.camo.Ignore = true
            compare("1", "camo", false)
            atts.camo.Ignore, atts.camo.AdminOnly = nil, true
            compare("1", "camo", false)
            atts.camo.AdminOnly, atts.camo.CosmeticOnly = nil, false
            compare("1", "camo", false)
            atts.camo.Category = "universal_camo"
            compare("1", "camo", true)
            slotCategory[1] = "unmatched"
            compare("1", "camo", false)
            compare("2", "missing", true)
            slots[2].Hidden = true
            compare("2", "missing", false)
            compare("3.1", "camo", true)
            compare("missing", "camo", false)
            -- Same reset used by shared.lua on reload.
            must(PW._Arc9).memo = { values = {} }
            compare("3.1", "camo", true)
        end
    },
    {
        name = "Selection metadata differential: dynamic owner permissions/costs, wildcard, bans/caps, weighted order",
        cleanup = function(test)
            if test.slots ~= nil then PW._Loadout.slots = test.slots end
        end,
        func = function(test)
            local lib = must(PW.Loadout)
            local optimized, owner, price, cap, allowed = false, 1, 1, 2, true
            local costCalls, wildcardCalls, permissionCalls = 0, 0, 0
            local defs = { primary = { id = "primary", kind = "weapons" },
                wildcard = { id = "wildcard", kind = "wildcards" } }
            local weapon = { Category = "ar" }
            local wildcard = { ModifySlots = function(_, effective)
                wildcardCalls = wildcardCalls + 1
                effective.primary.maxattachments = cap
            end }
            local function lookup(kind) return kind == "wildcards" and wildcard or weapon end
            stub(PW.Adapters, "CallFor").with(function(_, method)
                if method == "IsSelectionCosmetic" then
                    if optimized then return false end
                    return nil
                end
                return {}
            end)
            local ask = PW.Ask
            stub(PW, "Ask").with(function(name, ...)
                if name == "PW_LoadoutCost" then costCalls = costCalls + 1 return price end
                if name == "PW_ValidateLoadout" then
                    permissionCalls = permissionCalls + 1
                    ---@type any
                    local ply = ...
                    return allowed and ply == owner
                end
                return ask(name, ...)
            end)
            local setting = PW.Setting
            local budget, bans = 10, {}
            stub(PW, "Setting").with(function(id)
                if id == "loadout.budget" then return budget end
                if id == "loadout.bannedattachments" then return bans end
                return setting(id)
            end)
            test.slots, PW._Loadout.slots = PW._Loadout.slots, defs
            local loadout = { primary = "fixture", wildcard = "fixture",
                builds = { primary = { ["1"] = "optic" } } }
            local function run(fast)
                optimized = fast
                costCalls, wildcardCalls, permissionCalls = 0, 0, 0
                local ctx = lib._LiveContext(lookup)
                local cost = lib._Cost(defs, loadout, ctx)
                ---@type table[]
                local verdicts = {}
                ---@type PW.BotClassEntry[]
                local pool = {}
                for bot = 1, 2 do
                    local ok, err = lib.Validate(bot --[[@as Player]], table.Copy(loadout), lookup)
                    verdicts[#verdicts + 1] = { ok, err }
                    if ok then pool[#pool + 1] = { ref = tostring(bot), source = "generated", name = "Fixture",
                        loadout = table.Copy(loadout) } end
                end
                ---@type string[]
                local picks = {}
                for _, roll in ipairs({ 0, 0.25, 0.5, 0.75, 1 }) do
                    local entry = must(PW.BotLoadouts).Pick(pool, { ar = 3 }, roll, function() return "ar" end)
                    picks[#picks + 1] = entry ~= nil and entry.ref or "none"
                end
                return { cost, verdicts, picks, costCalls, wildcardCalls, permissionCalls }
            end
            local function compare() expect(run(true)).to.deepEqual(run(false)) end
            compare()
            expect(run(true)[6]).to.equal(2)
            owner, price = 2, 2
            compare()
            allowed = false
            compare()
            allowed, budget = true, 2
            compare()
            budget, cap = 10, 0
            compare()
            cap, bans = 2, { optic = true }
            compare()
        end
    }
}

return { groupName = "PW selected attachment metadata", cases = cases }
