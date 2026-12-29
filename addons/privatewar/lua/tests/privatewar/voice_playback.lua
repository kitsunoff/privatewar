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
        PW.Voice = saved.voice
        loaded = false
    end,
    cases = {
        {
            name = "Voice: missing file, failed open and silent channels have no row; range resumes without replay",
            func = function()
                saved = { add = _G.hook.Add, module = rawget(_G, "MODULE"), localPlayer = rawget(_G, "LocalPlayer"),
                    open = rawget(sound, "PlayFile"), stop = rawget(PW, "_StopBotChatter"), voice = PW.Voice }
                loaded = true
                PW.Voice = nil
                local x, volume, plays, gain = 3000, 1, 0, -1
                local starts, ends, scale, connected = 0, 0, 1, true
                local enabled = true
                local exists, muted, active = false, false, true
                local age, offset, mode = 0, 0, "Proximity"
                local speaker = {
                    IsValid = function() return connected end, IsPlayer = function() return true end,
                    IsBot = function() return true end, Alive = function() return true end,
                    IsMuted = function() return muted end, GetVoiceVolumeScale = function() return scale end,
                    WorldSpaceCenter = function() return Vector(x, 0, 0) end,
                    GetPos = function() return Vector(x, 0, 0) end
                } --[[@as Player]]
                local listener = { IsValid = function() return true end, GetPos = function() return Vector() end }
                    --[[@as Player]]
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
                rawset(_G, "MODULE", { IsValid = function() return enabled end })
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
                local capture = stub(_G.hook, "Add").with(function(name, id, fn)
                    if name == "Think" then callbacks.tick = fn end
                    if name == "PW_EntityDisabled" then callbacks[id] = fn end
                end)
                stub(PW, "Setting").with(function(key) return key == "voice.mode" and mode or volume end)
                include("privatewar/modules/voice/shared.lua")
                include("privatewar/modules/voice/cl_init.lua")
                local voice = assert(rawget(PW, "Voice")) --[[@as PW.VoiceLib]]
                local started, ended = voice.BotStarted, voice.BotEnded
                voice.BotStarted = function(ply) starts = starts + 1 started(ply) end
                voice.BotEnded = function(ply) ends = ends + 1 ended(ply) end
                local rows = {} ---@type Player[]
                local function showing() return voice.Speakers(listener, rows) and rows[1] == speaker end
                rawset(_G, "MODULE", { IsValid = function() return true end })
                include("privatewar/modules/bots_chatter/cl_init.lua")
                capture:Restore()
                expect(_G.hook.Add == saved.add).to.beTrue()
                callbacks.pw_bot_voice()
                expect(callbacks.open == nil).to.beTrue()
                exists = true
                callbacks.pw_bot_voice()
                callbacks.open(nil)
                expect(showing()).to.beFalse()
                callbacks.pw_bot_voice()
                callbacks.open(stream)
                callbacks.tick()
                expect(gain).to.equal(0)
                expect(showing()).to.beFalse()
                expect(starts + ends).to.equal(0)
                x = 100
                callbacks.tick()
                callbacks.tick()
                expect(gain).to.equal(1)
                expect(showing()).to.beTrue()
                expect(starts).to.equal(1)
                muted = true
                callbacks.tick()
                callbacks.tick()
                expect(gain).to.equal(0)
                expect(showing()).to.beFalse()
                expect(ends).to.equal(1)
                muted = false
                callbacks.tick()
                expect(showing()).to.beTrue()
                scale = 0
                callbacks.tick()
                expect(showing()).to.beFalse()
                expect(gain).to.equal(0)
                scale = 1
                callbacks.tick()
                expect(plays).to.equal(1)
                active = false
                callbacks.tick()
                expect(showing()).to.beFalse()
                expect(starts).to.equal(3)
                expect(ends).to.equal(3)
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
                expect(showing()).to.beTrue()
                mode = "All Lobby"
                callbacks.tick()
                expect(showing()).to.beFalse()
                x, age = 5000, 0
                callbacks.pw_bot_voice()
                callbacks.open(stream)
                callbacks.tick()
                expect(showing()).to.beTrue()
                mode = "Proximity"
                callbacks.tick()
                expect(showing()).to.beFalse()
                x = 100
                callbacks.pw_bot_voice()
                local pending = callbacks.open
                mode = "All Lobby"
                pending(stream)
                expect(plays).to.equal(3)
                callbacks.pw_bot_voice()
                callbacks.open(stream)
                callbacks.tick()
                expect(showing()).to.beTrue()
                volume = 0
                callbacks.tick()
                expect(showing()).to.beFalse()
                volume = 1
                callbacks.pw_bot_voice()
                callbacks.open(stream)
                callbacks.tick()
                expect(showing()).to.beTrue()
                connected = false
                callbacks.tick()
                expect(showing()).to.beFalse()
                expect(starts).to.equal(ends)

                connected, mode = true, "Proximity"
                callbacks.pw_bot_voice()
                callbacks.open(stream)
                expect(showing()).to.beTrue()
                enabled = false
                callbacks["PW.Voice.Cleanup"]("modules", "voice")
                callbacks["PW.BotChatter.Audio"]("modules", "voice")
                callbacks.tick()
                expect(showing()).to.beFalse()
                expect(starts).to.equal(ends)
                enabled = true
                expect(showing()).to.beFalse()
                callbacks.tick()
                expect(showing()).to.beTrue() -- only after a fresh audible sample
                callbacks["PW.BotChatter.Audio"]("modules", "bots_chatter")
                expect(showing()).to.beFalse()
                expect(starts).to.equal(ends)
            end
        }
    }
}
