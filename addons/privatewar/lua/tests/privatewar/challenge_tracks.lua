local lib = assert(PW.Challenges)

---@param id string
---@param goal integer
---@return PW.ChallengeCandidate[]
local function pool(id, goal)
    local template = assert(lib._Compile(id, {
        Name = id, Description = id, Event = "kill", Target = goal, Rewards = { xp = 10 }
    }))
    return { { template = template } }
end

return {
    groupName = "PW challenge tracks",
    cases = {
        {
            name = "One kill advances overlapping weekly and pass instances independently and claims each prefix",
            func = function()
                local ply = { IsBot = function() return false end, Team = function() return 1 end,
                    GetObserverMode = function() return OBS_MODE_NONE end } --[[@as Player]]
                ---@type table<string, string>
                local claims = {}
                local unlocks = assert(PW.Unlocks)
                stub(unlocks, "IsReady").with(function() return true end)
                stub(unlocks, "HasClaim").with(function() return false end)
                stub(unlocks, "Grant").with(function(_, _, opts)
                    claims[assert(opts.grant)] = opts.source
                    return 0
                end)
                stub(PW, "Ask").with(function() return nil end)
                ---@type table<string, integer>
                local values = {}
                stub(PW, "Notify").with(function(name, _, _, _, value, _, key)
                    if name == "PW_ChallengeProgress" then values[key] = value end
                end)
                local index = 2967
                local server = lib._NewServer({
                    utc = function() return (lib.WeekBounds(index)) end, clock = function() return 10 end,
                    phase = function() return "LIVE" end, players = function() return { ply } end,
                    isPlayer = function(p) return rawequal(p, ply) end,
                    catalogue = function() return pool("kills", 1) end,
                    options = function() return { count = 1, bonusNeeded = 0 } end,
                    matchContext = function() return { mode = "ffa", modeBase = {}, playlist = "" } end,
                    schedule = function() end, log = function() end,
                    sendState = function() end, sendProgress = function() end, sendDelta = function() end
                })
                local register = rawget(lib, "_RegisterChallengeTrack")
                    --[[@as (fun(server: PW.ChallengeServer, key: string, provider: table))?]]
                expect(register ~= nil).to.beTrue()
                assert(register)(server, "pass:field", { source = "pass", claimPrefix = "pass:field",
                    catalogue = function() return pool("kills", 2) end,
                    options = function() return { count = 1, bonusNeeded = 0 } end })
                lib._OpenMatch(server)
                local label = lib.WeekLabel(index)
                expect(lib._ChallengeEvent(server, ply, "kill")).to.beTrue()
                expect(values).to.deepEqual({ weekly = 1, ["pass:field"] = 1 })
                expect(claims).to.deepEqual({ ["challenge:" .. label .. ":kills"] = "challenge" })
                expect(lib._ChallengeEvent(server, ply, "kill")).to.beTrue()
                expect(values).to.deepEqual({ weekly = 1, ["pass:field"] = 2 })
                expect(claims).to.deepEqual({ ["challenge:" .. label .. ":kills"] = "challenge",
                    ["pass:field:" .. label .. ":kills"] = "pass" })
            end
        }
    }
}
