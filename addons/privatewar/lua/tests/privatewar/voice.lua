-- Exercise the same routing decision at the server hook and client speaker filter.
---@param x number
---@return Player
local function actor(x)
    return {
        IsValid = function() return true end,
        GetPos = function() return Vector(x, 0, 0) end,
        IsMuted = function() return false end,
        GetVoiceVolumeScale = function() return 1 end
    } --[[@as Player]]
end

return {
    groupName = "PW voice routing",
    cases = {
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
