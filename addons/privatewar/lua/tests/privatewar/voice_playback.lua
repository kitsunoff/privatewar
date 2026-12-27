-- Feed client audio callbacks from the server-only runner without relying on installed sound files.
---@type table<string, any>
local saved = {}
local loaded = false
return {
    groupName = "PW voice playback",
    afterEach = function()
        if not loaded then return end
        rawset(_G.hook, "Add", saved.add)
        rawset(_G, "MODULE", saved.module)
        rawset(_G, "LocalPlayer", saved.localPlayer)
        rawset(sound, "PlayFile", saved.open)
        rawset(PW, "_StopBotChatter", saved.stop)
        assert(PW.Voice).Playing = saved.playing
        loaded = false
    end,
    cases = {
        {
            name = "Voice: missing file, failed open and silent channels have no row; range resumes without replay",
            func = function()
                local voice = assert(PW.Voice)
                saved = { add = _G.hook.Add, module = rawget(_G, "MODULE"), localPlayer = rawget(_G, "LocalPlayer"),
                    open = rawget(sound, "PlayFile"), stop = rawget(PW, "_StopBotChatter"), playing = voice.Playing }
                loaded = true
                voice.Playing = {}
                local x, volume, plays, gain = 3000, 1, 0, -1
                local exists, muted, active = false, false, true
                local age, offset, mode = 0, 0, "Proximity"
                local speaker = {
                    IsValid = function() return true end, IsPlayer = function() return true end,
                    IsBot = function() return true end, Alive = function() return true end,
                    IsMuted = function() return muted end, GetVoiceVolumeScale = function() return 1 end,
                    WorldSpaceCenter = function() return Vector(x, 0, 0) end,
                    GetPos = function() return Vector(x, 0, 0) end
                } --[[@as Player]]
                local listener = { IsValid = function() return true end, GetPos = function() return Vector() end }
                local stream = {
                    IsValid = function() return true end, Stop = function() end,
                    Play = function() plays = plays + 1 end,
                    SetVolume = function(_, value) gain = value end,
                    SetPos = function() end, Set3DFadeDistance = function() end,
                    GetLength = function() return 2 end,
                    SetTime = function(_, value) offset = value end,
                    GetState = function() return active and 1 or 0 end
                }
                ---@type table<string, function>
                local callbacks = {}
                rawset(_G, "MODULE", { IsValid = function() return true end })
                rawset(_G, "LocalPlayer", function() return listener end)
                rawset(PW, "_StopBotChatter", nil)
                rawset(sound, "PlayFile", function(_, _, callback) callbacks.open = callback end)
                stub(net, "Receive").with(function(name, fn) callbacks[name] = fn end)
                stub(net, "ReadEntity").with(function() return speaker end)
                stub(net, "ReadBool").with(function() return false end)
                stub(net, "BytesLeft").with(function() return 4 end)
                stub(net, "ReadFloat").with(function() return age end)
                stub(_G, "CurTime").with(function() return 100 end)
                stub(net, "ReadString").with(function() return "lambdaplayers/vo/idle/test.wav" end)
                stub(file, "Exists").with(function() return exists end)
                -- The case's hook proxy reads a wrapper but writes to the real library. Restoring that
                -- wrapper into the library makes its call to _G.hook.Add recurse on every later hook.
                local capture = stub(_G.hook, "Add").with(function(_, _, fn) callbacks.tick = fn end)
                stub(PW, "Setting").with(function(key) return key == "voice.mode" and mode or volume end)
                include("privatewar/modules/bots_chatter/cl_init.lua")
                capture:Restore()
                expect(_G.hook.Add == saved.add).to.beTrue()
                callbacks.pw_bot_voice()
                expect(callbacks.open == nil).to.beTrue()
                exists = true
                callbacks.pw_bot_voice()
                callbacks.open(nil)
                expect(voice.Playing[speaker] == nil).to.beTrue()
                callbacks.pw_bot_voice()
                callbacks.open(stream)
                callbacks.tick()
                expect(gain).to.equal(0)
                expect(voice.Playing[speaker] == nil).to.beTrue()
                x = 100
                callbacks.tick()
                expect(gain).to.equal(1)
                expect(voice.Playing[speaker]).to.beTrue()
                muted = true
                callbacks.tick()
                expect(gain).to.equal(0)
                expect(voice.Playing[speaker] == nil).to.beTrue()
                muted = false
                callbacks.tick()
                expect(plays).to.equal(1)
                active = false
                callbacks.tick()
                expect(voice.Playing[speaker] == nil).to.beTrue()
                volume = 0
                callbacks.open = nil
                callbacks.pw_bot_voice()
                expect(callbacks.open == nil).to.beTrue()
                expect(plays).to.equal(1)
                volume, active, age = 1, true, 3
                callbacks.pw_bot_voice()
                callbacks.open(stream)
                expect(plays).to.equal(1)
                age = 0.5
                callbacks.pw_bot_voice()
                callbacks.open(stream)
                callbacks.tick()
                expect(plays).to.equal(2)
                expect(offset).to.equal(0.5)
                expect(voice.Playing[speaker]).to.beTrue()
                mode = "All Lobby"
                callbacks.tick()
                expect(voice.Playing[speaker] == nil).to.beTrue()
                x, age = 5000, 0
                callbacks.pw_bot_voice()
                callbacks.open(stream)
                callbacks.tick()
                expect(voice.Playing[speaker]).to.beTrue()
                mode = "Proximity"
                callbacks.tick()
                expect(voice.Playing[speaker] == nil).to.beTrue()
            end
        }
    }
}
