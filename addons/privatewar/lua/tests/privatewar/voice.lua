-- Exercise the same routing decision at the server hook and client speaker filter.
---@param x number
---@return Player
local function actor(x)
    return {
        IsValid = function() return true end,
        IsBot = function() return false end,
        GetPos = function() return Vector(x, 0, 0) end,
        IsMuted = function() return false end,
        GetVoiceVolumeScale = function() return 1 end
    } --[[@as Player]]
end

return {
    groupName = "PW voice routing",
    afterEach = function(state)
        if not state.client then return end
        state.client = false
        state.modules._Release()
        state.hud._Release()
        _G.hook.Remove("PW_EntityDisabled", "PW.Voice.Cleanup")
        if state.previous ~= nil then _G.hook.Add("PW_EntityDisabled", "PW.Voice.Cleanup", state.previous) end
        rawset(_G, "LocalPlayer", state.listener)
        rawset(_G, "FrameNumber", state.frame)
        rawset(_G, "MODULE", state.module)
        rawset(_G, "HUDELEMENT", state.element)
        PW.Voice, PW.Modules, PW.Hud = state.voice, state.oldModules, state.oldHud
    end,
    cases = {
        {
            name = "Voice: client start falls through without a working HUD; snapshot disable cannot revive speech",
            func = function(state)
                local listener, human = actor(0), actor(1)
                local visible, frame = true, 50
                local modules = PW.Registry.New("modules", { preRegister = function() end })
                local hud = PW.Registry.New("hud", { preRegister = function() end })
                state.modules, state.hud = modules, hud
                state.voice, state.oldModules, state.oldHud = PW.Voice, PW.Modules, PW.Hud
                state.listener, state.frame = rawget(_G, "LocalPlayer"), rawget(_G, "FrameNumber")
                state.module, state.element = rawget(_G, "MODULE"), rawget(_G, "HUDELEMENT")
                local observers = _G.hook.GetTable().PW_EntityDisabled or {} --[[@as table<string, function>]]
                state.previous = observers["PW.Voice.Cleanup"]
                state.client = true
                rawset(_G, "LocalPlayer", function() return listener end)
                rawset(_G, "FrameNumber", function() return frame end)
                local get = _G.GetConVar
                stub(_G, "GetConVar").with(function(name)
                    if name == "pw_hud" then return { GetBool = function() return visible end } end
                    return get(name)
                end)
                local module, element = {}, {}
                rawset(_G, "MODULE", module)
                rawset(_G, "HUDELEMENT", element)
                PW.Voice = nil
                include("privatewar/modules/voice/shared.lua")
                include("privatewar/modules/voice/cl_init.lua")
                include("privatewar/hud/voice.lua")
                modules.Register(module, "voice")
                modules.Register({}, "hud")
                modules.ResolveAll()
                hud.Register(element, "voice")
                hud.ResolveAll()
                PW.Modules, PW.Hud = modules, hud
                local owner, badge = assert(modules.Get("voice")), assert(hud.Get("voice"))
                local voice = assert(rawget(PW, "Voice")) --[[@as PW.VoiceLib]]
                ---@param name string
                ---@return function?
                local function handler(name) return (_G.hook.GetTable()[name] or {})[owner] end
                local start, finish = assert(handler("PlayerStartVoice")), assert(handler("PlayerEndVoice"))
                expect(start(owner, human) == nil).to.beTrue() -- no HUD frame yet
                finish(owner, human)
                expect(badge:ShouldDraw()).to.beFalse()
                visible = false
                expect(start(owner, human) == nil).to.beTrue()
                finish(owner, human)
                visible = true
                local apply = assert(PW.Enable)._Apply
                local registries = { modules = modules, hud = hud }
                apply(registries, { modules = { hud = true } })
                expect(start(owner, human) == nil).to.beTrue()
                finish(owner, human)
                apply(registries, { hud = { voice = true } })
                expect(start(owner, human) == nil).to.beTrue()
                finish(owner, human)
                apply(registries, {})
                frame = frame + 3
                expect(start(owner, human) == nil).to.beTrue() -- stale paint loop
                finish(owner, human)
                expect(badge:ShouldDraw()).to.beFalse()
                expect(start(owner, human)).to.beTrue()
                expect(badge:ShouldDraw()).to.beTrue()
                local rows = {} ---@type Player[]
                expect(voice.Speakers(listener, rows)).to.beTrue()
                expect(rows[1]).to.equal(human)
                apply(registries, { modules = { voice = true } })
                expect(handler("PlayerStartVoice") == nil).to.beTrue()
                expect(handler("PlayerEndVoice") == nil).to.beTrue() -- end while unsubscribed
                expect(voice.Speakers(listener, rows)).to.beFalse()
                expect(#rows).to.equal(0)
                apply(registries, {})
                expect(badge:ShouldDraw()).to.beFalse()
                expect(assert(handler("PlayerStartVoice"))(owner, human)).to.beTrue()
                assert(handler("EntityRemoved"))(owner, human)
                expect(badge:ShouldDraw()).to.beFalse()
                expect(start(owner, human)).to.beTrue()
                finish(owner, human)
                expect(badge:ShouldDraw()).to.beFalse()
            end
        },
        {
            name = "Voice: default proximity includes its boundary and crossing it cuts both routes",
            func = function()
                local voice = assert(PW.Voice)
                local mod = assert(assert(PW.Registries.modules).Get("voice"))
                ---@type fun(self: table, listener: Player, speaker: Player): boolean, boolean
                local route = assert(rawget(mod, "_EngineHooks")).PlayerCanHearPlayersVoice
                local listener = actor(0)
                local mode = "Proximity"
                stub(PW, "Setting").with(function() return mode end)
                expect(mod.Settings.mode.default).to.equal("Proximity")
                for _, x in ipairs({ 1799, 1800, 1801, 10000, 100 }) do
                    local speaker = actor(x)
                    local audible, spatial = route(mod, listener, speaker)
                    expect(audible).to.equal(x <= 1800)
                    expect(spatial).to.beTrue()
                    expect(voice.Audible(listener, speaker, false)).to.equal(audible)
                end
                mode = "All Lobby"
                local audible, spatial = route(mod, listener, actor(10000))
                expect(audible).to.beTrue()
                expect(spatial).to.beFalse()
                expect(voice.Audible(listener, actor(10000), true)).to.beTrue()
            end
        },
        {
            name = "Voice: mute, zero voice scale and disconnected speakers never pass the local filter",
            func = function()
                local voice = assert(PW.Voice)
                local listener, speaker = actor(0), actor(1)
                rawset(speaker, "IsMuted", function() return true end)
                expect(voice.Audible(listener, speaker, true)).to.beFalse()
                rawset(speaker, "IsMuted", function() return false end)
                rawset(speaker, "GetVoiceVolumeScale", function() return 0 end)
                expect(voice.Audible(listener, speaker, false)).to.beFalse()
                rawset(speaker, "GetVoiceVolumeScale", function() return 1 end)
                speaker.IsValid = function() return false end
                expect(voice.Audible(listener, speaker, true)).to.beFalse()
            end
        },
        {
            name = "Voice: simultaneous speakers disappear independently on stop, departure and range exit",
            func = function()
                local voice = assert(PW.Voice)
                local listener, a, b = actor(0), actor(1), actor(2000)
                local playing = { [a] = true, [b] = true }
                ---@type Player[]
                local rows = {}
                voice.Collect(listener, playing, true, rows)
                expect(#rows).to.equal(2)
                voice.Collect(listener, playing, false, rows)
                expect(#rows).to.equal(1)
                expect(rows[1]).to.equal(a)
                playing[a] = nil
                voice.Collect(listener, playing, true, rows)
                expect(#rows).to.equal(1)
                expect(rows[1]).to.equal(b)
                b.IsValid = function() return false end
                voice.Collect(listener, playing, true, rows)
                expect(#rows).to.equal(0)
                expect(playing[b] == nil).to.beTrue()
            end
        }
    }
}
