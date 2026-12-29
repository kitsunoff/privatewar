local function owner() return assert(PW.Modules.Get("movement")) end

---@param name string
---@param ... any
local function engineHook(name, ...)
    local callback = assert(hook.GetTable()[name][owner()])
    callback(owner(), ...)
end

---@param bot boolean
local function actor(bot)
    local d = { blocked = false, grounded = true, writes = 0, moving = true }
    local ply = {
        IsValid = function() return true end, IsBot = function() return bot end,
        Alive = function() return true end, GetObserverMode = function() return OBS_MODE_NONE end,
        OnGround = function() return d.grounded end, GetWalkSpeed = function() return 150 end,
        GetNW2Bool = function(_, key) return key == "pw_sprint_blocked" and d.blocked end,
        SetNW2Bool = function(_, key, value)
            assert(key == "pw_sprint_blocked")
            d.blocked, d.writes = value, d.writes + 1
        end
    }
    return ply, d
end

---@param expect fun(subject: any): GLuaTest_Expect
---@param ply table
---@param d table
---@param blocked boolean
---@param extra? number
---@param predict? function
local function tick(expect, ply, d, blocked, extra, predict)
    local buttons = bit.bor(IN_SPEED, IN_FORWARD, extra or 0)
    local speed, client = 300, d.cap or 280
    local move = {
        KeyDown = function(_, key) return bit.band(buttons, key) ~= 0 end,
        GetButtons = function() return buttons end, SetButtons = function(_, n) buttons = n end,
        GetMaxSpeed = function() return speed end, SetMaxSpeed = function(_, n) speed = n end,
        GetMaxClientSpeed = function() return client end, SetMaxClientSpeed = function(_, n) client = n end,
        GetForwardSpeed = function() return d.moving and 300 or 0 end, GetSideSpeed = function() return 0 end
    }
    if predict then predict(nil, ply, move) else engineHook("SetupMove", ply, move) end
    expect(buttons).to.equal(bit.bor(blocked and 0 or IN_SPEED, IN_FORWARD, extra or 0))
    expect(speed).to.equal(blocked and 150 or 300)
    expect(client).to.equal(math.min(d.cap or 280, blocked and 150 or 280))
end

---@return function
local function prediction()
    local definition = {}
    local env = setmetatable({ MODULE = definition, CLIENT = true, SERVER = false }, { __index = _G })
    setfenv(assert(CompileFile("privatewar/modules/movement/shared.lua")), env)()
    return assert(rawget(definition, "_EngineHooks").SetupMove)
end

return {
    groupName = "PW sprint movement",
    beforeEach = function(s)
        s.phase, s.snapshot = "LIVE", PW._Settings.snapshot
        PW._Settings.snapshot = { ["movement.stamina"] = true }
        stub(PW.Phase, "GetPhase").with(function() return s.phase end)
        stub(engine, "TickInterval").with(function() return 0.1 end)
    end,
    afterEach = function(s)
        PW._Settings.snapshot = s.snapshot
        PW.Call(owner(), "PW_MatchEnd")
    end,
    cases = {
        { name = "SetupMove charges only server movement, exhausts after 3s and recovers while held", func = function()
            local predict = prediction()
            for _, bot in ipairs({ false, true }) do
                local ply, d = actor(bot)
                d.moving = false
                for _ = 1, 40 do tick(expect, ply, d, false) end
                d.moving = true
                for _ = 1, 40 do tick(expect, ply, d, false, IN_DUCK) end
                for _ = 1, 30 do
                    tick(expect, ply, d, false)
                    tick(expect, ply, d, false, nil, predict)
                    tick(expect, ply, d, false, nil, predict)
                end
                for _ = 1, 20 do
                    tick(expect, ply, d, true)
                    tick(expect, ply, d, true, nil, predict)
                end
                expect({ d.writes, d.blocked }).to.deepEqual({ 1, true })
                tick(expect, ply, d, false)
                expect({ d.writes, d.blocked }).to.deepEqual({ 2, false })
            end
        end },
        { name = "Jump locks through landing plus 0.5s; holding does not retrigger or raise caps", func = function()
            for _, bot in ipairs({ false, true }) do
                local ply, d = actor(bot)
                tick(expect, ply, d, true, IN_JUMP)
                d.grounded = false
                for _ = 1, 12 do tick(expect, ply, d, true, IN_JUMP) end
                d.grounded, d.cap = true, 110
                for _ = 1, 5 do tick(expect, ply, d, true, IN_JUMP) end
                tick(expect, ply, d, false, IN_JUMP)
                tick(expect, ply, d, false)
                tick(expect, ply, d, true, IN_JUMP)
            end
        end },
        { name = "Spawn, disconnect, abort and end retire both state and replicated block", func = function(s)
            local ply, d = actor(true)
            for _, event in ipairs({ "PlayerSpawn", "PlayerDisconnected", "PW_PhaseChange", "PW_MatchEnd",
                "PW_EntityDisabled" }) do
                tick(expect, ply, d, true, IN_JUMP)
                expect(d.blocked).to.beTrue()
                if event == "PW_EntityDisabled" then
                    assert(hook.GetTable().PW_EntityDisabled["PW.Movement"])("modules", "movement")
                elseif event == "PW_PhaseChange" or event == "PW_MatchEnd" then
                    PW.Call(owner(), event, "LOBBY", "LIVE")
                else
                    engineHook(event, ply)
                end
                expect(d.blocked).to.beFalse()
                tick(expect, ply, d, false)
            end
            s.phase = "PREMATCH"
            tick(expect, ply, d, false, IN_JUMP)
            s.phase = "LIVE"
            PW._Settings.snapshot = { ["movement.stamina"] = false, ["player_overrides.maxhealth"] = 35 }
            for _ = 1, 40 do tick(expect, ply, d, false, IN_JUMP) end
            expect(d.blocked).to.beFalse()
        end }
    }
}
