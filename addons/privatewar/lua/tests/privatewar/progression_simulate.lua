-- Progression rebalance step 1: the pure pacing simulation (changes/planned/progression-rebalance.md "Step plan" 1;
-- 06-progression.md d.2 revision and d.4, 2026-11-28). Pure cases over plain content descriptions: the current curves
-- reproduce the numbers of the record's "Current state", the rebalance model keeps its invariants (core sum, core
-- length, m(L) shape, tail, K = 5, weapon cap, starter, no clump) and the dev command prints a table. No players.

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

---@param prefix string
---@param n integer
---@param slots? integer[]
---@return PW.SimWeapon[]
local function weapons(prefix, n, slots)
    ---@type PW.SimWeapon[]
    local list = {}
    for i = 1, n do list[i] = { id = string.format("%s%02d", prefix, i), slots = slots or { 3, 2 } } end
    return list
end

---A content with `categories` categories of `perCategory` weapons and the given extra counts (all locked now).
---@param categories integer
---@param perCategory integer
---@param extras integer per kind
---@return PW.SimContent
local function content(categories, perCategory, extras)
    ---@type PW.SimContent
    local out = { categories = {}, extras = {} }
    for c = 1, categories do
        local name = string.format("cat%02d", c)
        out.categories[name] = weapons(name .. "_", perCategory)
    end
    for _, kind in ipairs({ "perks", "streaks", "equipment" }) do
        ---@type integer[]
        local levels = {}
        for i = 1, extras do levels[i] = 2 + i end
        out.extras[kind] = levels
    end
    return out
end

---@param values number[]
---@param from integer
---@param to integer
---@return number
local function sumOf(values, from, to)
    local total = 0
    for i = from, to do total = total + values[i] end
    return total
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

return {
    groupName = "PW progression simulate",
    cases = {
        {
            name = "Current curves: about 122 600 XP to next at level 55, 303 matches to 55 at 9 900 XP per match",
            func = function()
                local current = lib().SimModels.current
                expect(lib()._XpToNext(55, current.xpBase, current.xpExp)).to.equal(122584)
                local account = lib()._SimCurrentCosts(current)
                expect(#account).to.equal(54)
                local matches = sumOf(account, 1, 54) / 9900
                expect(matches > 303 and matches < 304).to.beTrue()
                local opts = { matches = 303, xpPerMatch = 9900, content = content(1, 3, 0) }
                expect(lib().Simulate(current, opts).level).to.equal(54)
                opts.matches = 304
                expect(lib().Simulate(current, opts).level).to.equal(55)
            end
        },
        {
            name = "Current curves: about 161 matches to weapon level 30 at 1 800 weapon XP per match",
            func = function()
                local current = lib().SimModels.current
                local opts = { matches = 161, xpPerMatch = 9900, weaponXpPerMatch = 1800, content = content(1, 3, 0),
                    weapon = "cat01_01" }
                local r = lib().Simulate(current, opts)
                expect(r.weaponLevel).to.equal(29)
                expect(r.weaponCap).to.equal(30)
                opts.matches = 162
                expect(lib().Simulate(current, opts).weaponLevel).to.equal(30)
            end
        },
        {
            name = "Current model: the 2026-11-07 spread (1-2 open per category) and the levels the content carries",
            func = function()
                local current = lib().SimModels.current
                local auto = rawget(PW, "AutoUnlock") --[[@as PW.AutoUnlockLib?]]
                if auto ~= nil then
                    for _, n in ipairs({ 1, 3, 4, 12 }) do
                        expect(table.concat(lib()._SimSpreadOld(n, 2, 55), ",")).to.equal(
                            table.concat(auto._Spread(n, 2, 55), ","))
                    end
                end
                local c = content(1, 6, 0)
                c.categories.cat01[6].level = 3
                c.extras.perks = { 0, 5, 40 }
                local plan = lib().SimulatePlan(current, c)
                expect(plan.weapons.cat01_01).to.equal(1)
                expect(plan.weapons.cat01_02).to.equal(1)
                expect(plan.weapons.cat01_03 > 1).to.beTrue()
                expect(plan.weapons.cat01_06).to.equal(3)
                local r = lib().Simulate(current, { matches = 1, xpPerMatch = 9900, content = c })
                expect(r.level).to.equal(4)
                expect(r.weapons.open).to.equal(3)
                expect(r.extras.perks.open).to.equal(1)
                expect(r.extras.perks.total).to.equal(3)
            end
        },
        {
            name = "Rebalance: the core always costs about 120 matches and has at least 96 levels",
            func = function()
                local model = lib().SimModels.rebalance
                for _, size in ipairs({ { 1, 3, 2 }, { 4, 8, 10 }, { 10, 12, 20 }, { 25, 6, 15 } }) do
                    local plan = lib().SimulatePlan(model, content(size[1], size[2], size[3]))
                    local core = must(plan.coreLevels)
                    expect(core >= 96).to.beTrue()
                    local total = sumOf(plan.steps, 1, core - 1)
                    expect(math.abs(total - 120) < 0.5).to.beTrue()
                end
                local small = must(lib().SimulatePlan(model, content(1, 3, 2)).coreLevels)
                local large = must(lib().SimulatePlan(model, content(25, 6, 15)).coreLevels)
                expect(small).to.equal(96)
                expect(large > 96).to.beTrue()
            end
        },
        {
            name = "Rebalance: m(L) rises monotonically from 0.5 to 2, the tail is 1.5 per level up to 500",
            func = function()
                local model = lib().SimModels.rebalance
                for _, core in ipairs({ 96, 130, 180 }) do
                    local steps = lib()._SimAccountSteps(core, model)
                    expect(#steps).to.equal(499)
                    expect(steps[1]).to.equal(0.5)
                    expect(math.abs(steps[core - 1] - 2) < 1e-9).to.beTrue()
                    for level = 2, core - 1 do
                        expect(steps[level] >= steps[level - 1] and steps[level] <= 2).to.beTrue()
                    end
                    for level = core, 499 do expect(steps[level]).to.equal(1.5) end
                end
            end
        },
        {
            name = "Rebalance: K = 5 per category evenly across the ranking, the weakest and the strongest included",
            func = function()
                local picks = lib()._SimPickEven(12, 5)
                expect(#picks).to.equal(5)
                expect(picks[1]).to.equal(1)
                expect(picks[5]).to.equal(12)
                for i = 2, 5 do expect(picks[i] > picks[i - 1]).to.beTrue() end
                local plan = lib().SimulatePlan(lib().SimModels.rebalance, content(1, 12, 0))
                local core = 0
                for _, inCore in pairs(plan.inCore) do core = core + (inCore and 1 or 0) end
                expect(core).to.equal(5)
                expect(plan.inCore.cat01_01).to.beTrue()
                expect(plan.inCore.cat01_12).to.beTrue()
                expect(plan.weapons.cat01_02 > must(plan.coreLevels)).to.beTrue()
                expect(plan.weapons.cat01_12 <= must(plan.coreLevels)).to.beTrue()
            end
        },
        {
            name = "Rebalance: categories of 5 or fewer and every perk, streak and equipment are in the core",
            func = function()
                local c = content(3, 5, 12)
                c.extras.perks[1] = 0
                local plan = lib().SimulatePlan(lib().SimModels.rebalance, c)
                local core = must(plan.coreLevels)
                for id, level in pairs(plan.weapons) do
                    expect(plan.inCore[id]).to.beTrue()
                    expect(level <= core).to.beTrue()
                end
                for _, levels in pairs(plan.extras) do
                    for _, level in ipairs(levels) do expect(level <= core).to.beTrue() end
                end
                expect(plan.extras.perks[1]).to.equal(1)
                -- 1-2 weapons per category are open at the start (2 from 4 weapons on).
                expect(lib().Simulate(lib().SimModels.rebalance, { matches = 0, content = c }).weapons.open)
                    .to.equal(6)
            end
        },
        {
            name = "Rebalance: no core level holds more placed unlocks than the per-level cap",
            func = function()
                local model = lib().SimModels.rebalance
                for _, c in ipairs({ content(4, 8, 10), content(30, 9, 30) }) do
                    local plan = lib().SimulatePlan(model, c)
                    ---@type integer[]
                    local placed = {}
                    for _, level in pairs(plan.weapons) do
                        if level > 1 and level <= must(plan.coreLevels) then placed[#placed + 1] = level end
                    end
                    for _, levels in pairs(plan.extras) do
                        for _, level in ipairs(levels) do if level > 1 then placed[#placed + 1] = level end end
                    end
                    expect(mostPerLevel(placed) <= model.perLevel).to.beTrue()
                end
            end
        },
        {
            name = "Rebalance: weapon cap is the option count bounded to 10..40; the track is about 20 matches",
            func = function()
                local model = lib().SimModels.rebalance
                expect(lib()._SimWeaponCap(3, model)).to.equal(10)
                expect(lib()._SimWeaponCap(25, model)).to.equal(25)
                expect(lib()._SimWeaponCap(90, model)).to.equal(40)
                for _, cap in ipairs({ 10, 25, 40 }) do
                    local steps = lib()._SimWeaponSteps(cap, model)
                    expect(#steps).to.equal(cap - 1)
                    expect(math.abs(sumOf(steps, 1, cap - 1) - 20) < 1e-6).to.beTrue()
                    expect(steps[1] <= 1).to.beTrue()
                    for level = 3, cap - 1 do expect(steps[level] >= steps[level - 1] - 1e-9).to.beTrue() end
                end
            end
        },
        {
            name = "Rebalance: the starter option opens at weapon level 2 within the first match",
            func = function()
                local model = lib().SimModels.rebalance
                for _, slots in ipairs({ { 1 }, { 3, 2 }, { 5, 4, 6, 3 }, { 30, 30, 30 } }) do
                    local plan = lib().SimulateOptions(model, { id = "w", slots = slots })
                    expect(plan.levels[1] <= 2).to.beTrue()
                end
                local c = content(1, 1, 0)
                c.categories.cat01[1].slots = { 5, 4, 6, 3 }
                local r = lib().Simulate(model, { matches = 1, content = c, weapon = "cat01_01" })
                expect(r.weaponLevel >= 2).to.beTrue()
                expect(r.options.open >= 1).to.beTrue()
                local done = lib().Simulate(model, { matches = 20, content = c, weapon = "cat01_01" })
                expect(done.weaponLevel).to.equal(done.weaponCap)
                expect(done.options.open).to.equal(18)
            end
        },
        {
            name = "Rebalance: options open round-robin across slots and never clump on one weapon level",
            func = function()
                local model = lib().SimModels.rebalance
                local plan = lib().SimulateOptions(model, { id = "w", slots = { 5, 4, 6, 3 } })
                expect(table.concat(plan.slots, ",", 1, 8)).to.equal("1,2,3,4,1,2,3,4")
                for _, slots in ipairs({ { 2, 3 }, { 5, 4, 6, 3 }, { 10, 10, 10, 10 }, { 30, 30, 30 } }) do
                    local options = lib()._SimOptionCount({ id = "w", slots = slots })
                    local p = lib().SimulateOptions(model, { id = "w", slots = slots })
                    expect(#p.levels).to.equal(options)
                    expect(mostPerLevel(p.levels) <= math.ceil(options / p.cap) + 1).to.beTrue()
                    for _, level in ipairs(p.levels) do expect(level >= 1 and level <= p.cap).to.beTrue() end
                end
            end
        },
        {
            name = "Dev command: prints the current and rebalance rows; a player without the privilege is denied",
            func = function()
                ---@type string[]
                local lines = {}
                local ok = lib()._SimCommand(nil, { "9900", "1800" }, function(line) lines[#lines + 1] = line end,
                    content(2, 6, 3))
                expect(ok).to.beTrue()
                expect(#lines).to.equal(2 + 4 * 2)
                expect(string.find(lines[#lines], "rebalance", 1, true) ~= nil).to.beTrue()
                expect(string.find(lines[#lines - 1], "current", 1, true) ~= nil).to.beTrue()
                expect(lib()._SimCommand(nil, { "-1" }, function() end, content(1, 1, 0))).to.beFalse()
                stub(PW, "Can").with(function() return false end)
                ---@type table<string, any>
                local fake = { IsValid = function() return true end }
                ---@type string[]
                local denied = {}
                local function collect(line) denied[#denied + 1] = line end
                local refused = lib()._SimCommand(fake --[[@as Player]], {}, collect, content(1, 1, 0))
                expect(refused).to.beFalse()
                expect(#denied).to.equal(1)
            end
        }
    }
}
