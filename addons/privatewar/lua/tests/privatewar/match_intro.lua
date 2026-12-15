-- Test the actual module callbacks with an isolated clock, match snapshot and replicated state.
local source = "privatewar/modules/match/"

---@param path string
---@param env table
local function execute(path, env)
    local chunk = CompileString(assert(file.Read(path, "LUA")), path, false)
    assert(isfunction(chunk), tostring(chunk))
    setfenv(chunk --[[@as function]], setmetatable(env, { __index = _G }))()
end

---@param duration number
---@return table<string, any>
local function fixture(duration)
    local lib = table.Copy(assert(PW.MatchIntro))
    lib._End = -1
    ---@type table<string, any>
    local wire = {}
    ---@type any[][]
    local events = {}
    ---@type table<string, function>
    local hooks, module = {}, {}
    local mode = { Name = "Test", Short = "T", Teams = 2 }
    local match = { phase = "PREMATCH", countdown = false, seq = 10, endsAt = 160 }
    local f = { lib = lib, now = 100, net = wire, events = events, duration = duration, match = match, mode = mode }
    match.clock = function() return f.now end
    ---@param key string
    ---@param value any
    local function publish(key, value) wire[key] = value end
    local env = {
        MODULE = module,
        PW = { MatchIntro = lib, _Match = match, ActiveMode = mode,
            Setting = function(id) return id == "match.introfreeze" and f.duration or 3 end,
            Match = { _NotifyDuringPhase = function(...) events[#events + 1] = { ... } end },
            HookFor = function(_, name, fn) hooks[name] = fn end },
        SetGlobal2Int = publish, SetGlobal2Float = publish, SetGlobal2String = publish, SetGlobal2Bool = publish
    }
    f.reload = function()
        module = {}
        env.MODULE = module
        execute(source .. "init.lua", env)
    end
    f.module = function() return module end
    f.phase = function(phase, at, countdown)
        local old = match.phase
        match.phase, match.seq, match.countdown, match.endsAt = phase, match.seq + 1, countdown, at
        assert(module.PW_PhaseChange)(module, phase, old, at)
    end
    f.tick = function(now)
        f.now = now
        assert(hooks.Tick)(module)
    end
    f.reload()
    return f
end

return {
    groupName = "PW PREMATCH intro lifecycle",
    cases = {
        {
            name = "Match-scoped intro defaults to five seconds and the legacy round id still resolves",
            func = function()
                local owner = assert(PW.Modules.Get("match"))
                local schema = PW.Settings._Schema(owner, "modules", function() end)
                local intro = assert(schema.introfreeze)
                expect({ intro.id, intro.scope, intro.min, intro.default }).to.deepEqual({
                    "match.introfreeze", "match", 0, 5
                })
                expect(assert(schema.roundfreeze).id).to.equal("match.roundfreeze")
            end
        },
        {
            name = "Readiness wait does not open an intro; only the final five seconds of the actual countdown do",
            func = function()
                local f = fixture(5)
                f.phase("PREMATCH", 160, false)
                f.tick(155)
                expect(#f.events).to.equal(0)
                f.phase("PREMATCH", 165, true)
                f.tick(159.999)
                expect(#f.events).to.equal(0)
                f.tick(160)
                expect(f.events).to.deepEqual({ { "PW_IntroFreezeStart", 5, 1 } })
                expect(f.net[f.lib.EndKey]).to.equal(165)
                expect(f.net[f.lib.SeqKey]).to.equal(f.match.seq)
                f.tick(164.99)
                expect(#f.events).to.equal(1)
                f.phase("LIVE", -1, false)
                expect(f.events[2]).to.deepEqual({ "PW_IntroFreezeEnd", 1 })
                expect(f.net[f.lib.EndKey]).to.equal(-1)
            end
        },
        {
            name = "Late snapshots reuse the shared window; mismatched phases, sequences and deadlines fail closed",
            func = function()
                local window = assert(PW.MatchIntro)._Window
                expect(window("PREMATCH", 7, 7, 105, 105)).to.equal(105)
                expect(window("PREMATCH", 8, 7, 105, 105)).to.beNil()
                expect(window("PREMATCH", 7, 7, 110, 105)).to.beNil()
                expect(window("PREMATCH", 7, 7, 105, -1)).to.beNil()
                expect(window("LOBBY", 7, 7, 105, 105)).to.beNil()
                expect(window("LIVE", 7, 7, 105, 105)).to.beNil()
            end
        },
        {
            name = "Reload retains a scheduled or active intro; abort ends it once and cannot reopen it",
            func = function()
                local f = fixture(5)
                f.phase("PREMATCH", 110, true)
                f.reload()
                f.tick(105)
                expect(#f.events).to.equal(1)
                f.reload()
                f.tick(106)
                expect(#f.events).to.equal(1)
                expect(f.net[f.lib.EndKey]).to.equal(110)
                f.phase("LOBBY", -1, false)
                f.tick(111)
                expect(f.events).to.deepEqual({ { "PW_IntroFreezeStart", 5, 1 }, { "PW_IntroFreezeEnd", 1 } })
                f.phase("PREMATCH", 171, false)
                f.phase("PREMATCH", 121, true)
                f.phase("LOBBY", -1, false)
                f.tick(121)
                expect(#f.events).to.equal(2)
            end
        },
        {
            name = "Zero intro or zero countdown emits no event; a short countdown never gets extended",
            func = function()
                local f = fixture(0)
                f.phase("PREMATCH", 105, true)
                f.tick(104)
                f.phase("LIVE", -1, false)
                expect(#f.events).to.equal(0)
                f.duration = 5
                f.phase("PREMATCH", 164, false)
                f.phase("PREMATCH", 104, true)
                f.phase("LIVE", -1, false)
                expect(#f.events).to.equal(0)
                f.phase("PREMATCH", 164, false)
                f.phase("PREMATCH", 106, true)
                expect(f.events).to.deepEqual({ { "PW_IntroFreezeStart", 2, 1 } })
                expect(f.net[f.lib.EndKey]).to.equal(106)
            end
        },
        {
            name = "A server tick that misses the entire intro neither emits hooks nor extends PREMATCH",
            func = function()
                local f = fixture(5)
                f.phase("PREMATCH", 110, true)
                f.tick(111)
                f.phase("LIVE", -1, false)
                expect(#f.events).to.equal(0)
            end
        },
        {
            name = "The retired round setting and timer compatibility method cannot delay live rounds",
            func = function()
                local f = fixture(5)
                f.phase("LIVE", -1, false)
                local module = f.module() --[[@as table<string, function>]]
                expect(module.PW_RoundPrepared).to.beNil()
                f.tick(103)
                expect(#f.events).to.equal(0)
                expect(f.lib.PlayAt(f.mode, 103)).to.equal(103)
                expect(assert(PW.MatchRules).PlayAt(f.mode, 103)).to.equal(103)
            end
        },
        {
            name = "Command lock clears movement and both fire buttons without touching the observer view angles",
            func = function()
                local movement, buttons, yaw = 100, bit.bor(IN_ATTACK, IN_ATTACK2, IN_JUMP), 120
                local cmd = {
                    ClearMovement = function() movement = 0 end,
                    ClearButtons = function() buttons = 0 end,
                    SetViewAngles = function() yaw = 0 end
                }
                assert(PW.MatchIntro)._ClearCommand(cmd --[[@as CUserCmd]])
                expect(movement).to.equal(0)
                expect(buttons).to.equal(0)
                expect(yaw).to.equal(120)
            end
        },
        {
            name = "Only staged players lose flashlight requests and command impulses",
            func = function()
                local module = assert(PW.Modules.Get("match"))
                local hooks = assert(module._EngineHooks)
                local intro = assert(PW.MatchIntro)
                local staged, impulse = false, 100
                stub(intro, "Window").with(function() return 10 end)
                stub(intro, "_LockedActor").with(function() return staged end)
                local cmd = { ClearMovement = function() end, ClearButtons = function() end,
                    SetImpulse = function(_, value) impulse = value end } --[[@as CUserCmd]]
                local start, light = assert(hooks.StartCommand), assert(hooks.PlayerSwitchFlashlight)
                start(module, NULL, cmd)
                expect(impulse).to.equal(100)
                expect(light(module, NULL, true)).to.beNil()
                staged = true
                start(module, NULL, cmd)
                expect(impulse).to.equal(0)
                expect(light(module, NULL, true)).to.beFalse()
            end
        },
        {
            name = "SetupMove clears residual speed, velocity and buttons only during the intro window",
            func = function()
                local mode = assert(PW.Modules.Get("match"))
                local setup = assert(assert(mode._EngineHooks).SetupMove)
                local active = false
                stub(assert(PW.MatchIntro), "Window").with(function() return active and 10 or nil end)
                local state = { forward = 100, side = 50, up = 25, velocity = Vector(10, 20, 30), buttons = IN_ATTACK }
                local move = {
                    SetForwardSpeed = function(_, value) state.forward = value end,
                    SetSideSpeed = function(_, value) state.side = value end,
                    SetUpSpeed = function(_, value) state.up = value end,
                    SetVelocity = function(_, value) state.velocity = value end,
                    SetButtons = function(_, value) state.buttons = value end
                } --[[@as CMoveData]]
                setup(mode, NULL, move)
                expect({ state.forward, state.side, state.up, state.velocity:LengthSqr(), state.buttons })
                    .to.deepEqual({ 100, 50, 25, 1400, IN_ATTACK })
                active = true
                setup(mode, NULL, move)
                expect({ state.forward, state.side, state.up, state.velocity:LengthSqr(), state.buttons })
                    .to.deepEqual({ 0, 0, 0, 0, 0 })
            end
        },
        {
            name = "Saturation is grayscale before the fade, interpolates smoothly, and is normal at LIVE",
            func = function()
                local saturation = assert(PW.MatchIntro)._Saturation
                expect(saturation(100, 100, 105)).to.equal(0)
                expect(saturation(104, 100, 105)).to.equal(0)
                expect(saturation(104.5, 100, 105)).to.equal(0.5)
                expect(saturation(105, 100, 105)).to.equal(1)
                expect(saturation(106, 100, 105)).to.equal(1)
            end
        },
        {
            name = "Lobby preview suppression is sequence-scoped and preserves an unrelated overlay",
            func = function()
                local l = table.Copy(assert(PW.Lobby))
                rawset(l, "_View", nil)
                local phase, preview, seq = "PREMATCH", false, 17
                ---@type table<string, any>?
                local root
                local module, closed = {}, 0
                ---@type table<string, function>
                local hooks = {}
                execute("privatewar/modules/lobby_ui/cl_init.lua", {
                    PW = { Lobby = l, Phase = { GetPhase = function() return phase end,
                        _GetSeq = function() return seq end },
                        MatchIntro = { Window = function() return preview and 105 or nil end },
                        Modules = { Get = function() return { IsValid = function() return true end } end },
                        UI = { CurrentRoot = function() return root end, RootOpen = function() return root ~= nil end,
                            OpenRoot = function() root = { rootId = "hub" } end,
                            CloseRoot = function() root, closed = nil, closed + 1 end },
                        HookFor = function(_, name, fn) hooks[name] = fn end },
                    MODULE = module, include = function() end, IsValid = function(value) return value ~= nil end,
                    concommand = { Add = function() end }, player = { GetCount = function() return 0 end },
                    net = { Receive = function() end, Start = function() end, SendToServer = function() end },
                    timer = { Create = function() end, Remove = function() end }
                })
                local tick = assert(hooks.Think)
                local phaseChanged = assert((module --[[@as table<string, function>]]).PW_PhaseChanged)
                l.Open()
                expect(assert(root).rootId).to.equal("hub")
                preview = true
                tick()
                expect(root).to.beNil()
                l.Open() -- F1 must not reopen the lobby during the preview.
                expect(root).to.beNil()
                expect(closed).to.equal(1)
                preview = false -- End-key update may arrive before the new phase. Do not flash the old countdown.
                tick()
                l.Open()
                expect(root).to.beNil()
                phaseChanged(module, phase)
                expect(root).to.beNil()
                seq = seq + 1 -- Client may receive a rearmed/new PREMATCH without the intervening LOBBY.
                phaseChanged(module, phase)
                expect(assert(root).rootId).to.equal("hub")
                preview = true
                tick()
                expect(root).to.beNil()
                seq, preview = seq + 1, false
                tick() -- NW2 can be visible to Think before the phase-change notification.
                expect(assert(root).rootId).to.equal("hub")
                phase = "LOBBY"
                phaseChanged(module, phase)
                expect(assert(root).rootId).to.equal("hub")
                root = { rootId = "pause" }
                phase, preview = "PREMATCH", true
                tick()
                expect(assert(root).rootId).to.equal("pause")
                phase, preview = "LOBBY", false
                phaseChanged(module, phase)
                expect(assert(root).rootId).to.equal("pause")
                expect(closed).to.equal(2)
                root = nil
                tick()
                expect(assert(root).rootId).to.equal("hub")
            end
        },
        {
            name = "The intro owns stock vital suppression even when the HUD module is absent",
            func = function()
                local lib = table.Copy(assert(PW.MatchIntro))
                local published, alive, observer, valid = false, true, OBS_MODE_NONE, true
                lib.Window = function() return published and 105 or nil end
                ---@type table<string, function>
                local hooks = {}
                local me = { Alive = function() return alive end, GetObserverMode = function() return observer end }
                execute(source .. "cl_init.lua", {
                    PW = { MatchIntro = lib, HookFor = function(_, name, fn) hooks[name] = fn end },
                    MODULE = {}, LocalPlayer = function() return me end,
                    IsValid = function(ply) return ply == me and valid end
                })
                local shouldDraw = assert(hooks.HUDShouldDraw)
                expect(shouldDraw(nil, "CHudHealth")).to.beNil()
                published = true
                expect(shouldDraw(nil, "CHudHealth")).to.beFalse()
                expect(shouldDraw(nil, "CHudBattery")).to.beFalse()
                expect(shouldDraw(nil, "CHudAmmo")).to.beNil()
                observer = OBS_MODE_FIXED
                expect(shouldDraw(nil, "CHudHealth")).to.beNil()
                observer, alive = OBS_MODE_NONE, false
                expect(shouldDraw(nil, "CHudHealth")).to.beNil()
                alive, valid = true, false
                expect(shouldDraw(nil, "CHudBattery")).to.beNil()
                valid, published = true, false
                expect(shouldDraw(nil, "CHudBattery")).to.beNil()
            end
        },
        {
            name = "The intro grades only the world render pass, with no shader in lobby, LIVE or stale phases",
            func = function()
                local lib = table.Copy(assert(PW.MatchIntro))
                local phase, now, published = "PREMATCH", 100, true
                ---@type table<string, function>
                local hooks = {}
                ---@type number[]
                local draws = {}
                lib.Window = function() return phase == "PREMATCH" and published and 105 or nil end
                execute(source .. "cl_init.lua", {
                    PW = { MatchIntro = lib, HookFor = function(_, name, fn) hooks[name] = fn end },
                    MODULE = {}, CurTime = function() return now end,
                    GetGlobal2Float = function() return 100 end,
                    DrawColorModify = function(params) draws[#draws + 1] = params["$pp_colour_colour"] end
                })
                expect(hooks.HUDPaint).to.beNil()
                expect(hooks.PostRenderVGUI).to.beNil()
                local render = assert(hooks.RenderScreenspaceEffects)
                render()
                now = 104.5
                render()
                phase = "LIVE"
                render()
                phase = "LOBBY"
                render()
                phase, published = "PREMATCH", false
                render()
                expect(draws).to.deepEqual({ 0, 0.5 })
            end
        }
    }
}
