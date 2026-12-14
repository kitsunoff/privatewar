---@param id string
---@param price integer
---@param order integer
---@return table<string, any>
local function def(id, price, order)
    return { Name = id, Description = "Pass fixture", Price = price, Order = order,
        Tiers = { { id = "start", xp = 100, reward = { currency = 10 } },
            { id = "finish", xp = 100, reward = { items = { { kind = "cards", id = "fixture" } } } } } }
end

return {
    groupName = "PW battle pass rules",
    cases = {
        {
            name = "Invalid duplicate tier IDs, XP and reward kinds each reject the whole pass",
            func = function()
                local passes = assert(rawget(PW, "Passes")) --[[@as PW.PassesLib]]
                local raw = def("field", 10, 1)
                local known = function(kind) return kind == "cards" end
                expect(passes._Compile("field", raw, known) ~= nil).to.beTrue()
                local tiers = raw.Tiers --[[@as PW.PassTier[] ]]
                tiers[2].id = "start"
                expect(passes._Compile("field", raw, known)).to.beNil()
                tiers[2].id, tiers[2].xp = "finish", 0
                expect(passes._Compile("field", raw, known)).to.beNil()
                tiers[2].xp, assert(tiers[2].reward.items)[1].kind = 100, "typo"
                expect(passes._Compile("field", raw, known)).to.beNil()
            end
        },
        {
            name = "Tier XP authoring limit stays payable even at the maximum supported account XP scale",
            func = function()
                local passes, progression = assert(PW.Passes), assert(PW.Progression)
                local raw = def("field", 0, 1)
                local tiers = raw.Tiers --[[@as PW.PassTier[] ]]
                local maximum = math.floor(progression.MaxDeltaXP / progression.MaxXPScale)
                local known = function() return true end
                tiers[1].reward.xp = maximum
                expect(passes._Compile("field", raw, known) ~= nil).to.beTrue()
                local scale = progression.MaxXPScale
                local store = progression._NewStore({ read = function(id)
                    if id == "progression.xpscale" then return scale end
                end })
                local atMax = progression._PrepareXP(store, maximum)
                expect(atMax).to.equal(progression.MaxDeltaXP)
                expect(progression._PrepareXP(store, maximum + 1) > progression.MaxDeltaXP).to.beTrue()
                scale = 0.5
                local fractional = progression._PrepareXP(store, 3)
                expect(fractional).to.equal(1)
                tiers[1].reward.xp = maximum + 1
                local bad, reason = passes._Compile("field", raw, known)
                expect(bad).to.beNil()
                expect(reason).to.equal("tier reward XP exceeds the progression delta budget")
                tiers[1].reward.xp = maximum
                tiers[1].reward.items = { { kind = "passes", id = "another_paid_pass" } }
                bad, reason = passes._Compile("field", raw, known)
                expect(bad).to.beNil()
                expect(reason).to.equal("another pass cannot be a tier reward")
            end
        },
        {
            name = "Only match XP is marked for pass routing and includes rested XP, not manual or reward XP",
            func = function()
                local progress, unlocks = assert(PW.Progression), assert(PW.Unlocks)
                local ply = { IsValid = function() return true end, IsPlayer = function() return true end,
                    IsBot = function() return false end } --[[@as Player]]
                ---@type { amount: integer, match: boolean }[]
                local gains = {}
                local store = progress._NewStore({ read = function(id)
                    if id == "progression.matchxp" then return 2000 end
                end, publish = function() end, refresh = function() end, sendDelta = function() end,
                notify = function(name, _, amount, _, match)
                    if name == "PW_ProgressionXP" then
                        gains[#gains + 1] = { amount = amount, match = match == true }
                    end
                end })
                assert(unlocks._OnUpload(store, ply, { grants = {}, claims = {} }))
                progress._StateOf(store, ply).rested = progress.RestedUnit
                progress._OnScoreEvent(store, ply, "kill", 100, 100)
                local previous = PW._Progression
                PW._Progression = store
                local ok, err = pcall(progress.AddXP, ply, 5)
                PW._Progression = previous
                assert(ok, err)
                assert(select(2, unlocks._Grant(store, ply, {}, { source = "pass", grant = "pass:test:week:kill",
                    xp = 20 })) == nil)
                expect(gains).to.deepEqual({ { amount = 200, match = true }, { amount = 10, match = false },
                    { amount = 20, match = false } })
            end
        },
        {
            name = "The economy quotes a paid pass despite unlockall and refuses an already entitled pass",
            func = function()
                local economy = assert(PW.Economy)
                ---@type PW.EconomyContext
                local ctx = { catalogue = { passes = { field = def("field", 100, 1) } }, offered = {},
                    unlocked = function() return true end, owned = function() return false end, currency = 100 }
                local quote = assert(economy._Quote(ctx, "passes:field"))
                expect(quote.price).to.equal(100)
                expect(quote.grants).to.deepEqual({ "passes:field" })
                ctx.currency = 99
                local noFunds, refusal = economy._Quote(ctx, "passes:field")
                expect(noFunds).to.beNil()
                expect(refusal).to.equal("funds")
                ctx.owned = function() return true end
                local refused, reason = economy._Quote(ctx, "passes:field")
                expect(refused).to.beNil()
                expect(reason).to.equal("owned")
            end
        },
        {
            name = "Paid passes require a true entitlement; a free pass or disabled economy needs none",
            func = function()
                local passes, economy, unlocks = assert(PW.Passes), assert(PW.Economy), assert(PW.Unlocks)
                local ply = {} --[[@as Player]]
                local paid = assert(passes._Compile("paid", def("paid", 100, 1), function() return true end))
                local free = assert(passes._Compile("free", def("free", 0, 1), function() return true end))
                local active, entitled = true, false
                stub(economy, "_Active").with(function() return active end)
                stub(unlocks, "IsUnlocked").with(function() return true, "unlockall" end)
                stub(unlocks, "IsEntitled").with(function(_, kind, id)
                    return entitled and kind == "passes" and id == "paid"
                end)
                expect(passes.IsOwned(ply, paid)).to.beFalse()
                expect(passes.IsOwned(ply, free)).to.beTrue()
                entitled = true
                expect(passes.IsOwned(ply, paid)).to.beTrue()
                active, entitled = false, false
                expect(passes.IsOwned(ply, paid)).to.beTrue()
            end
        },
        {
            name = "Pass challenge pool refuses unsafe account XP in every selectable tier without changing weekly",
            func = function()
                local ch, passes, p = assert(PW.Challenges), assert(PW.Passes), assert(PW.Progression)
                local maximum = math.floor(p.MaxDeltaXP / p.MaxXPScale)
                local function template(id, rewards, pool)
                    return assert(ch._Compile(id, { Name = id, Description = id, Event = "kill", Target = 3,
                        Pool = pool, PassXP = 10, Rewards = rewards }))
                end
                local direct = template("direct", { xp = maximum }, "none")
                local tooLarge = template("large", { xp = maximum + 1 }, "none")
                local fallback = template("fallback", { easy = { xp = maximum } }, "none")
                local hard = template("hard", { easy = { xp = maximum }, hard = { xp = maximum + 1 } }, "none")
                expect(passes._ChallengeRewardsFit(ch, direct)).to.beTrue()
                expect(passes._ChallengeRewardsFit(ch, fallback)).to.beTrue()
                expect(passes._ChallengeRewardsFit(ch, tooLarge)).to.beFalse()
                expect(passes._ChallengeRewardsFit(ch, hard)).to.beFalse()
                local weekly = template("weekly", { xp = maximum + 1 }, "weekly")
                local selection = ch._Select(2967, { { template = weekly } }, { count = 1 })
                expect(selection.items[1].reward.xp).to.equal(maximum + 1)
            end
        },
        {
            name = "Pass weekly selection is deterministic and excludes normal weekly templates",
            func = function()
                local ch = assert(PW.Challenges)
                ---@type PW.ChallengeCandidate[]
                local catalogue = {}
                for i = 1, 8 do
                    local id = "pass_case_" .. i
                    local template = assert(ch._Compile(id, { Name = id, Description = id, Event = "kill", Target = 3,
                        Pool = i == 8 and "weekly" or "none", Rewards = { xp = 10 }, PassXP = 20 }))
                    catalogue[#catalogue + 1] = { template = template }
                end
                ---@type PW.ChallengeSelectOptions
                local opts = { pool = "none", salt = "pass:test", seed = 19, count = 4, bonusNeeded = 0 }
                local week = ch._Select(2967, catalogue, opts)
                expect(#week.items).to.equal(4)
                expect(ch._Select(2967, catalogue, opts)).to.deepEqual(week)
                expect(ch._Select(2968, catalogue, opts).startsAt).to.equal(week.endsAt)
                for _, item in ipairs(week.items) do expect(item.template == "pass_case_8").to.beFalse() end
                local weekly = ch._Select(2967, catalogue, {})
                expect(#weekly.items).to.equal(1)
                expect(weekly.items[1].template).to.equal("pass_case_8")
            end
        },
        {
            name = "Pass file retains uninstalled rows and bounds weeks and counters",
            func = function()
                local passes = assert(PW.Passes)
                local ch = assert(PW.Challenges)
                local now = 2967
                ---@type table<string, PW.ChallengeFileWeek>
                local weeks = {}
                for index = now - 5, now do
                    weeks[ch.WeekLabel(index)] = { index = index, items = { run = { p = { 1e20, -1 } } } }
                end
                local file = assert(passes._ReadFile({ v = 1, passes = { removed = { xp = 50, weeks = weeks } } }))
                expect(passes._StorePassRow(file, "installed", { xp = 25, weeks = {} })).to.beTrue()
                local restored = assert(passes._ReadFile(file))
                expect(restored.passes.removed.xp).to.equal(50)
                expect(table.Count(restored.passes.removed.weeks)).to.equal(4)
                expect(restored.passes.removed.weeks[ch.WeekLabel(now)].items.run.p).to.deepEqual({ 1000000, 0 })
                expect(passes._ReadFile({ v = 2, passes = {} })).to.beNil()
            end
        },
        {
            name = "Pass upload accepts bounded rows and rejects oversized truncated and trailing payloads",
            func = function()
                local passes = assert(PW.Passes)
                ---@type integer[]
                local values = {}
                local bits, cursor = 0, 0
                local rows = { fixture = { xp = 50, active = true, weeks = {} } }
                expect(passes._WriteUpload(rows, function(v, width)
                    values[#values + 1], bits = v, bits + width
                end)).to.beTrue()
                local read = function() cursor = cursor + 1 return assert(values[cursor]) end
                expect(passes._ReadUpload(bits, read)).to.deepEqual(rows)
                cursor = 0
                expect(passes._ReadUpload(bits - 1, read)).to.beNil()
                cursor = 0
                expect(passes._ReadUpload(bits + 1, read)).to.beNil()
                cursor = 0
                expect(passes._ReadUpload(passes.UploadMaxBytes * 8 + 1, read)).to.beNil()
                expect(cursor).to.equal(0)
            end
        },
        {
            name = "Every maximum-size pass upload and save fits its decoder envelope",
            func = function()
                local passes, challenges = assert(PW.Passes), assert(PW.Challenges)
                ---@type PW.ChallengeFileItems
                local items = {}
                for i = 1, challenges._MaxItems do
                    local suffix = tostring(i)
                    items[string.rep("x", challenges._MaxInstanceId - #suffix) .. suffix] = { p = { 1, 2, 3, 4 } }
                end
                ---@type PW.ChallengeFileWeeks
                local weeks = {}
                for i = 2960, 2963 do weeks[challenges.WeekLabel(i)] = { index = i, items = items } end
                ---@type table<string, PW.PassFileRow>
                local rows = {}
                for i = 1, passes.MaxInstalledPasses do
                    local suffix = tostring(i)
                    rows[string.rep("a", passes.MaxPassId - #suffix) .. suffix] = { xp = passes.MaxXP, weeks = weeks }
                end
                ---@type integer[]
                local values = {}
                local bits, cursor = 0, 0
                expect(passes._WriteUpload(rows, function(v, width)
                    values[#values + 1], bits = v, bits + width
                end)).to.beTrue()
                expect(bits <= passes.UploadMaxBytes * 8 and passes.UploadMaxBytes < 65533).to.beTrue()
                local roundTrip = passes._ReadUpload(bits, function()
                    cursor = cursor + 1
                    return assert(values[cursor])
                end)
                expect(table.Count(assert(roundTrip))).to.equal(passes.MaxInstalledPasses)
                local ids = table.GetKeys(rows) --[[@as string[] ]]
                local partBits = 16 -- live index and total
                expect(passes._WriteUpload({ [ids[1]] = rows[ids[1]], [ids[2]] = rows[ids[2]] }, function(_, width)
                    partBits = partBits + width
                end)).to.beTrue()
                expect(math.ceil(partBits / 8)).to.equal(passes.UploadPartMaxBytes)
                bits, cursor, values = 0, 0, {}
                passes._WriteState({ id = ids[1], xp = passes.MaxXP, owned = true, active = false, save = true,
                    saved = weeks }, function(v, width) values[#values + 1], bits = v, bits + width end)
                local state = passes._ReadState(bits, function() cursor = cursor + 1 return assert(values[cursor]) end)
                expect(assert(state).saved ~= nil and bits <= passes.StateMaxBytes * 8).to.beTrue()
            end
        },
        {
            name = "Pass progress join admits no partial rows and refuses duplicates, gaps and an expired batch",
            func = function()
                local passes = assert(PW.Passes)
                local first = { a = { xp = 0, weeks = {} }, b = { xp = 200, weeks = {} } }
                local last = { c = { xp = 50, weeks = {} } }
                expect(passes._StageUpload(nil, 2, 2, last, 0)).to.beNil()
                local partial, done = passes._StageUpload(nil, 1, 2, first, 0)
                expect(partial ~= nil).to.beTrue()
                expect(done).to.beNil()
                expect(passes._StageUpload(partial, 1, 2, first, 1)).to.beNil()
                expect(passes._StageUpload(partial, 2, 2, { a = last.c }, 1)).to.beNil()
                expect(passes._StageUpload(partial, 2, 2, last, 31)).to.beNil()
                local _, complete = passes._StageUpload(partial, 2, 2, last, 2)
                expect(assert(complete).b.xp).to.equal(200)
                expect(assert(complete).c.xp).to.equal(50)
            end
        },
        {
            name = "Match XP fills the selected owned pass first then overflows to the next owned unfinished pass",
            func = function()
                local passes = assert(rawget(PW, "Passes")) --[[@as PW.PassesLib]]
                local known = function() return true end
                local fields = { assert(passes._Compile("a", def("a", 0, 1), known)),
                    assert(passes._Compile("b", def("b", 100, 2), known)),
                    assert(passes._Compile("c", def("c", 50, 3), known)),
                    assert(passes._Compile("d", def("d", 0, 4), known)) }
                local xp = { b = 190 }
                local owned = function(id) return id ~= "c" end
                expect(passes._RouteXP(fields, xp, 50, "b", owned)).to.deepEqual({ b = 200, d = 40 })
                expect(passes._RouteXP(fields, xp, 50, "c", owned)).to.deepEqual({ a = 50 })
                expect(passes._RouteXP(fields, xp, 10, "d", owned)).to.deepEqual({ d = 10 })
            end
        }
    }
}
