-- S&D attack site choice (changes/planned/snd-bot-behaviour.md step 2; maintainer decisions 2026-11-28): the
-- attackers' plant site is drawn uniformly per round with no memory of the previous round, a new carrier after a
-- drop draws it again, and the choice is server-only (never in a snapshot, never in defender objectives).
-- Pure cases over plain round state, plus the mode glue (PrepareRound, RoundWinner) with stubbed engine wrappers.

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
        { id = "B", pos = Vector(900, 0, 0), approach = Vector(900, 0, 0), radius = 160, above = 96, below = 16 }
    }, bomb = Vector(0, 0, 0), spawns = {
        [1] = { { pos = Vector(0, 0, 0), yaw = 0 } }, [2] = { { pos = Vector(900, 0, 0), yaw = 180 } }
    } }
end

---Two attackers far from both sites (no plant can start) and one defender.
---@return PW.SNDActor[]
local function actors()
    return {
        { id = "first", userId = 1, team = 1, alive = true, pos = Vector(400, 400, 0), use = false, clear = true,
            generation = 1 },
        { id = "second", userId = 2, team = 1, alive = true, pos = Vector(400, 400, 0), use = false, clear = true,
            generation = 1 },
        { id = "defender", userId = 3, team = 2, alive = true, pos = Vector(400, -400, 0), use = false,
            clear = true, generation = 1 }
    }
end

---A deterministic integer source for random(n): a linear congruential generator, no math.randomseed.
---@param seed integer
---@return fun(n: integer): integer
local function seeded(seed)
    local x = seed
    return function(n)
        x = (x * 1103515245 + 12345) % 2147483648
        return math.floor(x / 2147483648 * n) + 1
    end
end

---@param list integer[]
---@return fun(n: integer): integer
local function scripted(list)
    local i = 0
    return function(n)
        i = i + 1
        return math.min(n, list[(i - 1) % #list + 1])
    end
end

---The id of the only objective when it is a plant, else a marker that fails the comparison (`expect` exists only
---inside test functions).
---@param objectives PW.BotObjective[]
---@return string
local function plantId(objectives)
    if #objectives ~= 1 or objectives[1].action ~= "plant" then return "not a single plant objective" end
    return objectives[1].id
end

---The S&D mode with the engine wrappers stubbed; returns the mode instance. The test passes its `stub`, which
---exists only inside test functions.
---@param stub any
---@param samples PW.SNDActor[]
---@return table<string, any>
local function stubbedMode(stub, samples)
    local sndLib = lib()
    stub(sndLib, "Roster").returns(samples)
    stub(sndLib, "Actors").returns(samples)
    stub(sndLib, "AdmitRoster").with(function() end)
    stub(sndLib, "Invalidate").with(function() end)
    stub(sndLib, "Physical").with(function() end)
    stub(sndLib, "Publish").with(function() end)
    stub(sndLib, "NextGeneration").returns(1)
    stub(_G, "CurTime").returns(0)
    return setmetatable({ _SNDMap = layout() }, { __index = must(PW.Modes.Get("snd")) })
end

return {
    groupName = "PW SND attack site choice",
    cases = {
        {
            name = "SND site: PickAttackSite is uniform over 1000 seeded draws and picks both sites",
            func = function()
                local sites = layout().sites
                ---@type table<string, integer>
                local counts = { A = 0, B = 0 }
                local random = seeded(20261128)
                for _ = 1, 1000 do
                    local id = must(lib().PickAttackSite(sites, random))
                    counts[id] = counts[id] + 1
                end
                expect(counts.A + counts.B).to.equal(1000)
                expect(counts.A >= 450 and counts.A <= 550).to.beTrue()
                local again = seeded(20261128)
                expect(lib().PickAttackSite(sites, again)).to.equal(lib().PickAttackSite(sites, seeded(20261128)))
                local script = scripted({ 1, 2 })
                expect(lib().PickAttackSite(sites, script)).to.equal("A")
                expect(lib().PickAttackSite(sites, script)).to.equal("B")
            end
        },
        {
            name = "SND site: the draw has no memory: the previous round's site is as likely as the other",
            func = function()
                local sites = layout().sites
                -- The same draw gives the same site whatever was chosen before, so a repeat is never weighted down.
                for _, previous in ipairs({ "A", "B" }) do
                    expect(previous).toNot.beNil()
                    expect(lib().PickAttackSite(sites, function() return 1 end)).to.equal("A")
                    expect(lib().PickAttackSite(sites, function() return 2 end)).to.equal("B")
                end
                -- Over seeded rounds a repeat of the previous site happens about half the time.
                local random, repeats, last = seeded(7), 0, nil
                for _ = 1, 1000 do
                    local id = lib().PickAttackSite(sites, random)
                    if id == last then repeats = repeats + 1 end
                    last = id
                end
                expect(repeats >= 430 and repeats <= 570).to.beTrue()
            end
        },
        {
            name = "SND site: a single valid site always returns it; no site returns nil; bad draws stay in range",
            func = function()
                local one = { layout().sites[2] }
                for _, draw in ipairs({ 1, 2, 0, 99 }) do
                    expect(lib().PickAttackSite(one, function() return draw end)).to.equal("B")
                end
                expect(lib().PickAttackSite({}, function() return 1 end)).to.beNil()
                expect(lib().PickAttackSite(layout().sites, function() return 0 end)).to.equal("A")
                expect(lib().PickAttackSite(layout().sites, function() return 7 end)).to.equal("B")
            end
        },
        {
            name = "SND site: carried plant objective uses state.attackSite; NewRound without it keeps sites[1]",
            func = function()
                local state = lib().NewRound(layout(), actors(), 0, 1, "first", "B")
                expect(state.attackSite).to.equal("B")
                expect(plantId(lib().Objectives(state, 1))).to.equal("snd_B_plant")
                local old = lib().NewRound(layout(), actors(), 0, 1, "first")
                expect(old.attackSite).to.equal("A")
                expect(plantId(lib().Objectives(old, 1))).to.equal("snd_A_plant")
                local unknown = lib().NewRound(layout(), actors(), 0, 1, "first", "Z")
                expect(unknown.attackSite).to.equal("A")
            end
        },
        {
            name = "SND site: a new carrier after a drop re-picks the site; the same carrier keeps it",
            func = function()
                local samples = actors()
                local state = lib().NewRound(layout(), samples, 0, 1, "first", "A")
                expect(lib().RefreshAttackSite(state, function() return 2 end)).to.beFalse()
                expect(state.attackSite).to.equal("A")
                expect(lib().Death(state, "first", 1, Vector(400, 400, 0), 1)).to.beTrue()
                samples[1].alive = false
                expect(state.phase).to.equal("dropped")
                expect(lib().RefreshAttackSite(state, function() return 2 end)).to.beFalse()
                lib().Step(state, 2, samples)
                expect(state.phase).to.equal("carried")
                expect(state.carrier).to.equal("second")
                expect(lib().RefreshAttackSite(state, function() return 2 end)).to.beTrue()
                expect(state.attackSite).to.equal("B")
                expect(plantId(lib().Objectives(state, 1))).to.equal("snd_B_plant")
                expect(lib().RefreshAttackSite(state, function() return 1 end)).to.beFalse()
                expect(state.attackSite).to.equal("B")
            end
        },
        {
            name = "SND site: a round without a starting carrier picks on the first pickup",
            func = function()
                local samples = actors()
                local state = lib().NewRound(layout(), { samples[3] }, 0, 1, nil, "B")
                expect(state.phase).to.equal("dropped")
                state.roster.first = { userId = 1, team = 1, alive = true, connected = true, spawned = true }
                samples[1].pos = Vector(0, 0, 0)
                lib().Step(state, 1, samples)
                expect(state.carrier).to.equal("first")
                expect(lib().RefreshAttackSite(state, function() return 1 end)).to.beTrue()
                expect(state.attackSite).to.equal("A")
            end
        },
        {
            name = "SND site: PrepareRound draws the site each round with math.random and keeps no previous site",
            func = function()
                local all = actors()
                -- One attacker, so the carrier draw is random(1) and every random(2) is the site draw.
                local mode = stubbedMode(stub, { all[1], all[3] })
                local draws = scripted({ 1, 2, 2, 2, 1 })
                stub(math, "random").with(function(n) return n == 2 and draws(n) or 1 end)
                ---@type string[]
                local picked = {}
                for round = 1, 5 do
                    mode:PrepareRound(round, false)
                    local state = must(mode._SND) --[[@as PW.SNDState]]
                    picked[#picked + 1] = must(state.attackSite)
                end
                expect(table.concat(picked, "")).to.equal("ABBBA")
                expect(mode._SNDLastSite).to.beNil()
            end
        },
        {
            name = "SND site: RoundWinner re-picks the site when another attacker picks up the dropped bomb",
            func = function()
                local samples = actors()
                local mode = stubbedMode(stub, samples)
                -- One stub only: a second stub of the same key would not restore math.random after the case.
                local draw = 1
                stub(math, "random").with(function() return draw end)
                mode:PrepareRound(1, false)
                local state = must(mode._SND) --[[@as PW.SNDState]]
                expect(state.attackSite).to.equal("A")
                local carrier = must(state.carrier)
                local other = carrier == "first" and "second" or "first"
                for _, actor in ipairs(samples) do
                    if actor.id == carrier then actor.alive = false end
                    if actor.id == other then actor.pos = Vector(400, 400, 0) end
                end
                local member = state.roster[carrier]
                lib().Death(state, carrier, member.userId, Vector(400, 400, 0), 1)
                expect(state.phase).to.equal("dropped")
                draw = 2
                mode:RoundWinner(false)
                expect(state.carrier).to.equal(other)
                expect(state.attackSite).to.equal("B")
                expect(plantId(mode:BotObjectives(1))).to.equal("snd_B_plant")
            end
        },
        {
            name = "SND site: snapshots never carry attackSite; defender objectives match for either attack site",
            func = function()
                local forA = lib().NewRound(layout(), actors(), 0, 1, "first", "A")
                local forB = lib().NewRound(layout(), actors(), 0, 1, "first", "B")
                for _, state in ipairs({ forA, forB }) do
                    for _, view in ipairs({ { 1, "first" }, { 2, "defender" }, { 1, "second" } }) do
                        local snap = lib().Snapshot(state, view[1], view[2], 0) --[[@as table<string, any>]]
                        expect(snap.attackSite).to.beNil()
                        for _, value in pairs(snap) do expect(value).toNot.equal(state.attackSite) end
                    end
                end
                local defendA, defendB = lib().Objectives(forA, 2), lib().Objectives(forB, 2)
                expect(#defendA).to.equal(2)
                expect(#defendB).to.equal(2)
                for i, obj in ipairs(defendA) do
                    expect(obj.id).to.equal(defendB[i].id)
                    expect(obj.pos).to.equal(defendB[i].pos)
                    expect(obj.action).to.equal("hold")
                end
            end
        }
    }
}
