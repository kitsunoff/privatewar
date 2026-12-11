return {
    groupName = "PW pass score ordering",
    cases = {
        {
            name = "Canonical score dispatch routes match XP before owned pass challenge XP in either listener order",
            func = function()
                local score, passes = assert(PW.Score), assert(PW.Passes)
                local ply = {} --[[@as Player]]
                ---@param id string
                ---@return PW.Pass
                local function pass(id)
                    return assert(passes._Compile(id, { Name = id, Description = id, Price = 0,
                        Tiers = { { id = "first", xp = 100, reward = {} } } }, function() return true end))
                end
                local a, b = pass("a"), pass("b")
                local values = { a = 90, b = 0 }
                local challengeFirst = true
                local function challengeXP()
                    score._AfterScoreEvent(function() values.a = passes._ChallengeXP(a, values.a, 10) end)
                end
                local function matchXP()
                    local changes = passes._RouteXP({ a, b }, values, 10, "a", function() return true end)
                    for id, xp in pairs(changes) do values[id] = xp end
                end
                stub(PW, "Notify").with(function(name)
                    if name ~= "PW_ScoreEvent" then return end
                    if challengeFirst then challengeXP() matchXP() else matchXP() challengeXP() end
                end)
                score._DispatchScoreEvent(ply, "kill", 10, 10)
                expect(values).to.deepEqual({ a = 100, b = 0 })
                values, challengeFirst = { a = 90, b = 0 }, false
                score._DispatchScoreEvent(ply, "kill", 10, 10)
                expect(values).to.deepEqual({ a = 100, b = 0 })
            end
        },
        {
            name = "Nested score dispatch preserves parent pass XP and drops callbacks on listener error",
            func = function()
                local score = assert(PW.Score)
                local ply = {} --[[@as Player]]
                ---@type string[]
                local trace = {}
                stub(PW, "Notify").with(function(name, _, id)
                    if name ~= "PW_ScoreEvent" then return end
                    trace[#trace + 1] = id .. ":start"
                    score._AfterScoreEvent(function() trace[#trace + 1] = id .. ":pass" end)
                    if id == "parent" then
                        score._DispatchScoreEvent(ply, "child", 1, 1)
                        score._AfterScoreEvent(function() trace[#trace + 1] = "parent:second" end)
                    end
                    if id == "error" then error("listener failure") end
                    trace[#trace + 1] = id .. ":match"
                end)
                score._DispatchScoreEvent(ply, "parent", 1, 1)
                local ok = pcall(score._DispatchScoreEvent, ply, "error", 1, 1)
                expect(ok).to.beFalse()
                score._AfterScoreEvent(function() trace[#trace + 1] = "outside" end)
                expect(trace).to.deepEqual({ "parent:start", "child:start", "child:match", "child:pass",
                    "parent:match", "parent:pass", "parent:second", "error:start", "outside" })
            end
        }
    }
}
