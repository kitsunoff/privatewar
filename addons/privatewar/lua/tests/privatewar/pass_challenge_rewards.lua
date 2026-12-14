local lib = assert(PW.Challenges)

---@param initialReady boolean
---@param stub fun(tbl: table, key: string): GLuaTest_Stub
local function compete(initialReady, stub)
    local ply = { IsBot = function() return false end, Team = function() return 1 end,
        GetObserverMode = function() return OBS_MODE_NONE end } --[[@as Player]]
    local ready, owned = initialReady, false
    ---@type string[]
    local paid = {}
    ---@type integer[]
    local currencies = {}
    local unlocks = assert(PW.Unlocks)
    stub(unlocks, "IsReady").with(function() return ready end)
    stub(unlocks, "HasClaim").with(function() return false end)
    stub(unlocks, "IsUnlocked").with(function() return owned end)
    stub(unlocks, "Describe").with(function()
        return { valid = true, key = "cards:overlap", kind = "cards", id = "overlap", name = "Shared card" }
    end)
    stub(unlocks, "Grant").with(function(_, items, opts)
        paid[#paid + 1], currencies[#currencies + 1] = assert(opts.grant), opts.currency
        if #items > 0 then owned = true end
        return #items
    end)
    stub(PW, "Ask").with(function() return nil end)
    stub(PW, "Notify").with(function() end)
    ---@param pool "weekly"|"none"
    ---@param replacement integer
    ---@return PW.ChallengeCandidate[]
    local function catalogue(pool, replacement)
        local template = assert(lib._Compile("overlap", { Name = "Overlap", Description = "Same item",
            Pool = pool, Event = "kill", Target = 1,
            Rewards = { duplicateCurrency = replacement, items = { { kind = "cards", id = "overlap" } } } }))
        return { { template = template } }
    end
    local index = 2967
    local server = lib._NewServer({
        utc = function() return (lib.WeekBounds(index)) end, clock = function() return 10 end,
        phase = function() return "LIVE" end, players = function() return { ply } end,
        isPlayer = function(p) return rawequal(p, ply) end,
        catalogue = function() return catalogue("weekly", 100) end,
        options = function() return { count = 1, bonusNeeded = 0 } end,
        matchContext = function() return { mode = "ffa", modeBase = {}, playlist = "" } end,
        schedule = function() end, log = function() end,
        sendState = function() end, sendProgress = function() end, sendDelta = function() end
    })
    lib._RegisterChallengeTrack(server, "pass:z", { source = "pass", claimPrefix = "pass:z",
        catalogue = function() return catalogue("none", 30) end,
        options = function() return { pool = "none", count = 1, bonusNeeded = 0 } end })
    lib._RegisterChallengeTrack(server, "pass:a", { source = "pass", claimPrefix = "pass:a",
        catalogue = function() return catalogue("none", 20) end,
        options = function() return { pool = "none", count = 1, bonusNeeded = 0 } end })
    lib._OpenMatch(server)
    assert(lib._ChallengeEvent(server, ply, "kill"))
    if not initialReady then
        assert(#paid == 0)
        ready = true
        lib._RetryChallengeRewards(server)
    end
    return paid, currencies, lib.WeekLabel(index)
end

return {
    groupName = "PW pass challenge shared rewards",
    cases = {
        {
            name = "A shared item goes to weekly first, then pass keys determine payouts on the same event",
            func = function()
                local paid, currency, week = compete(true, stub)
                expect(paid).to.deepEqual({ "challenge:" .. week .. ":overlap", "pass:a:" .. week .. ":overlap",
                    "pass:z:" .. week .. ":overlap" })
                expect(currency).to.deepEqual({ 0, 20, 30 })
            end
        },
        {
            name = "Deferred shared-item rewards retry in the same weekly-first, pass-key order",
            func = function()
                local paid, currency, week = compete(false, stub)
                expect(paid).to.deepEqual({ "challenge:" .. week .. ":overlap", "pass:a:" .. week .. ":overlap",
                    "pass:z:" .. week .. ":overlap" })
                expect(currency).to.deepEqual({ 0, 20, 30 })
            end
        }
    }
}
