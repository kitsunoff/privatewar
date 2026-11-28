-- S&D defender split (changes/planned/snd-bot-behaviour.md step 2e; maintainer decision 5, 2026-11-28): with two or
-- more defender bots every site gets at least one; one bot keeps the nearest-site rule; the split is drawn once per
-- round, stays stable, and is independent of the server-only attack site. Pure cases over plain round state and the
-- commander's Assign; the mode glue runs with stubbed engine wrappers.

---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.SNDLib
local function lib() return must(PW.SND) end

---@return PW.SNDMapData
local function layout()
    return { sites = {
        { id = "A", pos = Vector(0, 0, 0), approach = Vector(0, 0, 0), radius = 160, above = 96, below = 16 },
        { id = "B", pos = Vector(3000, 0, 0), approach = Vector(3000, 0, 0), radius = 160, above = 96, below = 16 }
    }, bomb = Vector(0, 0, 0), spawns = {
        [1] = { { pos = Vector(1500, 2000, 0), yaw = 0 } }, [2] = { { pos = Vector(200, -200, 0), yaw = 180 } }
    } }
end

---One attacker plus `count` defender bots (UserIDs 11..) and one human defender, all near site A.
---@param count integer
---@return PW.SNDActor[]
local function actors(count)
    ---@type PW.SNDActor[]
    local out = { { id = "bot:1", userId = 1, team = 1, alive = true, pos = Vector(1500, 2000, 0), use = false,
        clear = true, generation = 1 } }
    for i = 1, count do
        out[#out + 1] = { id = "bot:" .. (10 + i), userId = 10 + i, team = 2, alive = true,
            pos = Vector(100 + i, -100, 0), use = false, clear = true, generation = 1 }
    end
    out[#out + 1] = { id = "human:765", userId = 99, team = 2, alive = true, pos = Vector(120, -90, 0), use = false,
        clear = true, generation = 1 }
    return out
end

---@param seed integer
---@return fun(n: integer): integer
local function seeded(seed)
    local x = seed
    return function(n)
        x = (x * 1103515245 + 12345) % 2147483648
        return math.floor(x / 2147483648 * n) + 1
    end
end

---@param count integer
---@param seed integer
---@param attackSite string?
---@return PW.SNDState
local function round(count, seed, attackSite)
    local state = lib().NewRound(layout(), actors(count), 0, 1, "bot:1", attackSite)
    lib().AssignDefenders(state, seeded(seed))
    return state
end

---The commander's orders for the defender bots of a round (every bot stands near site A).
---@param state PW.SNDState
---@param count integer
---@return table<string, integer> site id -> bots ordered there
local function ordersBySite(state, count)
    ---@type PW.CommanderBot[]
    local bots = {}
    for i = 1, count do bots[i] = { id = 10 + i, pos = Vector(100 + i, -100, 0), team = 2 } end
    local out = must(PW.BotCommander).Assign(bots, lib().Objectives(state, 2), {}, 0, { teamSize = count })
    ---@type table<string, integer>
    local by = { A = 0, B = 0 }
    for _, order in pairs(out) do
        local site = order.id == "snd_A_hold" and "A" or (order.id == "snd_B_hold" and "B" or "?")
        by[site] = (by[site] or 0) + 1
    end
    return by
end

return {
    groupName = "PW SND defender split",
    cases = {
        {
            name = "SND split: team sizes 2 to 5 put at least one defender bot on each site, 1 keeps the nearest",
            func = function()
                for count = 1, 5 do
                    for seed = 1, 20 do
                        local by = ordersBySite(round(count, seed), count)
                        expect(by.A + by.B).to.equal(count)
                        if count >= 2 then
                            expect(by.A >= 1 and by.B >= 1).to.beTrue()
                        else
                            expect(by.A).to.equal(1) -- every bot stands at A: the nearest site wins
                        end
                    end
                end
            end
        },
        {
            name = "SND split: extra bots keep the nearest-site rule; humans and attackers are never pinned",
            func = function()
                local state = round(5, 7)
                local pins = must(state.defendSites)
                local count = 0
                for userId, site in pairs(pins) do
                    count = count + 1
                    expect(userId >= 11 and userId <= 15).to.beTrue()
                    expect(site == "A" or site == "B").to.beTrue()
                end
                expect(count).to.equal(2)
                expect(pins[99]).to.beNil()
                expect(pins[1]).to.beNil()
                local by = ordersBySite(state, 5)
                expect(by.A).to.equal(4)
                expect(by.B).to.equal(1)
                expect(next(round(1, 7).defendSites or {})).to.beNil()
            end
        },
        {
            name = "SND split: deterministic for an injected random and stable within a round",
            func = function()
                expect(round(4, 3).defendSites).to.deepEqual(round(4, 3).defendSites)
                ---@type table<string, boolean>
                local seen = {}
                for seed = 1, 30 do
                    local pins = must(round(4, seed).defendSites)
                    ---@type string[]
                    local key = {}
                    for userId, site in pairs(pins) do key[#key + 1] = userId .. site end
                    table.sort(key)
                    seen[table.concat(key, ",")] = true
                end
                expect(table.Count(seen) > 1).to.beTrue()
                local state = round(3, 5)
                local first = lib().Objectives(state, 2)
                local again = lib().Objectives(state, 2)
                expect(#first).to.equal(2)
                for i = 1, 2 do expect(again[i].eligible).to.deepEqual(first[i].eligible) end
            end
        },
        {
            name = "SND split: a pinned bot is eligible only for its site; the human defender for both",
            func = function()
                local state = round(2, 11)
                local pins = must(state.defendSites)
                for _, obj in ipairs(lib().Objectives(state, 2)) do
                    local eligible = must(obj.eligible)
                    expect(eligible[99]).to.beTrue()
                    for userId, site in pairs(pins) do
                        expect(eligible[userId] == true).to.equal(obj.id == "snd_" .. site .. "_hold")
                    end
                end
            end
        },
        {
            name = "SND split: information safety: the split ignores the attack site and stays out of snapshots",
            func = function()
                local a, b = round(4, 9, "A"), round(4, 9, "B")
                expect(a.defendSites).to.deepEqual(b.defendSites)
                local objA, objB = lib().Objectives(a, 2), lib().Objectives(b, 2)
                for i = 1, #objA do
                    expect(objA[i].id).to.equal(objB[i].id)
                    expect(objA[i].eligible).to.deepEqual(objB[i].eligible)
                end
                for _, view in ipairs({ { 1, "bot:1" }, { 2, "bot:11" }, { 2, "human:765" } }) do
                    local snap = lib().Snapshot(a, view[1], view[2], 0) --[[@as table<string, any>]]
                    expect(snap.defendSites).to.beNil()
                    expect(snap.attackSite).to.beNil()
                end
            end
        },
        {
            name = "SND split: PrepareRound draws the split once per round",
            func = function()
                local sndLib = lib()
                local samples = actors(3)
                stub(sndLib, "Roster").returns(samples)
                stub(sndLib, "AdmitRoster").with(function() end)
                stub(sndLib, "Invalidate").with(function() end)
                stub(sndLib, "Physical").with(function() end)
                stub(sndLib, "Publish").with(function() end)
                stub(sndLib, "NextGeneration").returns(1)
                stub(_G, "CurTime").returns(0)
                local mode = setmetatable({ _SNDMap = layout() }, { __index = must(PW.Modes.Get("snd")) })
                mode:PrepareRound(1, false)
                local state = must(mode._SND) --[[@as PW.SNDState]]
                local count = 0
                for _ in pairs(must(state.defendSites)) do count = count + 1 end
                expect(count).to.equal(2)
            end
        }
    }
}
