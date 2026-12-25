-- Spawn safety regressions: real selector glue with injected geometry and controlled engine spawn outcomes.

---@generic T
---@param value T?
---@return T
local function must(value)
    return assert(value)
end

---@param name string
---@param ... any
---@return any
local function engineHook(name, ...)
    local module = must(must(PW.Modules).Get("match_rules")) --[[@as PW.Module]]
    return must(must(module._EngineHooks)[name])(module, ...)
end

---@param count integer
---@return PW.MapSpawn[]
local function points(count)
    ---@type PW.MapSpawn[]
    local out = {}
    for i = 1, count do out[i] = { pos = Vector(i * 32, 0, 1), yaw = 90 } end
    return out
end

---@param alive boolean
---@return Player
local function fakePlayer(alive)
    local fake = { IsValid = function() return true end, Team = function() return 1 end,
        Alive = function() return alive end, GetObserverMode = function() return OBS_MODE_NONE end }
    return fake --[[@as Player]]
end

return {
    groupName = "PW spawn exhaustion",
    beforeEach = function(state)
        state.rules, state.spawns, state.mode, state.jip = PW._MatchRules, PW._Spawns, PW.ActiveMode, PW._Jip
        PW._MatchRules = must(PW.MatchRules)._NewStore()
        PW._Spawns = must(PW.Spawns)._NewStore()
        PW.ActiveMode = { ClassName = "test_spawn_safety", Teams = 2 } --[[@as PW.Entity]]
    end,
    afterEach = function(state)
        PW._MatchRules, PW._Spawns, PW.ActiveMode, PW._Jip = state.rules, state.spawns, state.mode, state.jip
    end,
    cases = {
        {
            name = "Safety: search beyond the scoring sample for the last clear point at exact capacity",
            func = function()
                local spawns = must(PW.Spawns)
                local positions = points(12)
                local count = 0
                stub(math, "random").with(function(minimum) return minimum or 0 end)
                stub(spawns, "_SafePoint").with(function(pos)
                    count = count + 1
                    if pos == positions[12].pos then return pos end
                end)
                local result = must(spawns.Pick)(fakePlayer(false), { safe = true, sample = 1,
                    spawns = { [1] = positions }, enemies = {}, mates = {} })
                expect(result ~= nil).to.beTrue()
                expect(must(result).pos).to.equal(positions[12].pos)
                expect(count).to.equal(#positions)
            end
        },
        {
            name = "Safety: empty side never borrows generic or enemy points; blocked probes stop at the hard bound",
            func = function()
                local spawns = must(PW.Spawns)
                local count = 0
                stub(spawns, "_SafePoint").with(function() count = count + 1 end)
                local ply = fakePlayer(false)
                expect(must(spawns.Pick)(ply, { safe = true, sideOnly = true,
                    spawns = { [0] = points(1), [2] = points(1) }, enemies = {}, mates = {} })).to.beNil()
                expect(count).to.equal(0)
                expect(must(spawns.Pick)(ply, { safe = true, sideOnly = true,
                    spawns = { [1] = points(500) }, enemies = {}, mates = {} })).to.beNil()
                expect(count > 8).to.beTrue()
                expect(count).to.equal(spawns.Budget.maxSafety)
            end
        },
        {
            name = "Safety: overlapping coordinates are reserved, touching hulls fit and released slots are reusable",
            func = function()
                local spawns = must(PW.Spawns)
                local occupied = { Vector(0, 0, 0) }
                expect(spawns._Occupied(Vector(31, 0, 0), occupied)).to.beTrue()
                expect(spawns._Occupied(Vector(32, 0, 0), occupied)).to.beFalse()
                expect(spawns._Occupied(Vector(0, 0, 71), occupied)).to.beTrue()
                expect(spawns._Occupied(Vector(0, 0, 72), occupied)).to.beFalse()
                expect(spawns._Occupied(Vector(0, 0, 0), {})).to.beFalse()
            end
        },
        {
            name = "Geometry: unsupported feet and a solid exact hull both reject the candidate",
            func = function()
                local spawns = must(PW.Spawns)
                local pos = Vector(0, 0, 1)
                local grounded, blocked = false, false
                stub(util, "IsInWorld").with(function() return true end)
                stub(util, "TraceLine").with(function()
                    return { Hit = grounded, HitPos = Vector(0, 0, 0), HitNormal = Vector(0, 0, 1) }
                end)
                stub(util, "TraceHull").with(function(data)
                    expect(data.endpos).to.equal(pos)
                    return { StartSolid = blocked }
                end)
                local safe = must(spawns._SafePoint)
                local stats = { candidates = 1, probed = 1, traces = 0, ms = 0 }
                expect(safe(pos, fakePlayer(false), {}, stats)).to.beNil()
                expect(stats.traces).to.equal(1)
                grounded, blocked = true, true
                expect(safe(pos, fakePlayer(false), {}, stats)).to.beNil()
                expect(stats.traces).to.equal(3)
                blocked = false
                expect(safe(pos, fakePlayer(false), {}, stats)).to.equal(pos)
                expect(stats.traces).to.equal(5)
            end
        },
        {
            name = "Grounding: accept a measured 47-HU native start only along a clear vertical landing path",
            func = function()
                local safe = must(must(PW.Spawns)._SafePoint)
                local source = Vector(0, 0, 47)
                local floor, blocked = vector_origin, false
                local ply = fakePlayer(false)
                stub(util, "IsInWorld").returns(true)
                stub(util, "TraceLine").with(function(data)
                    expect(data.endpos.z).to.equal(source.z - 128)
                    return { Hit = data.endpos.z <= floor.z, HitPos = floor, HitNormal = Vector(0, 0, 1) }
                end)
                local hull = stub(util, "TraceHull").with(function(data)
                    expect(data.start.z > source.z).to.beTrue()
                    expect(data.start.x).to.equal(data.endpos.x)
                    expect(data.start.y).to.equal(data.endpos.y)
                    return { Hit = blocked, StartSolid = false, AllSolid = false }
                end)
                expect(safe(source, ply, {})).to.equal(Vector(0, 0, 1))
                blocked = true
                expect(safe(source, ply, {})).to.beNil()
                floor, blocked = Vector(0, 0, source.z - 129), false
                expect(safe(source, ply, {})).to.beNil()
                expect(hull.callCount).to.equal(2)
            end
        },
        {
            name = "Managed spawn: exhaustion emits no readiness and disconnected players are skipped",
            func = function()
                local rules, match = must(PW.MatchRules), must(PW.Match)
                stub(match, "GetPhase").with(function() return "LIVE" end)
                stub(match, "GetAbortReason").returns(nil)
                stub(PW, "Ask").with(function() return false end)
                local emitted, engine = 0, 0
                stub(PW, "Notify").with(function() emitted = emitted + 1 end)
                local ply = fakePlayer(false)
                stub(ply, "Spawn").with(function() engine = engine + 1 end)
                expect(must(rules.Spawn)(ply)).to.beFalse()
                expect(engine).to.equal(0)
                expect(emitted).to.equal(0)
                stub(ply, "IsValid").with(function() return false end)
                expect(must(rules.SpawnAll)({ ply })).to.beTrue()
                expect(engine).to.equal(0)
            end
        },
        {
            name = "Early spawn: a blocked slot cannot reach the engine or emit a live spawn notification",
            func = function()
                local rules, match = must(PW.MatchRules), must(PW.Match)
                local ply = fakePlayer(false)
                stub(match, "GetPhase").returns("PREMATCH")
                stub(match, "GetAbortReason").returns(nil)
                stub(PW, "Ask").returns(false)
                local engine, notify = stub(ply, "Spawn"), stub(PW, "Notify")
                local before = PW._Match
                local store = table.Copy(before)
                store.phase, store.queue = "PREMATCH", {}
                store.introActors = { actors = {}, preparing = false, managed = false, spawning = ply }
                PW._Match = store
                local ok, result = pcall(rules._PrepareActor, ply)
                PW._Match = before
                expect(ok).to.beTrue()
                expect(result).to.beFalse()
                expect(engine.callCount).to.equal(0)
                expect(notify.callCount).to.equal(0)
                expect(PW._MatchRules.points[ply]).to.beNil()
            end
        },
        {
            name = "Controlled startup: full batch aborts cleanly on exhaustion instead of trying later players",
            func = function()
                local rules, match = must(PW.MatchRules), must(PW.Match)
                local called = 0
                ---@type string?
                local reason
                stub(rules, "Spawn").with(function() called = called + 1; return false end)
                stub(match, "GetPhase").returns("LIVE")
                stub(match, "GetAbortReason").returns(nil)
                stub(match, "Abort").with(function(message) reason = message; return true end)
                expect(must(rules.SpawnAll)({ fakePlayer(false), fakePlayer(false) })).to.beFalse()
                expect(called).to.equal(1)
                expect(isstring(reason)).to.beTrue()
            end
        },
        {
            name = "A queued startup abort does not park participants or spawn anyone",
            func = function()
                local rules, match = must(PW.MatchRules), must(PW.Match)
                stub(match, "GetPhase").returns("LIVE")
                stub(match, "GetAbortReason").returns("startup already aborted")
                local ply = fakePlayer(true)
                local park, spawn = stub(ply, "Spectate"), stub(rules, "Spawn")
                expect(must(rules.SpawnAll)({ ply })).to.beFalse()
                expect(park.callCount).to.equal(0)
                expect(spawn.callCount).to.equal(0)
            end
        },
        {
            name = "Round boundary: quota departures and disconnected players take no slot before RoundStart",
            func = function()
                local manager, match = must(PW.BotsManager), must(PW.Match)
                local base = must(PW.Modes.GetStored("round_base")) --[[@as PW.RoundBase]]
                local leaving, disconnected, admitted = fakePlayer(false), fakePlayer(false), fakePlayer(false)
                local stillConnected = stub(disconnected, "IsValid").returns(false)
                stub(leaving, "UserID").returns(1)
                stub(disconnected, "UserID").returns(2)
                stub(admitted, "UserID").returns(3)
                stub(admitted, "Alive").returnsSequence({ false, true })
                stub(player, "GetAll").returns({ leaving, disconnected, admitted })
                stub(manager, "IsLeaving").with(function(ply) return ply == leaving end)
                stub(match, "GetPhase").returns("LIVE")
                stub(match, "GetAbortReason").returns(nil)
                local abort = stub(match, "Abort").returns(true)
                local spawned = stub(admitted, "Spawn")
                local rounds = 0
                stub(PW, "Notify").with(function(name) if name == "PW_RoundStart" then rounds = rounds + 1 end end)
                stub(PW, "Ask").with(function(name, ply)
                    if name == "PW_SelectSpawn" and ply ~= admitted then return false end
                end)
                local mode = setmetatable({ _Rounds = base._NewState(2, 2, 0, 60, 5),
                    _Prepare = function() return true end }, { __index = base })
                    --[[@as PW.RoundBase]]
                mode:_Run({ { kind = "start", round = 2, swapped = false, respawn = true } })
                expect(stillConnected.callCount > 0).to.beTrue()
                expect(spawned.callCount).to.equal(1)
                expect(rounds).to.equal(1)
                expect(abort.callCount).to.equal(0)
            end
        },
        {
            name = "Leaving bot bypasses the unmanaged selector and is parked until its pending disconnect",
            func = function()
                local manager, match, jip = must(PW.BotsManager), must(PW.Match), must(PW.Jip)
                local leaving, queried = fakePlayer(false), false
                stub(manager, "IsLeaving").returns(true)
                stub(match, "GetPhase").returns("LIVE")
                local park = stub(jip, "_DeferBlockedSpawn").returns(true)
                stub(PW, "Ask").with(function(name) if name == "PW_SelectSpawn" then queried = true end end)
                expect(engineHook("PlayerSelectSpawn", leaving)).to.equal(game.GetWorld())
                expect(park.callCount).to.equal(1)
                expect(queried).to.beFalse()
            end
        },
        {
            name = "Blocked live respawn backs off without aborting peers and resumes when a slot is released",
            func = function()
                local rules, match = must(PW.MatchRules), must(PW.Match)
                local now, available = 10, false
                stub(_G, "CurTime").with(function() return now end)
                stub(match, "GetPhase").returns("LIVE")
                stub(PW, "Ask").returns(0)
                local abort = stub(match, "Abort").returns(true)
                local spawn = stub(rules, "Spawn").with(function() return available end)
                local ply = fakePlayer(false)
                engineHook("PlayerDeathThink", ply)
                expect(spawn.callCount).to.equal(1)
                expect(PW._MatchRules.respawnAt[ply]).to.equal(11)
                engineHook("PlayerDeathThink", ply)
                expect(spawn.callCount).to.equal(1)
                now = 11
                engineHook("PlayerDeathThink", ply)
                expect(PW._MatchRules.respawnAt[ply]).to.equal(12)
                now, available = 12, true
                engineHook("PlayerDeathThink", ply)
                expect(spawn.callCount).to.equal(3)
                expect(abort.callCount).to.equal(0)
            end
        },
        {
            name = "Unmanaged blocked join: park after PlayerSpawn; release for the next match without aborting peers",
            func = function()
                local jip, match = must(PW.Jip), must(PW.Match)
                local marked, parked, released = false, false, false
                local abort = stub(match, "Abort").returns(true)
                stub(match, "GetPhase").returns("LIVE")
                stub(PW, "Ask").with(function(name) if name == "PW_SelectSpawn" then return false end end)
                ---@type (fun())?
                local deferred
                local store = must(jip._NewStore)({ phase = function() return "LIVE" end,
                    defer = function(fn) deferred = fn end, mark = function(_, active) marked = active end,
                    park = function() parked = true end, unpark = function() released = true end })
                PW._Jip = store
                local ply = fakePlayer(false)
                expect(engineHook("PlayerSelectSpawn", ply)).to.equal(game.GetWorld())
                expect(marked).to.beTrue()
                expect(must(jip._OnSpawn)(store, ply)).to.beTrue()
                expect(parked).to.beFalse()
                must(deferred)()
                expect(parked).to.beTrue()
                must(jip._OnPhase)(store, "PREMATCH")
                expect(released).to.beTrue()
                expect(marked).to.beFalse()
                expect(abort.callCount).to.equal(0)
            end
        },
        {
            name = "Managed spawn returns a marker and signals readiness only after actual placement",
            func = function()
                local match, rules = must(PW.Match), must(PW.MatchRules)
                stub(match, "GetPhase").returns("LIVE")
                stub(match, "GetAbortReason").returns(nil)
                local ply, pos, actual = fakePlayer(true), Vector(100, 200, 10), vector_origin
                stub(PW, "Ask").returns({ pos = pos, yaw = 30 })
                local marker = { Spawn = function() end, IsValid = function() return true end,
                    SetPos = function(_, wanted) expect(wanted).to.equal(pos) end,
                    SetAngles = function() end }
                stub(ents, "Create").returns(marker)
                stub(ply, "SetPos").with(function(_, placed) actual = placed end)
                stub(ply, "SetEyeAngles").with(function() end)
                stub(ply, "GetPos").with(function() return actual end)
                local notified = stub(PW, "Notify").with(function() expect(actual).to.equal(pos) end)
                stub(ply, "Spawn").with(function()
                    expect(engineHook("PlayerSelectSpawn", ply)).to.equal(marker)
                    expect(must(rules._Reserved)(fakePlayer(false))).to.deepEqual({ pos })
                    expect(notified.callCount).to.equal(0)
                    engineHook("PlayerSpawn", ply)
                end)
                expect(must(rules.Spawn)(ply)).to.beTrue()
                expect(notified.callCount).to.equal(1)
                expect(#must(rules._Reserved)(fakePlayer(false))).to.equal(0)
            end
        },
        {
            name = "Forced base spawn suitability checks clear points without permission to kill blockers",
            func = function()
                local check = stub(GAMEMODE, "IsSpawnpointSuitable").with(function(_, _, _, force)
                    expect(force).to.beFalse()
                    return true
                end)
                local ply = fakePlayer(true)
                expect(engineHook("IsSpawnpointSuitable", ply, NULL, true)).to.beTrue()
                expect(check.callCount).to.equal(1)
                expect(engineHook("IsSpawnpointSuitable", ply, NULL, false)).to.beNil()
                expect(check.callCount).to.equal(1)
            end
        }
    }
}
