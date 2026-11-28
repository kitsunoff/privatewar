-- Progression rebalance step 3a: the core and tail curves in force (changes/planned/progression-rebalance.md "Step
-- plan" 3; 06-progression.md d.2 revision and d.4, 2026-11-28). Pure cases over plain numbers, plain content and the
-- autounlock computation with fake weapons: the core sum stays at about 120 matches while the core grows, m(L) and the
-- tail keep their shape, levels round-trip from XP, a migrated save never loses a level, K = 5 per category (starters
-- count), per-weapon caps, core-relative level cards, 3-digit UI text, and the runtime equals the simulation. No bots.

---Fails the case when a value is nil; returns it narrowed for the type checker.
---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.ProgressionLib
local function lib()
    return must(PW.Progression)
end

---@return PW.AutoUnlockLib
local function auto()
    return must(PW.AutoUnlock)
end

---@param over? table<string, any>
---@return fun(id: string): any
local function reader(over)
    local values = over or {}
    return function(id) return values[id] end
end

---@param coreLevels integer
---@param over? table<string, any>
---@param caps? table<string, integer>
---@return PW.ProgressionParams
local function params(coreLevels, over, caps)
    return lib()._Params(reader(over), { coreLevels = coreLevels, caps = caps or {} })
end

---@param costs integer[]
---@param from integer
---@param to integer
---@return number
local function sumOf(costs, from, to)
    local total = 0
    for i = from, to do total = total + costs[i] end
    return total
end

---Runs fn with the given core of this realm and restores the previous core even when fn fails.
---@param core PW.ProgressionCore?
---@param fn fun()
local function withCore(core, fn)
    local previous = rawget(lib(), "_Core")
    lib()._SetCore(core)
    local ok, err = pcall(fn)
    rawset(lib(), "_Core", previous)
    if not ok then error(err, 0) end
end

---A fake weapon for the autounlock computation: near damage sets its rank, options are counted per slot.
---@param class string
---@param category string
---@param damage number
---@param optionCounts? integer[]
---@param starter? boolean
---@return PW.AutoUnlockWeapon
local function weapon(class, category, damage, optionCounts, starter)
    ---@type PW.AutoUnlockSlot[]
    local slots = {}
    for s, count in ipairs(optionCounts or {}) do
        ---@type PW.AutoUnlockOption[]
        local options = {}
        for i = 1, count do
            options[i] = { id = string.format("%s_s%d_o%02d", class, s, i), stats = { recoil = 1 - i * 0.01 } }
        end
        slots[s] = { id = tostring(s), options = options }
    end
    return { class = class, category = category, stats = { damageNear = damage, rpm = 600 }, slots = slots,
        starter = starter }
end

---n weapons of one category, weakest (index 1) to strongest.
---@param category string
---@param n integer
---@param optionCounts? integer[]
---@return PW.AutoUnlockWeapon[]
local function category(category, n, optionCounts)
    ---@type PW.AutoUnlockWeapon[]
    local list = {}
    for i = 1, n do list[i] = weapon(string.format("%s_%02d", category, i), category, 10 + i * 4, optionCounts) end
    return list
end

---@param lists PW.AutoUnlockWeapon[][]
---@return PW.AutoUnlockWeapon[]
local function join(lists)
    ---@type PW.AutoUnlockWeapon[]
    local out = {}
    for _, list in ipairs(lists) do
        for _, item in ipairs(list) do out[#out + 1] = item end
    end
    return out
end

---@param over? table<string, any>
---@param extras? table<string, integer[]>
---@return PW.AutoUnlockPlan
local function plan(over, extras)
    return { model = lib()._RuntimeModel(params(96, over)), extras = extras or {} }
end

---@param list PW.AutoUnlockWeapon[]
---@param over? table<string, any>
---@param extras? table<string, integer[]>
---@return PW.AutoUnlockResult
local function compute(list, over, extras)
    return auto()._Compute(list, auto().Weights, { maxLevel = 500, maxWeaponLevel = 40 }, plan(over, extras))
end

return {
    groupName = "PW progression core and tail",
    cases = {
        {
            name = "Settings: counter to 500, weapon caps to 40, 9 900 and 1 800 XP per match-equivalent",
            func = function()
                local p = lib()._Params(reader(), { coreLevels = 96, caps = {} })
                expect(p.maxLevel).to.equal(500)
                expect(p.maxWeaponLevel).to.equal(40)
                expect(p.matchXp).to.equal(9900)
                expect(p.weaponMatchXp).to.equal(1800)
                expect(p.coreLevels).to.equal(96)
                local custom = params(96, { ["progression.matchxp"] = 5000, ["progression.weaponmatchxp"] = 900,
                    ["progression.weaponlevelcap"] = 30 })
                expect(custom.matchXp).to.equal(5000)
                expect(custom.weaponMatchXp).to.equal(900)
                expect(lib()._RuntimeModel(custom).weaponMax).to.equal(30)
            end
        },
        {
            name = "Core sum: about 120 matches for every core length; more content makes the core longer",
            func = function()
                for _, core in ipairs({ 96, 130, 180, 200 }) do
                    local costs = lib()._AccountCosts(params(core, { ["progression.matchxp"] = 10000 }))
                    expect(#costs).to.equal(499)
                    expect(math.abs(sumOf(costs, 1, core - 1) / 10000 - 120) < 0.6).to.beTrue()
                end
                local small = compute(join({ category("ar", 3), category("smg", 4) }))
                ---@type PW.AutoUnlockWeapon[][]
                local many = {}
                for c = 1, 30 do many[c] = category(string.format("c%02d", c), 5) end
                local large = compute(join(many), nil, { perks = { 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2 } })
                expect(small.coreLevels).to.equal(96)
                expect(must(large.coreLevels) > 96).to.beTrue()
                local costs = lib()._AccountCosts(params(must(large.coreLevels), { ["progression.matchxp"] = 10000 }))
                expect(math.abs(sumOf(costs, 1, must(large.coreLevels) - 1) / 10000 - 120) < 0.6).to.beTrue()
            end
        },
        {
            name = "m(L): from 0.5 to the cap 2, monotone in the core; the tail is a flat 1.5 matches to level 500",
            func = function()
                for _, core in ipairs({ 96, 150 }) do
                    local costs = lib()._AccountCosts(params(core, { ["progression.matchxp"] = 10000 }))
                    expect(costs[1]).to.equal(5000)
                    expect(costs[core - 1]).to.equal(20000)
                    for level = 2, core - 1 do
                        expect(costs[level] >= costs[level - 1] and costs[level] <= 20000).to.beTrue()
                    end
                    for level = core, 499 do expect(costs[level]).to.equal(15000) end
                end
                expect(lib()._XpToNextLevel(params(96), 1)).to.equal(4950)
                expect(lib()._XpToNextLevel(params(96), 500)).to.equal(0)
            end
        },
        {
            name = "Level from XP: round trip at the boundaries, past the core and at the 500 cap",
            func = function()
                local p = params(96)
                local costs = lib()._AccountCosts(p)
                local level, into, need = lib()._PlayerLevel(p, 0)
                expect(level).to.equal(1)
                expect(into).to.equal(0)
                expect(need).to.equal(4950)
                for _, target in ipairs({ 2, 50, 96, 97, 123, 250, 499 }) do
                    local at = sumOf(costs, 1, target - 1)
                    level, into, need = lib()._PlayerLevel(p, at)
                    expect(level).to.equal(target)
                    expect(into).to.equal(0)
                    expect(need).to.equal(costs[target])
                    expect(lib()._PlayerLevel(p, at - 1)).to.equal(target - 1)
                end
                local top = sumOf(costs, 1, 499)
                level, into, need = lib()._PlayerLevel(p, top * 3)
                expect(level).to.equal(500)
                expect(need).to.equal(0)
                expect(lib()._Fraction(into, need)).to.equal(1)
            end
        },
        {
            name = "Saves: an old save keeps max(old level, recomputed level); unlocks by level are never lost",
            func = function()
                local legacy = lib().LegacyCurve
                local p = params(96)
                for _, old in ipairs({ 3, 10, 30, 55 }) do
                    local xp = lib()._XpForLevel(old, legacy.xpBase, legacy.xpExp)
                    local weaponXp = lib()._XpForLevel(5, legacy.weaponBase, legacy.weaponExp)
                    local file = lib()._FileFromJson({ v = 2, xp = xp, weapons = { pwt_old = weaponXp } })
                    local floor = must(file.floor)
                    expect(floor.level).to.equal(old)
                    expect(floor.weapons.pwt_old).to.equal(5)
                    local recomputed = lib()._PlayerLevel(p, xp)
                    local shown = lib()._PlayerLevel(p, xp, floor.level)
                    expect(shown).to.equal(math.max(old, recomputed))
                    expect(shown >= old).to.beTrue()
                    expect((lib()._WeaponLevel(p, weaponXp, "pwt_old", floor.weapons.pwt_old)) >= 5).to.beTrue()
                end
                -- Old level 3 (3 297 XP) is below the new level 2 threshold: the floor holds it at 3.
                expect(lib()._PlayerLevel(p, 3297)).to.equal(1)
                expect(lib()._PlayerLevel(p, 3297, 3)).to.equal(3)
                -- Old level 30 is recomputed higher: the new curve wins.
                local thirty = lib()._XpForLevel(30, legacy.xpBase, legacy.xpExp)
                expect((lib()._PlayerLevel(p, thirty, 30)) > 30).to.beTrue()
                -- A migrated file (floor present) keeps its stored floor; a new file has floor 1; the JSON round trip
                -- keeps it and the file version stays 2.
                local kept = lib()._FileFromJson({ v = 2, xp = 0, weapons = { pwt_a = 10 },
                    floor = { level = 7, weapons = { pwt_a = 4, pwt_gone = 9 } } })
                expect(must(kept.floor).level).to.equal(7)
                expect(must(kept.floor).weapons.pwt_a).to.equal(4)
                expect(must(kept.floor).weapons.pwt_gone).to.beNil()
                expect(must(lib()._FileFromJson(nil).floor).level).to.equal(1)
                local again = lib()._FileFromJson(util.JSONToTable(util.TableToJSON(lib()._FileToJson(kept))))
                expect(again.v).to.equal(2)
                expect(must(again.floor).level).to.equal(7)
                expect(must(again.floor).weapons.pwt_a).to.equal(4)
            end
        },
        {
            name = "Saves: the server uses the uploaded floor and the wire carries it; bad floors are clamped",
            func = function()
                local store = lib()._NewStore({ read = reader(), publish = function() end, notify = function() end,
                    core = function() return { coreLevels = 96, caps = {} } end })
                local ply = { IsValid = function() return true end, IsBot = function() return false end,
                    SetNW2Int = function() end } --[[@as Player]]
                local checked = lib()._CheckState({ xp = 3297, weapons = { pwt_a = 1600 },
                    floor = { level = 3, weapons = { pwt_a = 3, pwt_none = 8, bad = -1 } } })
                expect(checked.floor.weapons.pwt_none).to.beNil()
                expect(checked.floor.weapons.bad).to.beNil()
                lib()._SetState(store, ply, checked)
                expect(lib()._Level(store, ply)).to.equal(3)
                expect(lib()._WeaponLevelOf(store, ply, "pwt_a")).to.equal(3)
                ---@type any[]
                local buffer = {}
                local position = 0
                ---@param v any
                local push = function(v) buffer[#buffer + 1] = v end
                local writer = { uint = push, string = push, bool = push }
                local readNext = function()
                    position = position + 1
                    return buffer[position]
                end
                local readerOf = { uint = function() return readNext() or 0 end,
                    string = function() return readNext() or "" end, bool = function() return readNext() == true end }
                lib()._EncodeState(checked, writer --[[@as PW.ProgressionWriter]])
                local decoded = lib()._CheckState(lib()._DecodeState(readerOf --[[@as PW.ProgressionReader]]))
                expect(decoded.floor.level).to.equal(3)
                expect(decoded.floor.weapons.pwt_a).to.equal(3)
                expect(lib()._CheckFloor({ level = 1e9, weapons = { a = 0 } }).level).to.equal(1)
                expect(lib().UploadMaxBytes < 65536).to.beTrue()
            end
        },
        {
            name = "K = 5: evenly across the ranking, the weakest and the strongest included; starters count",
            func = function()
                ---@type PW.SimWeapon[]
                local plain = {}
                for i = 1, 12 do plain[i] = { id = "w" .. i, slots = {} } end
                local core = lib()._SimCoreSet(plain, 5)
                expect(table.Count(core)).to.equal(5)
                expect(core[1] and core[4] and core[7] and core[9] and core[12]).to.beTrue()
                plain[6].starter = true
                core = lib()._SimCoreSet(plain, 5)
                expect(table.Count(core)).to.equal(5)
                expect(core[1] and core[4] and core[6] and core[9] and core[12]).to.beTrue()
                local list = category("ar", 12)
                list[6].starter = true
                local result = compute(list)
                local coreLevels = must(result.coreLevels)
                local inCore = 0
                for _, level in pairs(result.weapons) do inCore = inCore + (level <= coreLevels and 1 or 0) end
                expect(inCore).to.equal(5)
                expect(result.weapons.ar_06).to.equal(1)
                expect(result.weapons.ar_01).to.equal(1)
                expect(result.weapons.ar_12 <= coreLevels).to.beTrue()
                expect(result.weapons.ar_02 > coreLevels).to.beTrue()
                expect(result.weapons.ar_02 <= 500).to.beTrue()
            end
        },
        {
            name = "K = 5: a category with 5 or fewer weapons is all core; 1-2 per category open at the start",
            func = function()
                local result = compute(join({ category("ar", 5), category("pi", 3) }))
                local coreLevels = must(result.coreLevels)
                local open = 0
                for _, level in pairs(result.weapons) do
                    expect(level <= coreLevels).to.beTrue()
                    open = open + (level == 1 and 1 or 0)
                end
                expect(open).to.equal(3)
                ---@type table<integer, integer>
                local per = {}
                for _, level in pairs(result.weapons) do
                    if level > 1 then per[level] = (per[level] or 0) + 1 end
                end
                for _, count in pairs(per) do expect(count).to.equal(1) end
            end
        },
        {
            name = "Weapon cap: the option count bounded 10..40 (weaponlevelcap); a full track is about 20 matches",
            func = function()
                local result = compute({ weapon("a", "ar", 20, { 1, 2 }), weapon("b", "ar", 30, { 5, 5, 5, 10 }),
                    weapon("c", "ar", 40, { 20, 20, 20 }), weapon("d", "ar", 50) })
                local caps = must(result.caps)
                expect(caps.a).to.equal(10)
                expect(caps.b).to.equal(25)
                expect(caps.c).to.equal(40)
                expect(caps.d).to.equal(10)
                expect(must(compute({ weapon("c", "ar", 40, { 20, 20, 20 }) },
                    { ["progression.weaponlevelcap"] = 30 }).caps).c).to.equal(30)
                for _, level in pairs(result.attachments.b) do expect(level >= 1 and level <= 25).to.beTrue() end
                local p = params(96, nil, caps)
                expect(lib()._WeaponCap(p, "b")).to.equal(25)
                expect(lib()._WeaponCap(p, "unknown")).to.equal(10)
                local costs = lib()._WeaponCosts(p, 25)
                expect(#costs).to.equal(24)
                expect(math.abs(sumOf(costs, 1, 24) / 1800 - 20) < 0.1).to.beTrue()
                expect(costs[1] <= 1800).to.beTrue()
                local level, _, need = lib()._WeaponLevel(p, 10 ^ 8, "b")
                expect(level).to.equal(25)
                expect(need).to.equal(0)
            end
        },
        {
            name = "Level cards: 20 % and 40 % of the core and the end of the core, for cores of 96 and 150",
            func = function()
                expect(lib()._CoreLevelOf(0.2, 96)).to.equal(19)
                expect(lib()._CoreLevelOf(0.4, 96)).to.equal(38)
                expect(lib()._CoreLevelOf(1, 96)).to.equal(96)
                expect(lib()._CoreLevelOf(0.2, 150)).to.equal(30)
                expect(lib()._CoreLevelOf(0.4, 150)).to.equal(60)
                expect(lib()._CoreLevelOf(1, 150)).to.equal(150)
                local registry = must(PW.Registries.cards)
                for _, case in ipairs({ { 96, 19, 38, 96 }, { 150, 30, 60, 150 } }) do
                    withCore({ coreLevels = case[1], caps = {} }, function()
                        for index, id in ipairs({ "level_20", "level_40", "level_55" }) do
                            local entry = must(registry.GetStored(id))
                            expect(must(PW.Unlocks)._Spec(entry.Unlock).level).to.equal(case[index + 1])
                        end
                        expect(lib().GetCoreLevels()).to.equal(case[1])
                    end)
                end
            end
        },
        {
            name = "UI: 3-digit levels and weapon caps up to 40 format without a 2-digit assumption",
            func = function()
                local progress = must(must(PW.UI).Progress)
                local view = progress.LevelView(123, 1500, 14850)
                expect(view.title).to.equal("LEVEL 123")
                expect(view.xpText).to.equal("1,500 / 14,850 XP")
                expect(progress.LevelView(500, 0, 0).xpText).to.equal("Max level")
                local rows = progress.Weapons({ a = { Name = "A" }, b = { Name = "B" } }, { a = 10 ^ 7, b = 50 },
                    function(xp) if xp > 1000 then return 40, 0, 0, 40 end return 12, 50, 3600, 40 end)
                local cards = progress.WeaponCards(rows)
                expect(cards[1].badge).to.equal("LV 40")
                expect(cards[1].text).to.equal("Max level (40)")
                expect(cards[2].text).to.equal("50 / 3,600 XP to level 13 of 40")
                local summary = must(progress.SummaryRows({ xp = 30000, levelBefore = 99, levelAfter = 101,
                    weapons = { { class = "a", before = 9, after = 12 } }, medals = {} }))
                expect(summary[2][2]).to.equal("99 > 101")
                expect(summary[3][2]).to.equal("LV 9 > 12")
            end
        },
        {
            name = "Runtime equals simulation: placement, core, levels after 10/40/120/300 matches and options",
            func = function()
                local list = join({ category("ar", 9, { 3, 3, 2 }), category("smg", 6, { 4, 4 }),
                    category("pi", 3, { 2 }) })
                list[2].starter = true
                local extras = { perks = { 1, 3, 4 }, streaks = { 1 }, equipment = {} }
                local result = compute(list, nil, extras)
                local model = lib()._RuntimeModel(params(96))
                local content = must(result.content)
                local simPlan = lib().SimulatePlan(model, content)
                expect(simPlan.coreLevels).to.equal(result.coreLevels)
                for class, level in pairs(result.weapons) do expect(simPlan.weapons[class]).to.equal(level) end
                local p = params(must(result.coreLevels))
                for _, matches in ipairs({ 10, 40, 120, 300 }) do
                    local sim = lib().Simulate(model, { matches = matches, xpPerMatch = 9900, content = content })
                    expect(sim.level).to.equal(lib()._PlayerLevel(p, matches * 9900))
                end
                local first = content.categories.ar[1]
                local options = lib().SimulateOptions(model, first)
                expect(options.cap).to.equal(must(result.caps)[first.id])
                ---@type integer[]
                local runtime = {}
                for _, level in pairs(result.attachments[first.id]) do runtime[#runtime + 1] = level end
                table.sort(runtime)
                expect(table.concat(runtime, ",")).to.equal(table.concat(options.levels, ","))
            end
        },
        {
            name = "Run: the core length and the weapon caps reach progression; the setting off restores the default",
            func = function()
                expect(auto().Version >= 3).to.beTrue()
                local adapter = {
                    ClassName = "fake", IsAvailable = function() return true end,
                    Claims = function() return true end, ListWeapons = function() return {} end,
                    GetBaseStats = function(_, class) return { damageNear = class == "pwt_ct_b" and 40 or 20 } end,
                    GetSlots = function() return { { id = "1", name = "Muzzle", cosmetic = false } } end,
                    GetOptions = function()
                        ---@type PW.Option[]
                        local options = {}
                        for i = 1, 14 do options[i] = { id = "o" .. i, name = "O" .. i, cosmetic = false } end
                        return options
                    end,
                    GetOptionStats = function() return nil end, GetOptionSetKey = function() return "set" end
                } --[[@as PW.Adapter]]
                local enabled = true
                local env = {
                    setting = function(id)
                        if id == "progression.autounlock" then return enabled end
                        return nil
                    end,
                    adapterFor = function() return adapter end,
                    call = function(target, method, ...)
                        local fn = (target --[[@as table<string, any>]])[method]
                        if isfunction(fn) then return fn(target, ...) end
                        return nil
                    end,
                    read = function() return nil end, write = function() end,
                    hash = function(text) return util.CRC(text) end, clock = SysTime, log = function() end
                }
                local reg = PW.Registry.New("weapons", { log = function() end })
                reg.Register({ Category = "ar", Kind = "gun" }, "pwt_ct_a")
                reg.Register({ Category = "ar", Kind = "gun" }, "pwt_ct_b")
                reg.ResolveAll()
                withCore(nil, function()
                    local run = auto().Run(reg, env --[[@as PW.AutoUnlockEnv]])
                    local result = must(run.result)
                    local core = lib()._CoreState()
                    expect(core.coreLevels).to.equal(result.coreLevels)
                    expect(core.caps.pwt_ct_a).to.equal(14)
                    expect(lib().GetWeaponCap("pwt_ct_a")).to.equal(14)
                    enabled = false
                    auto().Run(reg, env --[[@as PW.AutoUnlockEnv]])
                    expect(lib()._CoreState().coreLevels).to.equal(96)
                    expect(lib()._CoreState().caps.pwt_ct_a).to.beNil()
                end)
            end
        }
    }
}
