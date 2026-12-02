-- Controlled subsystem fixture, not a PW.Match.Start native match: LIVE and bot boards use scoped public providers.
-- Bodies, authored gm_construct geometry, Hardpoint lifecycle, commander, action, goals and CUserCmd are real.
-- The 56 unit separation check applies only to open Courtyard; it is not a design rule or a narrow-zone promise.
-- After arrival it allows two 16-unit goal tolerances and movement quantization on the open 192-unit cylinder.
local timerName, hookName = "PW.HardpointCrowdingNative", "PW.HardpointCrowdingInput"
local resources = include("privatewar_fixtures/resource_lifecycle.lua") --[[@as PW.TestFixtureResources]]

---@class PW.HardpointCrowdingNativeProbe
---@field bot Player
---@field board PW.BotBoard
---@field origin Vector
---@field commands integer
---@field traveled number
---@field ordered boolean
---@field objectiveGoal boolean

---@class PW.HardpointCrowdingNativeWindow
---@field at? number
---@field visit? integer
---@field last? number
---@field firstGoal? PW.BotGoal
---@field secondGoal? PW.BotGoal
---@field minimumOccupancy integer
---@field minimumDistance number
---@field maximumDistance number
---@field samples integer

---@return PW.HardpointCrowdingNativeWindow
local function newWindow()
    return { minimumOccupancy = 2, minimumDistance = math.huge, maximumDistance = 0, samples = 0 }
end

---@param test GLuaTest_TestState
local function cleanup(test)
    timer.Remove(timerName)
    hook.Remove("SetupMove", hookName)
    ---@type string[]
    local errors = {}
    ---@param fn fun()
    local function safely(fn)
        local ok, reason = pcall(fn)
        if not ok then errors[#errors + 1] = tostring(reason) end
    end
    if test.mode ~= nil then
        safely(function() assert(PW.Hardpoint).Cleanup(test.mode) end)
        PW.ActiveMode = test.originalMode
        test.mode = nil
    end
    for _, probe in ipairs(test.probes or {} --[[@as PW.HardpointCrowdingNativeProbe[] ]]) do
        safely(function() assert(PW.BotGoal)._Drop(probe.bot) end)
        if IsValid(probe.bot) then safely(function() probe.bot:Kick("Hardpoint crowding smoke complete") end) end
    end
    test.probes = {}
    if test.globals ~= nil then
        local saved = test.globals --[[@as table<string, number>]]
        SetGlobal2Int("pw_hp_score_1", saved.first)
        SetGlobal2Int("pw_hp_score_2", saved.second)
        SetGlobal2Float(assert(PW.MatchRules)._EndsKey, saved.ends)
        test.globals = nil
    end
    assert(#errors == 0, table.concat(errors, "; "))
end

---@param probes PW.HardpointCrowdingNativeProbe[]
---@param runtime PW.HardpointRuntime
---@param window PW.HardpointCrowdingNativeWindow
---@param now number
---@return PW.HardpointCrowdingNativeWindow, boolean
local function sample(probes, runtime, window, now)
    local state, hp = runtime.state, assert(PW.Hardpoint)
    local zone = state.layout.zones[state.index]
    local occupied, arrived = 0, 0
    for _, probe in ipairs(probes) do
        local bot = probe.bot
        assert(IsValid(bot) and bot:Alive() and bot:GetObserverMode() == OBS_MODE_NONE,
            "crowding smoke participant departed, died or became an observer")
        local pos, board = bot:GetPos(), probe.board
        probe.traveled = math.max(probe.traveled, probe.origin:Distance2D(pos))
        if hp.Inside(zone, pos) then occupied = occupied + 1 end
        local order = board.order
        if order ~= nil and order.id == runtime.objectiveId and order.objective.revision == state.visit then
            probe.ordered = true
        end
        local goal = board.goal
        if goal ~= nil and goal.priority == "objective" then
            probe.objectiveGoal = true
            if goal.status == "arrived" then arrived = arrived + 1 end
        end
    end
    if state.visit ~= 1 or occupied ~= 2 or arrived ~= 2 then return newWindow(), false end
    local distance = probes[1].bot:GetPos():Distance2D(probes[2].bot:GetPos())
    if distance < 56 then return newWindow(), false end
    local firstGoal, secondGoal = probes[1].board.goal, probes[2].board.goal
    if window.visit ~= state.visit or window.firstGoal ~= firstGoal or window.secondGoal ~= secondGoal
        or (window.last ~= nil and now - window.last > 0.5) then window = newWindow() end
    window.at, window.visit, window.last = window.at or now, state.visit, now
    window.firstGoal, window.secondGoal = firstGoal, secondGoal
    window.minimumOccupancy = math.min(window.minimumOccupancy, occupied)
    window.minimumDistance = math.min(window.minimumDistance, distance)
    window.maximumDistance = math.max(window.maximumDistance, distance)
    window.samples = window.samples + 1
    return window, now - window.at >= 2
end

return {
    groupName = "PW Hardpoint crowding real-input subsystem fixture",
    afterEach = cleanup,
    cases = {
        {
            name = "Hardpoint crowding: two real bots occupy and separate through ordinary inputs",
            async = true,
            timeout = 75,
            func = function(test)
                assert(game.GetMap() == "gm_construct", "crowding smoke requires authored gm_construct")
                local hp, api = assert(PW.Hardpoint), assert(PW.Bot)
                local mode = assert(PW.Modes.Get("hardpoint")) --[[@as PW.HardpointMode]]
                assert(mode._Hardpoint == nil, "crowding fixture cannot replace a running Hardpoint")
                test.mode, test.originalMode = mode, PW.ActiveMode
                -- Generation remains monotonic so a delayed client snapshot cannot collide with a future match.
                test.globals = { first = GetGlobal2Int("pw_hp_score_1", 0),
                    second = GetGlobal2Int("pw_hp_score_2", 0),
                    ends = GetGlobal2Float(assert(PW.MatchRules)._EndsKey, -1) }
                stub(assert(PW.Match), "GetPhase").with(function() return "LIVE" end)
                PW.ActiveMode = mode
                local originalSetting, originalGet = mode.Setting, api.Get
                stub(mode, "Setting").with(function(self, key)
                    if key == "zonetime" then return 70 end
                    return originalSetting(self, key)
                end)
                stub(hp, "Send").with(function() end)
                ---@type PW.HardpointCrowdingNativeProbe[]
                local probes = {}
                test.probes = probes
                local originalEnemy = assert(PW.IsEnemy)
                stub(PW, "IsEnemy").with(function(a, b)
                    for _, probe in ipairs(probes) do
                        if a == probe.bot or b == probe.bot then return false end
                    end
                    return originalEnemy(a, b)
                end)
                stub(api, "Get").with(function(ply)
                    for _, probe in ipairs(probes) do if ply == probe.bot then return probe.board end end
                    return originalGet(ply)
                end)
                for index = 1, 2 do
                    local bot = player.CreateNextBot("PW HP crowding " .. index)
                    assert(IsValid(bot), "crowding smoke requires two free player slots")
                    local board = { bot = bot, team = 1, intent = { buttons = 0 } }
                    local probe = { bot = bot, board = board, origin = Vector(), commands = 0, traveled = 0,
                        ordered = false, objectiveGoal = false }
                    probes[#probes + 1] = probe
                    bot:SetTeam(1)
                    assert(PW.MatchRules).Spawn(bot) -- Setup only; no placement or teleport during observation.
                    assert(bot:Alive() and bot:GetObserverMode() == OBS_MODE_NONE, "participant is not playable")
                    assert(not bot:GetNW2Bool("pw_spectating", false), "participant is held as a spectator")
                    probe.origin = bot:GetPos()
                end
                hp.Start(mode)
                local runtime = assert(mode._Hardpoint)
                local zone = runtime.state.layout.zones[1]
                assert(zone.id == "Courtyard" and zone.radius == 192, "expected authored open Courtyard fixture")
                local started, nextReport = CurTime(), CurTime() + 5
                local window, complete = newWindow(), false
                hook.Add("SetupMove", hookName, function(ply, _, cmd)
                    if math.abs(cmd:GetForwardMove()) + math.abs(cmd:GetSideMove()) == 0 then return end
                    for _, probe in ipairs(probes) do
                        if ply == probe.bot then probe.commands = probe.commands + 1 end
                    end
                end)
                timer.Create(timerName, 0.1, 0, function()
                    local ok, reason = pcall(function()
                        hp.Think(mode)
                        local now = CurTime()
                        local ready
                        window, ready = sample(probes, runtime, window, now)
                        complete = ready and runtime.state.scores[1] >= 2
                        for _, probe in ipairs(probes) do
                            complete = complete and probe.commands > 0 and probe.traveled > 64
                                and probe.ordered and probe.objectiveGoal
                        end
                        if now >= nextReport then
                            nextReport = now + 5
                            print(string.format("[PW] HP_CROWDING_PROGRESS visit=%d min=%.1f max=%.1f samples=%d",
                                runtime.state.visit, window.minimumDistance, window.maximumDistance, window.samples))
                        end
                    end)
                    if ok and not complete and CurTime() - started < 65 then return end
                    timer.Remove(timerName)
                    hook.Remove("SetupMove", hookName)
                    print(string.format("[PW] HP_CROWDING_RESULT ok=%s complete=%s minOccupancy=%d min=%.1f "
                        .. "max=%.1f samples=%d score=%d", tostring(ok), tostring(complete),
                        window.minimumOccupancy, window.minimumDistance, window.maximumDistance, window.samples,
                        runtime.state.scores[1]))
                    if not ok then print("[PW] HP_CROWDING_ERROR " .. tostring(reason)) end
                    for index, probe in ipairs(probes) do
                        local pos = IsValid(probe.bot) and tostring(probe.bot:GetPos()) or "disconnected"
                        print(string.format("[PW] HP_CROWDING_BOT %d commands=%d travel=%.1f order=%s goal=%s pos=%s",
                            index, probe.commands, probe.traveled, tostring(probe.ordered),
                            tostring(probe.objectiveGoal), pos))
                    end
                    local owned = { probes[1].bot, probes[2].bot }
                    cleanup(test)
                    expect(ok).to.beTrue()
                    expect(complete).to.beTrue()
                    expect(window.samples >= 2 and window.minimumOccupancy == 2).to.beTrue()
                    expect(window.minimumDistance >= 56).to.beTrue()
                    expect(runtime.state.scores[1] >= 2).to.beTrue()
                    for _, probe in ipairs(probes) do
                        expect(probe.commands > 0 and probe.traveled > 64).to.beTrue()
                        expect(probe.ordered and probe.objectiveGoal).to.beTrue()
                    end
                    resources.Disconnected(owned, done, timer.Simple)
                end)
            end
        }
    }
}
