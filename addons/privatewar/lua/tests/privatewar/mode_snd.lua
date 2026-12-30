-- Authoritative S&D acceptance. Pure state/input samples; no damage, teleport or shortened production timers.
---@generic T
---@param value T?
---@return T
local function must(value) assert(value ~= nil, "expected S&D implementation") return value end
---@return PW.SNDLib
local function lib() return must(PW.SND) end
---@return PW.SNDMapData
local function layout()
    return { sites = {
        { id = "A", pos = Vector(0, 0, 0), approach = Vector(0, 0, 0), radius = 160, above = 96, below = 16 },
        { id = "B", pos = Vector(500, 0, 0), approach = Vector(500, 0, 0), radius = 160, above = 96, below = 16 }
    }, bomb = Vector(0, 0, 0), spawns = {
        [1] = { { pos = Vector(0, 0, 0), yaw = 0 } }, [2] = { { pos = Vector(500, 0, 0), yaw = 180 } }
    } }
end
---@return PW.SNDActor[]
local function actors()
    return { { id = "attacker", userId = 1, team = 1, alive = true, pos = Vector(0, 0, 0),
        use = true, clear = true, generation = 1 },
    { id = "defender", userId = 2, team = 2, alive = true, pos = Vector(500, 0, 0),
        use = false, clear = true, generation = 1 } }
end
---@return PW.SNDState, PW.SNDActor[]
local function round()
    local list = actors()
    return lib().NewRound(layout(), list, 0, 1, "attacker"), list
end
---@return PW.SNDState, PW.SNDActor[]
local function planted()
    local state, list = round()
    lib().Step(state, 0, list)
    lib().Step(state, 5, list)
    return state, list
end

---@return PW.SNDState, PW.SNDActor[]
local function squad()
    local list = actors()
    list[1].id, list[2].id = "bot:1", "bot:2"
    for i = 3, 5 do
        list[i] = { id = i == 5 and "human:5" or "bot:" .. i, userId = i, team = i == 3 and 1 or 2,
            alive = true, pos = Vector(100, 0, 0), use = false, clear = true, generation = 1 }
    end
    return lib().NewRound(layout(), list, 0, 1, list[1].id, "A"), list
end

---@param userId integer
---@param steamId string
---@return Player
local function scoringActor(userId, steamId)
    return { IsValid = function() return true end, IsPlayer = function() return true end,
        IsBot = function() return false end, UserID = function() return userId end,
        SteamID64 = function() return steamId end } --[[@as Player]]
end

return {
    groupName = "PW Search and Destroy",
    cases = {
        { name = "SND: unrelated casualties cannot invalidate an accepted use visit", func = function()
            local s, a = squad()
            local mode = setmetatable({ _SND = s, _Rounds = { phase = "round" } },
                { __index = must(PW.Modes.Get("snd")) }) --[[@as table<string, any>]]
            local function victim(id)
                return { UserID = function() return id end, IsBot = function() return true end,
                    SetNW2Bool = function() end }
            end
            local interrupted = false
            stub(PW, "Notify").with(function(event, key)
                if event == "PW_ObjectiveInvalidated" and key == "snd_A_plant" then interrupted = true end
            end)
            stub(must(PW.MatchRules), "ScoreKill").with(function() end)
            stub(lib(), "Physical").with(function() end)
            stub(lib(), "DropPoint").returns(Vector())
            lib().Step(s, 0, a)
            mode:PW_PlayerKilled(victim(3))
            expect(interrupted).to.beFalse()
            expect(must(s.interaction).userId).to.equal(1)
            mode:PW_PlayerKilled(victim(1))
            expect(interrupted).to.beTrue()
            expect(s.interaction).to.beNil()
        end },
        { name = "SND: accepted use protects only the actual holder until release", func = function()
            local s, a = squad()
            local mode = setmetatable({ _SND = s, _Rounds = { phase = "round" } },
                { __index = must(PW.Modes.Get("snd")) }) --[[@as table<string, any>]]
            local holder = { UserID = function() return 1 end, IsBot = function() return true end }
            local mate = { UserID = function() return 3 end, IsBot = function() return true end }
            expect(mode:PW_CanRunBotBehavior(holder, "fight")).to.beTrue()
            lib().Step(s, 0, a)
            expect(mode:PW_CanRunBotBehavior(holder, "objective")).to.beTrue()
            expect(mode:PW_CanRunBotBehavior(holder, "take_cover")).to.beFalse()
            expect(mode:PW_CanRunBotBehavior(mate, "take_cover")).to.beTrue()
            a[1].use = false
            lib().Step(s, 1, a)
            expect(mode:PW_CanRunBotBehavior(holder, "take_cover")).to.beTrue()
        end },
        { name = "SND squad: escort the chosen site without sharing the carrier's use or revealing the draw",
            func = function()
                local s, a = squad()
                local attack, defense = lib().Objectives(s, 1), lib().Objectives(s, 2)
                expect(#attack).to.equal(2)
                expect(attack[1].action).to.equal("plant")
                expect(attack[1].eligible).to.deepEqual({ [1] = true })
                expect(attack[2].action).to.equal("hold")
                expect(attack[2].eligible).to.deepEqual({ [3] = true })
                expect(attack[2].pos).to.equal(attack[1].pos)
                s.attackSite = "B"
                expect(lib().Objectives(s, 2)).to.deepEqual(defense)
                expect(lib().Objectives(s, 1)[2].pos).to.equal(s.map.sites[2].approach)
                lib().Death(s, a[1].id, 1, a[1].pos, 1)
                expect(#lib().Objectives(s, 1)).to.equal(1)
                expect(lib().Objectives(s, 1)[1].action).to.equal("collect")
            end },
        { name = "SND squad: one nearby defuser, support, human priority and prompt takeover",
            func = function()
                local s, a = squad()
                lib().Step(s, 0, a)
                lib().Step(s, 5, a)
                local retake = lib().Objectives(s, 2)
                expect(retake[1].action).to.equal("defuse")
                expect(retake[1].eligible).to.deepEqual({ [4] = true })
                expect((retake[1].urgency or 0) > 0).to.beTrue()
                expect(retake[2].action).to.equal("hold")
                expect(retake[2].eligible).to.deepEqual({ [2] = true })
                local guard = lib().Objectives(s, 1)
                expect((guard[1].urgency or 0) > 0).to.beTrue()
                a[5].pos, a[5].use = s.pos, true
                lib().Step(s, 6, a)
                expect(must(s.interaction).userId).to.equal(5)
                expect(lib().Objectives(s, 1)).to.deepEqual(guard)
                for _, obj in ipairs(lib().Objectives(s, 2)) do expect(obj.action).to.equal("hold") end
                a[5].use = false
                lib().Death(s, a[4].id, 4, a[4].pos, 6.1)
                lib().Step(s, 6.2, a)
                expect(lib().Objectives(s, 2)[1].eligible).to.deepEqual({ [2] = true })
            end },
        { name = "SND: the registered mode is labelled beta in its player-visible name", func = function()
            expect(must(PW.Modes.Get("snd")).Name).to.equal("(BETA) Search and Destroy")
        end },
        { name = "SND: a completed plant or defuse awards its score event to the actor once", func = function()
            local sndLib = lib()
            local plantSteamId = "76561198000000001"
            local planter = scoringActor(1, plantSteamId)
            local defuser = scoringActor(2, "76561198000000002")
            local replacement = scoringActor(99, plantSteamId)
            local samples = actors()
            samples[1].id, samples[2].id = sndLib.Identity(planter), sndLib.Identity(defuser)
            local state = sndLib.NewRound(layout(), samples, 0, 1, samples[1].id)
            local snd = setmetatable({ _SND = state }, { __index = must(PW.Modes.Get("snd")) })
                --[[@as PW.RoundBase]]
            local now = 0
            stub(_G, "CurTime").with(function() return now end)
            stub(player, "GetAll").returns({ replacement, planter, defuser })
            stub(sndLib, "Actors").returns(samples)
            stub(sndLib, "Invalidate").with(function() end)
            stub(sndLib, "Physical").with(function() end)
            stub(sndLib, "Publish").with(function() end)
            ---@type { actor: Player, id: string }[]
            local awards = {}
            stub(must(PW.Score), "Award").with(function(actor, id)
                awards[#awards + 1] = { actor = actor, id = id }
                return true, 100, 100
            end)

            expect(snd:RoundWinner(false)).to.beNil()
            now = 4.9
            expect(snd:RoundWinner(false)).to.beNil()
            expect(#awards).to.equal(0)
            now = 5
            expect(snd:RoundWinner(false)).to.beNil()
            expect(state.phase).to.equal("planted")
            expect(#awards).to.equal(1)
            expect(awards[1].id).to.equal("snd_plant")
            expect(rawequal(awards[1].actor, planter)).to.beTrue()

            samples[2].pos, samples[2].use = state.pos, true
            now = 6
            expect(snd:RoundWinner(false)).to.beNil()
            now = 13.4
            expect(snd:RoundWinner(false)).to.beNil()
            expect(#awards).to.equal(1)
            now = 13.5
            expect(snd:RoundWinner(false)).to.equal(2)
            expect(#awards).to.equal(2)
            expect(awards[2].id).to.equal("snd_defuse")
            expect(rawequal(awards[2].actor, defuser)).to.beTrue()
            now = 14
            expect(snd:RoundWinner(false)).to.equal(2)
            expect(#awards).to.equal(2)
        end },
        { name = "SND: plant and defuse are registered as 100-point score and XP events, not medals", func = function()
            local score = must(PW.Score)
            local events = must(must(PW.Registries).score_events)
            for _, id in ipairs({ "snd_plant", "snd_defuse" }) do
                local entity = events.Get(id)
                expect(entity ~= nil).to.beTrue()
                assert(entity ~= nil)
                expect(entity:IsValid()).to.beTrue()
                local event = entity --[[@as PW.ScoreEvent]]
                local points, xp = score._Resolve(event, nil)
                expect(points).to.equal(100)
                expect(xp).to.equal(100)
                expect(event.Medal == true).to.beFalse()
            end
        end },
        { name = "SND: one bomb survives competing pickups and carrier death disconnect", func = function()
            local s, a = round()
            expect(lib().Death(s, "attacker", 1, Vector(40, 0, 0), 1)).to.beTrue()
            expect(lib().Disconnect(s, "attacker", 1, Vector(90, 0, 0), 2)).to.beFalse()
            expect(s.pos).to.equal(Vector(40, 0, 0))
            a[1].alive = false
            for i = 3, 4 do
                a[#a + 1] = { id = "extra" .. i, userId = i, team = 1, alive = true, pos = s.pos,
                    use = false, clear = true, generation = 1 }
                s.roster["extra" .. i] = { userId = i, team = 1, alive = true, connected = true, spawned = true }
            end
            lib().Step(s, 3, a)
            expect(s.phase).to.equal("carried")
            expect(s.carrier).to.equal("extra3")
            lib().Step(s, 4, a)
            expect(s.carrier).to.equal("extra3")
        end },
        { name = "SND: held interactions cancel on invalid actor range release and round generation", func = function()
            for _, field in ipairs({ "alive", "use", "clear", "generation", "pos", "userId" }) do
                local s, a = round()
                lib().Step(s, 0, a)
                local actor = must(a[1]) --[[@as table<string, any>]]
                local old = actor[field]
                actor[field] = ({ alive = false, use = false, clear = false, generation = 2,
                    pos = Vector(999, 0, 0), userId = 99 })[field]
                lib().Step(s, 4, a)
                expect(s.interaction).to.beNil()
                actor[field] = old
                if s.phase ~= "resolved" then
                    lib().Step(s, 5, a)
                    expect(s.phase == "planted").to.beFalse()
                end
            end
        end },
        { name = "SND: exact plant defuse fuse and death boundaries resolve once", func = function()
            local s, a = round()
            lib().Step(s, 115, a)
            expect(lib().Step(s, 120, a)).to.equal(2)
            expect(s.phase).to.equal("resolved")
            expect(lib().Step(s, 200, a)).to.equal(2)
            local p, b = planted()
            expect(p.phase).to.equal("planted")
            b[2].pos, b[2].use = Vector(0, 0, 0), true
            lib().Step(p, 42.5, b)
            expect(lib().Step(p, 50, b)).to.equal(1)
            local d, c = planted()
            c[2].pos, c[2].use = Vector(0, 0, 0), true
            lib().Step(d, 6, c)
            expect(lib().Step(d, 13.5, c)).to.equal(2)
            expect(lib().Step(d, 99, c)).to.equal(2)
        end },
        { name = "SND: actor death cancels unfinished plant but completed plant survives carrier death",
            func = function()
            local s, a = round()
            lib().Step(s, 0, a)
            lib().Death(s, "attacker", 1, Vector(0, 0, 0), 5)
            a[1].alive = false
            expect(lib().Step(s, 5, a)).to.equal(2)
            expect(s.site).to.beNil()
            local p, b = planted()
            lib().Death(p, "attacker", 1, Vector(0, 0, 0), 5)
            b[1].alive = false
            local verdict, defer = lib().Step(p, 49, b)
            expect(verdict).to.beNil()
            expect(defer).to.beTrue()
            expect(lib().Step(p, 50, b)).to.equal(1)
        end },
        { name = "SND: reconnect and replacement cannot grant a second life", func = function()
            local s = round()
            expect(lib().Admit(s, "attacker", 1)).to.beTrue()
            expect(lib().Admit(s, "attacker", 1)).to.beFalse()
            lib().Disconnect(s, "attacker", 1, s.pos, 1)
            expect(lib().Admit(s, "attacker", 99)).to.beFalse()
            expect(lib().Admit(s, "new_join", 4)).to.beFalse()
            expect(lib().Admit(s, "replacement_bot", 5)).to.beFalse()
        end },
        { name = "SND: snapshots disclose only approved carrier drop and spectator information", func = function()
            local s = round()
            expect(lib().Snapshot(s, 1, "attacker", 0).carrier).to.equal(1)
            expect(lib().Snapshot(s, 2, "defender", 0).carrier).to.beNil()
            expect(lib().Snapshot(s, 0, "unknown", 0).carrier).to.beNil()
            lib().Death(s, "attacker", 1, Vector(40, 0, 0), 1)
            expect(lib().Snapshot(s, 1, "attacker", 1).pos).to.equal(s.pos)
            expect(lib().Snapshot(s, 2, "defender", 1).pos).to.beNil()
            local p = planted()
            expect(lib().Snapshot(p, 2, "defender", 6).pos).to.equal(p.pos)
            expect(lib().Snapshot(p, 2, "defender", 6).fuse).to.equal(50)
            expect(lib().Snapshot(p, 2, "defender", 6).action).to.beNil()
        end },
        { name = "SND: timeout planted overtime preplant elimination and both absent are deterministic",
            func = function()
            for _, sides in ipairs({ { false, true, 2 }, { true, false, 1 }, { false, false, false } }) do
                local s, a = round()
                a[1].alive, a[2].alive = sides[1], sides[2]
                expect(lib().Step(s, 1, a)).to.equal(sides[3])
            end
            local p, a = planted()
            p.deadline = 6
            local winner, defer = lib().Step(p, 7, a)
            expect(winner).to.beNil()
            expect(defer).to.beTrue()
        end },
        { name = "SND: authored map schema rejects missing sides duplicates invalid dimensions and remote approach",
            func = function()
                expect(lib().Validate(layout())).to.beTrue()
                local broken = layout()
                broken.sites[2].id = "A"
                expect(lib().Validate(broken)).to.beFalse()
                broken = layout()
                broken.sites[1].approach = Vector(999, 0, 0)
                expect(lib().Validate(broken)).to.beFalse()
                broken = layout()
                broken.spawns[2] = {}
                expect(lib().Validate(broken)).to.beFalse()
                for _, value in ipairs({ -1, 0, math.huge, 0 / 0 }) do
                    broken = layout()
                    broken.sites[1].radius = value
                    expect(lib().Validate(broken)).to.beFalse()
                end
            end },
        { name = "SND bots: sole attacker carries plants and guards through shared input rules", func = function()
            local s = round()
            local objectives = lib().Objectives(s, 1)
            local plant = must(objectives[1])
            expect(plant.action).to.equal("plant")
            expect(must(plant.eligible)[1]).to.beTrue()
            expect(plant.revision).to.equal(1)
            local p = planted()
            expect(must(lib().Objectives(p, 1)[1]).action).to.equal("hold")
        end },
        { name = "SND: authored site and side spawn arrays reject holes metadata and any-team fallback injection",
            func = function()
                local broken = layout()
                broken.spawns[0] = { { pos = Vector(999, 999, 0), yaw = 0 } }
                expect(lib().Validate(broken)).to.beFalse()
                broken = layout()
                broken.spawns[3] = broken.spawns[1]
                expect(lib().Validate(broken)).to.beFalse()
                broken = layout()
                local row = broken.spawns[1][1]
                broken.spawns[1] = { row, row, row }
                broken.spawns[1][2] = nil
                expect(lib().Validate(broken)).to.beFalse()
                broken = layout()
                rawset(broken.sites, "hidden", broken.sites[1])
                expect(lib().Validate(broken)).to.beFalse()
                broken = layout()
                broken.sites[1] = nil
                expect(lib().Validate(broken)).to.beFalse()
            end },
        { name = "SND bots: sole defender holds use to defuse and death promptly reassigns", func = function()
            local p = planted()
            local obj = must(lib().Objectives(p, 2)[1])
            expect(obj.action).to.equal("defuse")
            expect(must(obj.eligible)[2]).to.beTrue()
            lib().Death(p, "defender", 2, p.pos, 6)
            expect(must(must(lib().Objectives(p, 2)[1]).eligible)[2]).to.beNil()
        end },
        { name = "SND bots: defenders receive no hidden dropped bomb coordinates", func = function()
            local s = round()
            lib().Death(s, "attacker", 1, Vector(90, 90, 0), 1)
            for _, obj in ipairs(lib().Objectives(s, 2)) do
                expect(obj.pos == s.pos).to.beFalse()
                expect(obj.action == "collect").to.beFalse()
            end
        end },
        { name = "SND: missing ground out-of-world blocked and unreachable drops recover at the authored point",
            func = function()
                local s = round()
                local point, hit, inWorld, blocked, disconnected = Vector(400, 0, 0), false, true, false, false
                local victim = { GetPos = function() return point end }
                stub(util, "TraceLine").with(function()
                    return { Hit = hit, StartSolid = false, HitPos = point, HitNormal = Vector(0, 0, 1) }
                end)
                stub(util, "IsInWorld").with(function() return inWorld end)
                stub(util, "TraceHull").with(function() return { StartSolid = blocked } end)
                ---@param id integer
                local function area(id)
                    return { IsValid = function() return true end, GetID = function() return id end,
                        GetClosestPointOnArea = function(_, pos) return pos end,
                        GetAdjacentAreas = function() return {} end }
                end
                local first, other = area(1), area(2)
                stub(navmesh, "GetNearestNavArea").with(function(pos)
                    ---@cast pos Vector
                    return disconnected and pos.x > 100 and other or first
                end)
                local function drop() return lib().DropPoint(s, victim --[[@as Player]]) end
                expect(drop()).to.equal(s.map.bomb)
                hit, inWorld = true, false
                expect(drop()).to.equal(s.map.bomb)
                inWorld, disconnected = true, true
                expect(drop()).to.equal(s.map.bomb)
                disconnected, blocked = false, true
                expect(drop()).to.equal(s.map.bomb)
                blocked = false
                expect(drop()).to.equal(point + Vector(0, 0, 2))
            end },
        { name = "SND HUD: planted timer round end and local held-action labels use only approved snapshot facts",
            func = function()
                local s = round()
                local title, line = lib().HudText(lib().Snapshot(s, 2, "defender", 0), 0)
                expect(title).to.equal("SEARCH AND DESTROY")
                expect(line).to.equal("SITES A / B")
                local p = planted()
                title, line = lib().HudText(lib().Snapshot(p, 2, "defender", 6), 6)
                expect(title).to.equal("BOMB PLANTED  44s")
                expect(line).to.equal("SITES A / B")
                local view = lib().Snapshot(p, 2, "defender", 6)
                view.action = "defuse"
                local _, action = lib().HudText(view, 6)
                expect(action).to.equal("HOLD E TO DEFUSE")
                view.phase, view.fuse = "resolved", 0
                expect(lib().HudText(view, 999)).to.equal("ROUND OVER")
            end }
    }
}
