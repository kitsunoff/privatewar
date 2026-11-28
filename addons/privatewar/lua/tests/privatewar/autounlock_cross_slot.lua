-- Progression rebalance step 2: the cross-slot attachment spread of autounlock
-- (changes/planned/progression-rebalance.md "Step plan" 2, decisions Q14, Q15, Q17, Q18; 06-progression.md d.2
-- revision 2026-11-28). Pure cases on fake option stats and Run cases with a fake adapter and fresh registries (the
-- engine registry is not touched). The weapon level cap stays 30 in this step; the simulation of step 1 shares the
-- same pure functions.

---Fails the case when a value is nil; returns it narrowed for the type checker.
---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.AutoUnlockLib
local function lib()
    return must(PW.AutoUnlock)
end

---@return PW.AutoUnlockWeights
local function weights()
    return table.Copy(lib().Weights)
end

local weaponCap = 30

---@return PW.Stats
local function baseStats()
    return { damageNear = 30, damageFar = 20, rangeNear = 10, rangeFar = 40, rpm = 700, recoil = 1, spread = 0.01,
        adsTime = 0.3, sprintToFire = 0.3, moveMult = 0.9, magazine = 30 }
end

---A slot of `n` options with stats; option i of slot s reduces recoil by i * step (a larger i is a larger gain).
---@param s integer
---@param n integer
---@param plain? integer how many extra options without stats
---@return PW.AutoUnlockSlot
local function slotOf(s, n, plain)
    ---@type PW.AutoUnlockOption[]
    local options = {}
    for i = 1, n do
        options[#options + 1] = { id = string.format("s%d_o%02d", s, i), stats = { recoil = 1 - 0.01 * i - 0.001 * s } }
    end
    for i = 1, plain or 0 do options[#options + 1] = { id = string.format("s%d_p%02d", s, i) } end
    return { id = tostring(s), options = options }
end

---@param slots PW.AutoUnlockSlot[]
---@return PW.AutoUnlockWeapon
local function gun(slots)
    return { class = "w", category = "ar", stats = baseStats(), slots = slots }
end

---@param res PW.AutoUnlockOptionRes
---@return table<integer, integer>
local function perLevel(res)
    ---@type table<integer, integer>
    local per = {}
    for _, level in pairs(res.levels) do per[level] = (per[level] or 0) + 1 end
    return per
end

---@param levels integer[]
---@return integer
local function mostPerLevel(levels)
    ---@type table<integer, integer>
    local per = {}
    local most = 0
    for _, level in ipairs(levels) do
        per[level] = (per[level] or 0) + 1
        most = math.max(most, per[level])
    end
    return most
end

---A weapon of `total` options over `slots` slots (as even as possible), all with stats.
---@param total integer
---@param slots integer
---@return PW.AutoUnlockWeapon
local function gunOf(total, slots)
    ---@type PW.AutoUnlockSlot[]
    local list = {}
    for s = 1, slots do
        local n = math.floor(total / slots) + ((s <= total % slots) and 1 or 0)
        list[s] = slotOf(s, n)
    end
    return gun(list)
end

---A fake adapter: stats, slots and options from tables.
---@param data table fields stats, slots, options ("class|slot"), optionStats (by option id)
---@return PW.Adapter
local function fakeAdapter(data)
    return {
        ClassName = "fake",
        IsAvailable = function() return true end,
        Claims = function() return true end,
        ListWeapons = function() return {} end,
        GetBaseStats = function(_, class) return data.stats[class] or {} end,
        GetSlots = function(_, class) return (data.slots or {})[class] or {} end,
        GetOptions = function(_, class, slot) return (data.options or {})[class .. "|" .. slot] or {} end,
        GetOptionStats = function(_, _, _, option) return (data.optionStats or {})[option] end,
        GetOptionSetKey = function() return "set1" end
    } --[[@as PW.Adapter]]
end

---@param adapter PW.Adapter
---@return PW.AutoUnlockEnv env, string[] logs
local function fakeEnv(adapter)
    ---@type string[]
    local logs = {}
    ---@type table<string, string>
    local files = {}
    local env = {
        setting = function(id)
            if id == "progression.autounlock" then return true end
            if id == "progression.maxlevel" then return 55 end
            if id == "progression.maxweaponlevel" then return weaponCap end
            return nil
        end,
        adapterFor = function() return adapter end,
        call = function(target, method, ...)
            local fn = (target --[[@as table<string, any>]])[method]
            if isfunction(fn) then return fn(target, ...) end
            return nil
        end,
        read = function(path) return files[path] end,
        write = function(path, text) files[path] = text end,
        hash = function(text) return util.CRC(text) .. ":" .. #text end,
        clock = SysTime,
        log = function(message) logs[#logs + 1] = message end
    }
    return env, logs
end

---One gun with a stat slot, a slot of options without stats and a cosmetic slot.
---@return table<string, table<string, any>> entries, table data
local function fixture()
    local entries = { ar_a = { Category = "ar", Kind = "gun" }, ar_b = { Category = "ar", Kind = "gun" } }
    local data = {
        stats = { ar_a = baseStats(), ar_b = baseStats() },
        slots = { ar_a = { { id = "1", name = "Muzzle", cosmetic = false },
            { id = "2", name = "Optic", cosmetic = false },
            { id = "3", name = "Skin", cosmetic = true } } },
        options = {
            ["ar_a|1"] = { { id = "comp", name = "Comp", cosmetic = false },
                { id = "supp", name = "Supp", cosmetic = false }, { id = "flash", name = "Flash", cosmetic = false } },
            ["ar_a|2"] = { { id = "red", name = "Red dot", cosmetic = false },
                { id = "holo", name = "Holo", cosmetic = false }, { id = "tint", name = "Tint", cosmetic = true } },
            ["ar_a|3"] = { { id = "gold", name = "Gold", cosmetic = true } }
        },
        optionStats = { comp = { recoil = 0.8 }, supp = { recoil = 0.9, range = 1.1 }, flash = { spread = 0.98 } }
    }
    return entries, data
end

---@param entries table<string, table<string, any>>
---@return PW.Registry
local function registry(entries)
    local reg = PW.Registry.New("weapons", { log = function() end })
    for class, fields in pairs(entries) do reg.Register(table.Copy(fields), class) end
    reg.ResolveAll()
    return reg
end

---Live case: the non-cosmetic options of one slot with their stats.
---@param adapter PW.Adapter
---@param class string
---@param slotId PW.SlotId
---@return PW.AutoUnlockOption[]
local function liveOptions(adapter, class, slotId)
    ---@type PW.AutoUnlockOption[]
    local options = {}
    local list = PW.Adapters.Call(adapter, "GetOptions", class, slotId) --[[@as PW.Option[]? ]]
    for _, option in ipairs(list or {}) do
        local stats = not option.cosmetic and PW.Adapters.Call(adapter, "GetOptionStats", class, slotId, option.id)
        if not option.cosmetic then
            options[#options + 1] = { id = option.id, stats = istable(stats) and stats or nil }
        end
    end
    return options
end

---Live case: the non-cosmetic slots of an engine weapon with option stats, as the computation sees them.
---@param class string
---@return PW.AutoUnlockSlot[]
local function liveSlots(class)
    local adapter = must(PW.Adapters.For(class))
    ---@type PW.AutoUnlockSlot[]
    local slots = {}
    local list = PW.Adapters.Call(adapter, "GetSlots", class, nil) --[[@as PW.Slot[]? ]]
    for _, slot in ipairs(list or {}) do
        if not slot.cosmetic then
            slots[#slots + 1] = { id = slot.id, options = liveOptions(adapter, class, slot.id) }
        end
    end
    return slots
end

---Live case: options per weapon level 1..weaponCap as text.
---@param levels table<string, integer>
---@return string text, integer first, integer most
local function histogram(levels)
    ---@type table<integer, integer>
    local per = {}
    local first, most = math.huge, 0
    for _, level in pairs(levels) do
        per[level] = (per[level] or 0) + 1
        first = math.min(first, level)
        most = math.max(most, per[level])
    end
    ---@type string[]
    local out = {}
    for level = 1, weaponCap do out[#out + 1] = tostring(per[level] or 0) end
    return table.concat(out, " "), first, most
end

return {
    groupName = "PW autounlock cross-slot spread",
    cases = {
        {
            name = "Cross-slot: options open round-robin, consecutive levels come from different slots",
            func = function()
                ---@type PW.AutoUnlockSlot[]
                local slots = {}
                for s = 1, 5 do slots[s] = slotOf(s, 3) end
                local res = lib()._WeaponOptions(gun(slots), weights(), weaponCap)
                expect(#res.order).to.equal(15)
                for i = 2, #res.order do expect(res.order[i].slot).notTo.equal(res.order[i - 1].slot) end
                -- Each slot opens its options weakest first; every slot gets its first option before any second one.
                ---@type table<integer, integer>
                local seen = {}
                for i, item in ipairs(res.order) do
                    seen[item.slot] = (seen[item.slot] or 0) + 1
                    expect(item.id).to.equal(string.format("s%d_o%02d", item.slot, seen[item.slot]))
                    if i <= 5 then expect(seen[item.slot]).to.equal(1) end
                end
                -- A round ordered by gain would end and start with the same slot: the next round starts elsewhere.
                local order = lib()._OptionOrder({
                    { ranked = { { id = "a1", gain = 0.1 }, { id = "a2", gain = 0.5 } }, plain = {} },
                    { ranked = { { id = "b1", gain = 0.2 }, { id = "b2", gain = 0.3 } }, plain = {} }
                })
                ---@type string[]
                local ids = {}
                for i, item in ipairs(order) do ids[i] = item.id end
                expect(table.concat(ids, ",")).to.equal("a1,b1,a2,b2")
            end
        },
        {
            name = "Cross-slot: one starter option opens at weapon level 1 or 2",
            func = function()
                for _, shape in ipairs({ { 1, 1 }, { 5, 2 }, { 15, 5 }, { 40, 6 }, { 107, 9 } }) do
                    local res = lib()._WeaponOptions(gunOf(shape[1], shape[2]), weights(), weaponCap)
                    local first = math.huge
                    for _, level in pairs(res.levels) do first = math.min(first, level) end
                    expect(first <= 2).to.beTrue()
                    if shape[1] < weaponCap then expect(perLevel(res)[first]).to.equal(1) end
                end
                expect(lib()._OptionLevels(1, weaponCap, 2, 10)[1]).to.equal(2)
            end
        },
        {
            name = "Cross-slot: a typical weapon (5 slots x 3 options) has no desert in weapon levels 1..15",
            func = function()
                local res = lib()._WeaponOptions(gunOf(15, 5), weights(), weaponCap)
                local per = perLevel(res)
                for level = 2, 10 do expect(per[level]).to.equal(1) end
                local last = 1
                for level = 2, 15 do
                    if per[level] ~= nil then
                        expect(level - last <= 3).to.beTrue()
                        last = level
                    end
                end
                expect(15 - last < 3).to.beTrue()
                for _, level in pairs(res.levels) do expect(level >= 1 and level <= weaponCap).to.beTrue() end
            end
        },
        {
            name = "Cross-slot: no clump, at most ceil(options / cap) + 1 per level for 10, 30 and 107 options",
            func = function()
                for _, total in ipairs({ 10, 30, 107 }) do
                    local levels = lib()._OptionLevels(total, weaponCap, 2, 10)
                    expect(#levels).to.equal(total)
                    expect(mostPerLevel(levels) <= math.ceil(total / weaponCap) + 1).to.beTrue()
                    for i, level in ipairs(levels) do
                        expect(level >= 1 and level <= weaponCap).to.beTrue()
                        if i > 1 then expect(level >= levels[i - 1]).to.beTrue() end
                    end
                    local res = lib()._WeaponOptions(gunOf(total, 7), weights(), weaponCap)
                    expect(table.Count(res.levels)).to.equal(total)
                    local most = 0
                    for _, count in pairs(perLevel(res)) do most = math.max(most, count) end
                    expect(most <= math.ceil(total / weaponCap) + 1).to.beTrue()
                end
                -- Front-loading: levels 2..10 are denser than the rest when the options do not fill the cap.
                local levels = lib()._OptionLevels(20, weaponCap, 2, 10)
                local early = 0
                for _, level in ipairs(levels) do if level <= 10 then early = early + 1 end end
                expect(early).to.equal(9)
                expect(levels[20] > 20).to.beTrue()
            end
        },
        {
            name = "Cross-slot: options without stats are spread between the ranked ones and counted",
            func = function()
                local res = lib()._WeaponOptions(gun({ slotOf(1, 4), slotOf(2, 0, 4), slotOf(3, 3, 2) }), weights(),
                    weaponCap)
                expect(res.noStats).to.equal(6)
                local low, high = res.levels.s3_o01, res.levels.s3_o03
                expect(res.levels.s3_p01 > low and res.levels.s3_p01 < high).to.beTrue()
                expect(res.levels.s3_p02 > low and res.levels.s3_p02 < high).to.beTrue()
                expect(res.levels.s3_p01).notTo.equal(res.levels.s3_p02)
                ---@type table<integer, boolean>
                local plainLevels = {}
                for i = 1, 4 do plainLevels[res.levels[string.format("s2_p%02d", i)]] = true end
                expect(table.Count(plainLevels)).to.equal(4)
                -- A weapon whose options all lack stats still opens one per level from the starter level, not the
                -- middle of the cap.
                local only = lib()._WeaponOptions(gun({ slotOf(1, 0, 3) }), weights(), weaponCap)
                expect(only.levels.s1_p01).to.equal(2)
                expect(only.levels.s1_p03).to.equal(4)
                local result = lib()._Compute({ gun({ slotOf(1, 4), slotOf(2, 0, 4) }) }, weights(),
                    { maxLevel = 55, maxWeaponLevel = weaponCap })
                expect(result.report.noStats).to.equal(4)
                expect(result.report.options).to.equal(8)
            end
        },
        {
            name = "Cross-slot: an option in several slots keeps its lowest level and is counted once",
            func = function()
                local a = slotOf(1, 3)
                local b = slotOf(2, 2)
                table.insert(b.options, 1, { id = "s1_o03", stats = { recoil = 0.999 } })
                local res = lib()._WeaponOptions(gun({ a, b }), weights(), weaponCap)
                local result = lib()._Compute({ gun({ a, b }) }, weights(),
                    { maxLevel = 55, maxWeaponLevel = weaponCap })
                expect(result.report.options).to.equal(5)
                expect(table.Count(res.levels)).to.equal(5)
                -- s1_o03 is the weakest option of slot 2 and opens in the first round, not as the third of slot 1.
                expect(res.levels.s1_o03 <= 3).to.beTrue()
                ---@type table<integer, boolean>
                local used = {}
                for _, level in pairs(res.levels) do used[level] = true end
                for level = 2, 6 do expect(used[level]).to.beTrue() end
            end
        },
        {
            name = "Cross-slot: deterministic, independent of the input order of the options",
            func = function()
                local slots = { slotOf(1, 6, 2), slotOf(2, 4), slotOf(3, 5, 1) }
                local first = lib()._WeaponOptions(gun(slots), weights(), weaponCap)
                local again = lib()._WeaponOptions(gun(table.Copy(slots)), weights(), weaponCap)
                expect(lib()._Canonical(first.levels)).to.equal(lib()._Canonical(again.levels))
                ---@type PW.AutoUnlockSlot[]
                local reversed = {}
                for s, slot in ipairs(slots) do
                    ---@type PW.AutoUnlockOption[]
                    local options = {}
                    for i = #slot.options, 1, -1 do options[#options + 1] = slot.options[i] end
                    reversed[s] = { id = slot.id, options = options }
                end
                local shuffled = lib()._WeaponOptions(gun(reversed), weights(), weaponCap)
                expect(lib()._Canonical(shuffled.levels)).to.equal(lib()._Canonical(first.levels))
                -- Equal gains are broken by slot order, then by id.
                local order = lib()._OptionOrder({
                    { ranked = { { id = "z", gain = 0 }, { id = "y", gain = 0 } }, plain = {} },
                    { ranked = { { id = "x", gain = 0 } }, plain = {} }
                })
                expect(order[1].id .. order[2].id .. order[3].id).to.equal("yxz")
            end
        },
        {
            name = "Run: cosmetics get no level; hand-curated levels still win; the report and cache version follow",
            func = function()
                expect(lib().Version >= 2).to.beTrue()
                local entries, data = fixture()
                entries.ar_a.Attachments = { comp = { Unlock = 29 } }
                local reg = registry(entries)
                local env, logs = fakeEnv(fakeAdapter(data))
                local run = lib().Run(reg, env)
                local result = must(run.result)
                local levels = must(result.attachments.ar_a)
                expect(levels.gold).to.beNil()
                expect(levels.tint).to.beNil()
                expect(table.Count(levels)).to.equal(5)
                expect(result.report.noStats).to.equal(2)
                local atts = must(must(reg.Get("ar_a")).Attachments) --[[@as table<string, table<string, any>>]]
                expect(atts.comp.Unlock).to.equal(29)
                expect(atts.supp.Unlock).to.equal(levels.supp)
                expect(atts.red.Unlock).to.equal(levels.red)
                expect(atts.gold).to.beNil()
                local first = math.huge
                for _, level in pairs(levels) do first = math.min(first, level) end
                expect(first <= 2).to.beTrue()
                expect(string.find(logs[#logs], "spread between ranked", 1, true)).toNot.beNil()
            end
        },
        {
            name = "Simulation: the rebalance model uses the same order and level functions as autounlock",
            func = function()
                local progression = must(PW.Progression)
                local model = progression.SimModels.rebalance
                for _, counts in ipairs({ { 3, 2 }, { 5, 4, 6, 3 }, { 30, 30, 30 } }) do
                    local plan = progression.SimulateOptions(model, { id = "w", slots = counts })
                    local total = #plan.levels
                    local expected = lib()._OptionLevels(total, plan.cap, model.starterLevel, model.fastUntil)
                    expect(table.concat(plan.levels, ",")).to.equal(table.concat(expected, ","))
                    ---@type PW.AutoUnlockOrderSlot[]
                    local slots = {}
                    for s, count in ipairs(counts) do
                        slots[s] = { ranked = {}, plain = {} }
                        for i = 1, count do slots[s].ranked[i] = { id = string.format("%d_%03d", s, i), gain = i } end
                    end
                    ---@type integer[]
                    local slotIndex = {}
                    for i, item in ipairs(lib()._OptionOrder(slots)) do slotIndex[i] = item.slot end
                    expect(table.concat(plan.slots, ",")).to.equal(table.concat(slotIndex, ","))
                end
            end
        },
        {
            name = "Live: the largest ARC9 weapons keep the per-level bound and a starter; levels are printed",
            skip = rawget(_G, "ARC9") == nil,
            func = function()
                local env = lib()._DefaultEnv()
                env.read = function() return nil end
                env.write = function() end
                local result = must(lib().Run(must(PW.Weapons), env).result)
                ---@type { class: string, count: integer }[]
                local sizes = {}
                for class, levels in pairs(result.attachments) do
                    sizes[#sizes + 1] = { class = class, count = table.Count(levels) }
                end
                table.sort(sizes, function(a, b)
                    if a.count ~= b.count then return a.count > b.count end
                    return a.class < b.class
                end)
                expect(#sizes).to.beGreaterThan(0)
                for i = 1, math.min(3, #sizes) do
                    local size = sizes[i]
                    local text, first, most = histogram(result.attachments[size.class])
                    print(string.format("[PW] autounlock cross-slot %s (%d options) after: %s", size.class, size.count,
                        text))
                    -- The 2026-11-07 per-slot spread of the same weapon, for comparison only (legacy helper).
                    ---@type table<string, integer>
                    local before = {}
                    for _, slot in ipairs(liveSlots(size.class)) do
                        local res = lib()._SlotLevels(slot, PW.Adapters.Call(must(PW.Adapters.For(size.class)),
                            "GetBaseStats", size.class) or {}, weights(), weaponCap)
                        for id, level in pairs(res.levels) do before[id] = math.min(before[id] or level, level) end
                    end
                    print(string.format("[PW] autounlock cross-slot %s (%d options) before: %s", size.class,
                        table.Count(before), histogram(before)))
                    expect(first <= 2).to.beTrue()
                    expect(most <= math.ceil(size.count / weaponCap) + 1).to.beTrue()
                end
            end
        }
    }
}
