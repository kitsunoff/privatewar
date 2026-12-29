-- Server transition and client callbacks with explicit engine stand-ins; no native audio or Deck access.
---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "chatter dependency must load")
    return value
end

---@type PW.SettingStore?
local savedSettings
---@type any
local savedModule
---@type any
local savedPlayFile
---@type any
local savedStop
---@type any
local savedListener
---@type PW.VoiceLib?
local savedVoice
local clientLoaded = false

---@param human? boolean
---@return Player
local function bot(human)
    return {
        IsValid = function() return true end, IsPlayer = function() return true end,
        IsBot = function() return not human end, Alive = function() return true end,
        GetNW2Bool = function() return false end, GetObserverMode = function() return OBS_MODE_NONE end,
        GetPos = function() return Vector() end, WorldSpaceCenter = function() return Vector() end,
        IsMuted = function() return false end, GetVoiceVolumeScale = function() return 1 end,
        Nick = function() return "Bot" end, Say = function() end
    } --[[@as Player]]
end

-- GLuaTest injects stub into case environments, not into this file-level helper.
---@param stubber fun(tbl: table, key: string): any
---@return table<string, any>
local function client(stubber)
    clientLoaded = true
    ---@type {receivers: table<string, function>, callbacks: function[], speaker: Player, now: number, all: boolean}
    local world = { receivers = {}, callbacks = {}, speaker = bot(), now = 0, all = true }
    savedModule, savedPlayFile = rawget(_G, "MODULE"), rawget(sound, "PlayFile")
    savedStop = rawget(PW, "_StopBotChatter")
    savedListener = rawget(_G, "LocalPlayer")
    savedVoice = PW.Voice
    rawset(_G, "LocalPlayer", function() return bot(true) end)
    rawset(PW, "_StopBotChatter", nil)
    rawset(_G, "MODULE", { IsValid = function() return true end })
    rawset(sound, "PlayFile", function(_, _, callback) world.callbacks[#world.callbacks + 1] = callback end)
    stubber(net, "Receive").with(function(name, callback) world.receivers[name] = callback end)
    stubber(_G.hook, "Add").with(function() end)
    stubber(net, "ReadEntity").with(function() return world.speaker end)
    stubber(net, "ReadString").with(function() return "lambdaplayers/vo/idle/test.mp3" end)
    stubber(net, "ReadBool").with(function() return world.all end)
    stubber(net, "BytesLeft").with(function() return 0 end)
    stubber(file, "Exists").with(function() return true end)
    stubber(PW, "Setting").with(function() return 1 end)
    stubber(_G, "CurTime").with(function() return world.now end)
    PW.Voice = nil
    include("privatewar/modules/voice/shared.lua")
    include("privatewar/modules/voice/cl_init.lua")
    rawset(_G, "MODULE", { IsValid = function() return true end })
    include("privatewar/modules/bots_chatter/cl_init.lua")
    return world
end

---@return table<string, any>
local function channel()
    ---@type table<string, any>
    local counts = { stops = 0, plays = 0 }
    counts.IsValid = function() return true end
    counts.Stop = function() counts.stops = counts.stops + 1 end
    counts.Play = function() counts.plays = counts.plays + 1 end
    counts.GetState = function() return GMOD_CHANNEL_PLAYING or 1 end
    counts.SetPos, counts.SetVolume, counts.Set3DFadeDistance = function() end, function() end, function() end
    return counts
end

return {
    groupName = "PW bot chatter shutdown",
    afterEach = function()
        if savedSettings ~= nil then
            local module = must(must(PW.Registries.modules).Get("bots_chatter"))
            PW.Call(module, "PW_PhaseChange", "LOBBY")
            PW._Settings, savedSettings = savedSettings, nil
        end
        if clientLoaded then
            local cleanup = rawget(PW, "_StopBotChatter")
            if isfunction(cleanup) then cleanup() end
            rawset(sound, "PlayFile", savedPlayFile)
            rawset(_G, "MODULE", savedModule)
            rawset(PW, "_StopBotChatter", savedStop)
            rawset(_G, "LocalPlayer", savedListener)
            PW.Voice, savedVoice = savedVoice, nil
            savedPlayFile, savedModule, savedStop = nil, nil, nil
            clientLoaded = false
        end
    end,
    cases = {
        {
            name = "Chatter shutdown: Settings.Set false stops active playback before the next scheduled scan",
            func = function()
                local module = must(must(PW.Registries.modules).Get("bots_chatter"))
                local lib = must(PW.BotChatter)
                local now = CurTime()
                local messages, stops, joined, elapsed = 0, 0, 0, 0
                local stopsAtBroadcast = 0
                local current = ""
                local speaker, other = bot(), bot()
                ---@type table<Player, PW.ChatterState>
                local observed = {}
                ---@type table<string, string>
                local values = {}
                savedSettings = PW._Settings
                PW._Settings = PW.Settings._NewStore({ convars = {
                    read = function(name) return values[name] end,
                    write = function(name, value) values[name] = value return true end,
                    create = function() end
                } })
                stub(module, "IsValid").with(function() return true end)
                stub(must(PW.Match), "GetPhase").with(function() return "LIVE" end)
                stub(must(PW.Bot), "Get").with(function() return {} end)
                stub(player, "GetBots").with(function() return {} end)
                local near, far = bot(true), bot(true)
                local distance = 2000
                far.GetPos = function() return Vector(distance, 0, 0) end
                stub(player, "GetHumans").with(function() return { near, far } end)
                stub(PW, "IsEnemy").with(function() return true end)
                stub(lib, "_Line").with(function() return "lambdaplayers/vo/kill/test.mp3" end)
                stub(file, "Exists").with(function() return true end)
                stub(_G, "CurTime").with(function() return now end)
                stub(net, "Start").with(function(name) current = name end)
                stub(net, "WriteBool").with(function(all)
                    if current == "pw_bot_voice_stop" then assert(all, "shutdown must stop every stream") end
                end)
                stub(net, "WriteEntity").with(function() end)
                stub(net, "WriteString").with(function() end)
                stub(net, "WriteFloat").with(function(value) elapsed = value end)
                stub(net, "Send").with(function(targets)
                    if elapsed > 0 then
                        assert(#targets == 1 and targets[1] == far and math.abs(elapsed - 0.25) < 0.01)
                        joined = joined + 1
                        return
                    end
                    assert(current == "pw_bot_voice" and #targets == 1 and targets[1] == near)
                    assert(messages == 0, "All Lobby must reach every listener")
                    messages = messages + 1
                end)
                stub(net, "Broadcast").with(function()
                    if current == "pw_bot_voice_stop" then stops = stops + 1
                    elseif current == "pw_bot_voice" then
                        assert(messages == 1, "Proximity must not broadcast")
                        stopsAtBroadcast = stops
                        messages = messages + 1
                    end
                end)
                ---@param states table<any, PW.ChatterState>
                ---@param ply any
                local function identity(states, ply)
                    states[ply] = states[ply] or { next = 0, speaking = 0, seen = true }
                    observed[ply] = states[ply]
                    return states[ply]
                end
                stub(lib, "_Identity").with(identity)
                module:PW_PhaseChange("LOBBY")
                expect(PW.Settings.Set("bots_chatter.enabled", true)).to.beTrue()
                expect(PW.Settings.Set("bots_chatter.chat", false)).to.beTrue()
                local hooks = must(rawget(module, "_EngineHooks")) --[[@as table<string, function>]]
                local think = hooks.Think
                think(module)
                module:PW_PlayerKilled(bot(true), speaker)
                expect(messages).to.equal(1)
                local first = must(observed[speaker])
                expect(first.speaking > now).to.beTrue()
                distance = 100
                now = now + 0.25
                think(module)
                expect(joined).to.equal(1)
                now = now + 0.25
                think(module)
                expect(joined).to.equal(1)
                stops = 0
                expect(PW.Settings.Set("bots_chatter.enabled", false)).to.beTrue()
                now = now + 0.01
                think(module)
                expect(stops).to.equal(1)
                expect(first.speaking).to.equal(0)
                expect(first.seen).to.beFalse()
                think(module)
                module:PW_PlayerKilled(bot(true), speaker)
                expect(stops).to.equal(1)
                expect(messages).to.equal(1)
                expect(PW.Settings.Set("bots_chatter.enabled", true)).to.beTrue()
                expect(PW.Settings.Set("voice.mode", "All Lobby")).to.beTrue()
                module:PW_PlayerKilled(bot(true), bot())
                expect(messages).to.equal(1) -- disabling the service did not bypass its global cooldown
                now = now + 60
                module:PW_PlayerKilled(bot(true), speaker)
                expect(messages).to.equal(2)
                expect(PW.Settings.Set("bots_chatter.enabled", false)).to.beTrue()
                think(module)
                expect(stops).to.equal(2)
                expect(first.speaking).to.equal(0)
                expect(joined).to.equal(1)

                -- No intervening Think: the second kill must not overwrite the mode of the first lease.
                messages, stops, distance = 0, 0, 2000
                expect(PW.Settings.Set("bots_chatter.enabled", true)).to.beTrue()
                expect(PW.Settings.Set("voice.mode", "Proximity")).to.beTrue()
                now = now + 60
                module:PW_PlayerKilled(bot(true), speaker)
                expect(messages).to.equal(1)
                expect(first.speaking > now).to.beTrue()
                now, distance = now + 4, 100
                expect(PW.Settings.Set("voice.mode", "All Lobby")).to.beTrue()
                module:PW_PlayerKilled(bot(true), other)
                expect(messages).to.equal(2)
                expect(stopsAtBroadcast).to.equal(1)
                expect(first.speaking).to.equal(0)
                think(module)
                expect(joined).to.equal(1)
                expect(stops).to.equal(1)
                expect(must(observed[other]).speaking > now).to.beTrue()
                expect(PW.Settings.Set("voice.mode", "Proximity")).to.beTrue()
                think(module)
                expect(stops).to.equal(2)
                expect(must(observed[other]).speaking).to.equal(0)
                -- Retiring a mode must not buy a new global slot or reset an individual cooldown.
                now = now + 1
                module:PW_PlayerKilled(bot(true), bot())
                expect(messages).to.equal(2)
                now = now + 3
                module:PW_PlayerKilled(bot(true), speaker)
                expect(messages).to.equal(2)
            end
        },
        {
            name = "Chatter shutdown: stop-all closes playing audio and invalidates pending open callbacks",
            func = function()
                local world = client(stub)
                world.receivers.pw_bot_voice()
                local playing = channel()
                world.callbacks[1](playing)
                expect(playing.plays).to.equal(1)
                world.speaker = bot()
                world.receivers.pw_bot_voice()
                world.receivers.pw_bot_voice_stop()
                expect(playing.stops).to.equal(1)
                local pending = channel()
                world.callbacks[2](pending)
                expect(pending.stops).to.equal(1)
                expect(pending.plays).to.equal(0)
            end
        },
        {
            name = "Chatter shutdown: per-player stop invalidates its pending callback without stopping another bot",
            func = function()
                local world = client(stub)
                local first = world.speaker
                world.receivers.pw_bot_voice()
                world.speaker = bot()
                world.receivers.pw_bot_voice()
                local other = channel()
                world.callbacks[2](other)
                world.speaker, world.all = first, false
                world.receivers.pw_bot_voice_stop()
                local pending = channel()
                world.callbacks[1](pending)
                expect(pending.plays).to.equal(0)
                expect(pending.stops).to.equal(1)
                expect(other.plays).to.equal(1)
                expect(other.stops).to.equal(0)
            end
        },
        {
            name = "Chatter shutdown: reload closes old channels and cancels old pending callbacks",
            func = function()
                local world = client(stub)
                world.receivers.pw_bot_voice()
                local playing = channel()
                world.callbacks[1](playing)
                world.speaker = bot()
                world.receivers.pw_bot_voice()
                include("privatewar/modules/bots_chatter/cl_init.lua")
                expect(playing.stops).to.equal(1)
                local pending = channel()
                world.callbacks[2](pending)
                expect(pending.plays).to.equal(0)
                expect(pending.stops).to.equal(1)
            end
        },
        {
            name = "Chatter shutdown: stale callback after stop cannot restore or remove a newer stream",
            func = function()
                local world = client(stub)
                world.receivers.pw_bot_voice()
                world.receivers.pw_bot_voice_stop()
                world.receivers.pw_bot_voice()
                local old, newer = channel(), channel()
                world.callbacks[1](old)
                world.callbacks[2](newer)
                expect(old.plays).to.equal(0)
                expect(old.stops).to.equal(1)
                expect(newer.plays).to.equal(1)
                world.receivers.pw_bot_voice_stop()
                expect(newer.stops).to.equal(1)
            end
        }
    }
}
