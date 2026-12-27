---@param count integer
---@return table<string, PW.PotatoRegistered>
local function profiles(count)
    ---@type PW.PotatoActive
    local active = {}
    for i = 1, count do
        local class = "test_" .. i
        active[class] = { class = class, token = tostring(i), adapter = "test", stored = {} }
    end
    return active
end

---@param active table<string, PW.PotatoRegistered>
---@param tokens integer[]
---@param bits integer?
local function decode(active, tokens, bits)
    local index = 0
    return PW.Potato._ReadReport(active, bits or (16 + 32 * #tokens), function(width)
        if width == 16 then return #tokens end
        assert(width == 32)
        index = index + 1
        return assert(tokens[index])
    end)
end

return {
    groupName = "PW Potato Guns: readiness",
    cases = {
        {
            name = "Report requests wait for the catalogue and coalesce bursts below the receive rate",
            func = function()
                local delay = PW.Potato._ReportDelay
                expect(delay(false, nil, 0)).to.beNil()
                expect(delay(true, nil, 0)).to.equal(0)
                expect(assert(delay(true, 0, 0.1)) > 0.4).to.beTrue()
                expect(delay(true, 0, 1)).to.equal(0)
            end
        },
        {
            name = "Reports: 32, 33 and 200 profiles round trip; zero replaces an earlier acknowledgement",
            func = function()
                local peers = { a = { ["1"] = true } }
                for _, count in ipairs({ 32, 33, 200, 0 }) do
                    local active = profiles(count)
                    local tokens = PW.Potato._Tokens(active)
                    expect(#tokens).to.equal(count)
                    peers.a = decode(active, tokens)
                    expect(table.Count(peers.a)).to.equal(count)
                    expect(PW.Potato._Ready(peers, { "a" }, "1")).to.equal(count > 0)
                end
            end
        },
        {
            name = "Reports: reject malformed lengths, duplicate tokens and oversized reports without partial grants",
            func = function()
                local active = profiles(2)
                for _, bits in ipairs({ 0, 15, 16, 48, 79, 81, 112 }) do
                    expect(next(decode(active, { 1, 2 }, bits))).to.beNil()
                end
                expect(next(decode(active, { 1, 1 }))).to.beNil()
                local limit = PW.Potato._ReportLimit
                local tokens = PW.Potato._Tokens(profiles(limit + 1))
                expect(#tokens).to.equal(limit)
                expect(table.Count(decode(active, tokens))).to.equal(2)
                tokens[limit + 1] = limit + 1
                expect(next(decode(active, tokens))).to.beNil()
            end
        },
        {
            name = "Reports: peers veto individual profiles; unknown client tokens never enable a substitute",
            func = function()
                local active = profiles(200)
                local peers = { a = decode(active, { 1, 200, 201 }), b = decode(active, { 200 }) }
                expect(peers.a["201"]).to.beNil()
                expect(PW.Potato._Ready(peers, { "a", "b" }, "200")).to.beTrue()
                expect(PW.Potato._Ready(peers, { "a", "b" }, "1")).to.beFalse()
                expect(PW.Potato._Ready(peers, { "a", "new" }, "200")).to.beFalse()
            end
        },
        {
            name = "Categories: only conventional guns have substitute models and handling defaults",
            func = function()
                local models = { ar = "rif_m4a1", smg = "smg_mp5", pistol = "pist_deagle", dmr = "snip_awp",
                    lmg = "rif_ak47", sniper = "snip_awp", shotgun = "shot_m3super90" }
                for category, model in pairs(models) do
                    local row = assert(PW.Potato._Category(category))
                    expect(row.model).to.equal("models/weapons/w_" .. model .. ".mdl")
                    expect(#row.hold > 0 and row.spread > 0 and row.reload > 0).to.beTrue()
                end
                expect(PW.Potato._Category(nil)).to.beNil()
                expect(PW.Potato._Category("special")).to.beNil()
                expect(PW.Potato._Category("unknown")).to.beNil()
            end
        }
    }
}
