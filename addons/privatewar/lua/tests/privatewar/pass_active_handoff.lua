local a, b, c, d = "handoff_a", "handoff_b", "handoff_c", "handoff_d"

---@param passes PW.PassesLib
---@return PW.Pass[]
local function definitions(passes)
    ---@type PW.Pass[]
    local list = {}
    for i, id in ipairs({ a, b, c, d }) do
        list[i] = assert(passes._Compile(id, { Name = id, Description = id, Order = i, Price = 0,
            Challenges = { "challenge_" .. id }, Tiers = { { id = "last", xp = 200, reward = { xp = 1 } } } },
            function() return true end))
    end
    return list
end

---@param stub fun(tbl: table, key: string): GLuaTest_Stub
---@param ply Player
---@return fun(event: string): integer
local function challengeEvent(stub, ply)
    local ch, unlocks = assert(PW.Challenges), assert(PW.Unlocks)
    local server = ch._NewServer({ utc = function() return (ch.WeekBounds(2967)) end, clock = function() return 10 end,
        phase = function() return "LIVE" end, players = function() return { ply } end,
        isPlayer = function(p) return p == ply end, catalogue = function() return {} end,
        matchContext = function() return { mode = "ffa", modeBase = {}, playlist = "" } end,
        schedule = function() end, log = function() end,
        sendState = function() end, sendProgress = function() end, sendDelta = function() end })
    local register = ch._RegisterChallengeTrack
    stub(ch, "_RegisterChallengeTrack").with(function(_, key, provider) register(server, key, provider) end)
    local kill = assert(ch._Compile("challenge_" .. b, { Name = "Kill", Description = "Active reward", Pool = "none",
        Event = "kill", Target = 1, PassXP = 50, Rewards = { xp = 7 } }))
    local objective = assert(ch._Compile("challenge_" .. a, { Name = "Objective", Description = "Inactive reward",
        Pool = "none", Event = "objective", Target = 1, PassXP = 50, Rewards = { xp = 7 } }))
    stub(ch, "_ChallengeCatalogue").with(function() return { { template = kill }, { template = objective } } end)
    stub(PW, "Ask").with(function() return nil end)
    stub(PW, "Notify").with(function() end)
    stub(unlocks, "IsReady").with(function() return true end)
    stub(unlocks, "HasClaim").with(function(_, id) return id:match(":last$") ~= nil end)
    local accountXP = 0
    stub(unlocks, "Grant").with(function(_, _, opts) accountXP = opts.xp or 0 return 0 end)
    return function(event)
        ch._OpenMatch(server)
        assert(ch._ChallengeEvent(server, ply, event))
        return accountXP
    end
end

---@alias PW.PassHandoffCheck fun(award: fun(xp: integer), flush: fun(), views: table<string, PW.PassState>,
---    profile: PW.PassServerPlayer, finish: fun(event: string): integer)

---@param stub fun(tbl: table, key: string): GLuaTest_Stub
---@param check PW.PassHandoffCheck
local function withPasses(stub, check)
    local passes, match = assert(PW.Passes), assert(PW.Match)
    local module = assert(PW.Registries.modules.Get("passes"))
    local original, fixture = passes.Definitions(), definitions(passes)
    local ply = { IsPlayer = function() return true end, IsBot = function() return false end,
        Team = function() return 1 end, GetObserverMode = function() return OBS_MODE_NONE end } --[[@as Player]]
    local valid = IsValid
    local players = rawget(passes, "_Players") --[[@as table<Player, PW.PassServerPlayer>]]
    local profile = { file = { v = 1, passes = {} }, xp = { [b] = 190 }, dirty = {}, claims = {},
        active = b, publishedActive = b } --[[@as PW.PassServerPlayer]]
    local useFixture = true
    stub(_G, "isentity").with(function(value) return value == ply end)
    stub(_G, "IsValid").with(function(value) return value == ply or valid(value) end)
    stub(match, "GetPhase").with(function() return "LIVE" end)
    stub(passes, "Definitions").with(function() return useFixture and fixture or original end)
    stub(passes, "IsOwned").with(function(_, pass) return pass.id ~= c end)
    local finish = challengeEvent(stub, ply)

    ---@type table<string, PW.PassState>
    local views = {}
    ---@type integer[]
    local stream = {}
    ---@type integer
    local bits = 0
    stub(net, "Start").with(function(name) assert(name == passes.StateName) stream, bits = {}, 0 end)
    ---@type PW.ChallengeWireWriter
    local function write(value, width)
        stream[#stream + 1] = value
        bits = bits + width
    end
    stub(net, "WriteUInt").with(write)
    stub(net, "Send").with(function(owner)
        assert(owner == ply)
        local cursor = 0
        local state = assert(passes._ReadState(bits, function() cursor = cursor + 1 return stream[cursor] end))
        views[state.id] = state
    end)

    players[ply] = profile
    module:PW_WeaponsLoaded()
    local ok, err = pcall(check, function(xp)
        module:PW_ProgressionXP(ply, xp, nil, true)
    end, function()
        module:PW_PhaseChange("LIVE")
    end, views, profile, finish)
    players[ply] = nil
    useFixture = false
    module:PW_WeaponsLoaded()
    assert(ok, err)
end

return {
    groupName = "PW pass active handoff",
    cases = {
        {
            name = "Two match awards keep the ordered successor active and publish it as saved",
            func = function()
                withPasses(stub, function(award, flush, views, profile)
                    award(50)
                    flush()
                    expect(profile.xp[b]).to.equal(200)
                    expect(profile.xp[d]).to.equal(40)
                    expect(views[b].active).to.beFalse()
                    expect(views[d].active).to.beTrue()
                    award(1)
                    flush()
                    expect(profile.xp[a]).to.beNil()
                    expect(profile.xp[c]).to.beNil()
                    expect(views[d].xp).to.equal(41)
                    expect(views[d].active).to.beTrue()
                    expect(views[d].save).to.beTrue()
                end)
            end
        },
        {
            name = "Exact completion saves a zero-XP successor before any later award",
            func = function()
                withPasses(stub, function(award, flush, views, profile)
                    award(9)
                    flush()
                    expect(views[b].active).to.beTrue()
                    expect(views[b].xp).to.equal(199)
                    award(1)
                    flush()
                    flush()
                    expect(views[b].active).to.beFalse()
                    expect(views[d].active).to.beTrue()
                    expect(views[d].xp).to.equal(0)
                    expect(views[d].save).to.beTrue()
                    award(1)
                    flush()
                    expect(profile.xp[a]).to.beNil()
                    expect(profile.xp[c]).to.beNil()
                    expect(views[d].xp).to.equal(1)
                end)
            end
        },
        {
            name = "An active pass challenge saves the ordered successor without overflowing its pass XP",
            func = function()
                withPasses(stub, function(award, flush, views, profile, finish)
                    expect(finish("kill")).to.equal(7)
                    flush()
                    flush()
                    expect(profile.xp[b]).to.equal(200)
                    expect(assert(views[d]).xp).to.equal(0)
                    expect(views[d].active and views[d].save).to.beTrue()
                    award(1)
                    flush()
                    expect(profile.xp[a]).to.beNil()
                    expect(profile.xp[c]).to.beNil()
                    expect(views[d].xp).to.equal(1)
                end)
            end
        },
        {
            name = "Completing an inactive pass challenge does not replace the selected active pass",
            func = function()
                withPasses(stub, function(award, flush, views, profile, finish)
                    profile.xp[a] = 190
                    expect(finish("objective")).to.equal(7)
                    flush()
                    expect(views[a].xp).to.equal(200)
                    expect(views[a].active).to.beFalse()
                    expect(profile.active).to.equal(b)
                    award(1)
                    flush()
                    expect(views[b].xp).to.equal(191)
                    expect(views[b].active).to.beTrue()
                    expect(profile.xp[d]).to.beNil()
                end)
            end
        }
    }
}
