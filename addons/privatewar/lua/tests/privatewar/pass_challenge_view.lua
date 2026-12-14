local lib = assert(PW.Challenges)

---@alias PW.PassViewReadSaved fun(): integer, integer

---@param scope PW.ChallengeScope
---@param seeded integer
---@return PW.ChallengeServer, Player, integer[], PW.PassViewReadSaved
local function fixture(scope, seeded)
    local ply = { IsBot = function() return false end, Team = function() return 1 end,
        GetObserverMode = function() return OBS_MODE_NONE end } --[[@as Player]]
    local index, saves, best = 2967, 0, seeded
    ---@type integer[]
    local views = {}
    local template = assert(lib._Compile("streak", { Name = "Streak", Description = "Scoped streak",
        Pool = "none", Objectives = { { Event = "kill", Scope = scope, Target = 5 } } }))
    local server = lib._NewServer({
        utc = function() return (lib.WeekBounds(index)) end, clock = function() return 10 end,
        phase = function() return "LIVE" end, players = function() return { ply } end,
        isPlayer = function(p) return rawequal(p, ply) end,
        catalogue = function() return {} end,
        matchContext = function() return { mode = "ffa", modeBase = {}, playlist = "" } end,
        schedule = function() end, log = function() end,
        sendState = function() end, sendProgress = function() end, sendDelta = function() end
    })
    lib._RegisterChallengeTrack(server, "pass:field", { source = "pass", claimPrefix = "pass:field",
        catalogue = function() return { { template = template } } end,
        options = function() return { pool = "none", count = 1, bonusNeeded = 0 } end,
        load = function() return { index = index, items = { streak = { p = { best } } } } end,
        viewChanged = function(owner)
            local track = assert(server.tracks["pass:field"])
            local row = lib._ChallengeTrackProgress(server, owner, track)
            local progress = assert(lib._ReadProgress(track.plan, row.progress, "streak"))
            views[#views + 1] = progress.values[1]
        end,
        save = function(_, _, row) saves, best = saves + 1, row.items.streak.p[1] end })
    return server, ply, views, function() return saves, best end
end

return {
    groupName = "PW pass challenge live view",
    cases = {
        {
            name = "A pass live counter resets and increments below best without triggering another save",
            func = function()
                stub(PW, "Ask").with(function() return nil end)
                stub(PW, "Notify").with(function() end)
                local server, ply, views, saved = fixture("life", 0)
                lib._OpenMatch(server)
                for _ = 1, 3 do expect(lib._ChallengeEvent(server, ply, "kill")).to.beTrue() end
                lib._FlushChallenges(server, true, true)
                expect(views).to.deepEqual({ 3 })
                expect({ saved() }).to.deepEqual({ 1, 3 })
                lib._ChallengeBoundary(server, ply, "death")
                lib._FlushChallenges(server, true, true)
                lib._FlushChallenges(server, true, true) -- no new state, no second send
                expect(views).to.deepEqual({ 3, 0 })
                expect({ saved() }).to.deepEqual({ 1, 3 })
                expect(lib._ChallengeEvent(server, ply, "kill")).to.beTrue()
                lib._FlushChallenges(server, true, true)
                expect(views).to.deepEqual({ 3, 0, 1 })
                expect({ saved() }).to.deepEqual({ 1, 3 })
            end
        },
        {
            name = "Opening LIVE updates a pass match counter from saved best to zero without a score event",
            func = function()
                local server, ply, views, saved = fixture("match", 3)
                local track = assert(server.tracks["pass:field"])
                local row = lib._ChallengeTrackProgress(server, ply, track)
                expect(assert(lib._ReadProgress(track.plan, row.progress, "streak")).values[1]).to.equal(3)
                lib._OpenMatch(server)
                lib._FlushChallenges(server, true, true)
                expect(views).to.deepEqual({ 0 })
                expect({ saved() }).to.deepEqual({ 0, 3 })
            end
        }
    }
}
