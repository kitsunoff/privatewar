local a, b, c, d = "handoff_a", "handoff_b", "handoff_c", "handoff_d"

---@param passes PW.PassesLib
---@return PW.Pass[]
local function definitions(passes)
    ---@type PW.Pass[]
    local list = {}
    for i, id in ipairs({ a, b, c, d }) do
        list[i] = assert(passes._Compile(id, { Name = id, Description = id, Order = i, Price = 0,
            Tiers = { { id = "last", xp = 200, reward = { xp = 1 } } } }, function() return true end))
    end
    return list
end

---@alias PW.PassHandoffCheck fun(award: fun(xp: integer), flush: fun(),
---    views: table<string, PW.PassState>, profile: PW.PassServerPlayer)

---@param stub fun(tbl: table, key: string): GLuaTest_Stub
---@param check PW.PassHandoffCheck
local function withPasses(stub, check)
    local passes, match = assert(PW.Passes), assert(PW.Match)
    local module = assert(PW.Registries.modules.Get("passes"))
    local original, fixture = passes.Definitions(), definitions(passes)
    local ply = { IsPlayer = function() return true end, IsBot = function() return false end } --[[@as Player]]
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
    stub(assert(PW.Challenges), "_RegisterChallengeTrack").with(function() end)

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
    end, views, profile)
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
        }
    }
}
