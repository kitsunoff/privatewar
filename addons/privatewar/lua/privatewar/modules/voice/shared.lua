MODULE.Name = "Voice chat"
MODULE.Settings = {
    mode = { scope = "server", type = "enum", default = "Proximity", options = { "Proximity", "All Lobby" },
        label = "Voice chat", description = "Hear nearby speakers or everyone, including opponents and bots." }
}

local definition = MODULE
local lib = (PW.Voice or {}) --[[@as PW.VoiceLib]]
PW.Voice = lib
lib.Range = 1800

function lib.Enabled()
    return IsValid(definition)
end

function lib.All()
    return lib.Enabled() and PW.Setting("voice.mode") == "All Lobby"
end

function lib.InRange(listener, speaker, all)
    return IsValid(listener) and IsValid(speaker) and (all
        or listener:GetPos():DistToSqr(speaker:GetPos()) <= lib.Range * lib.Range)
end

function lib.Audible(listener, speaker, all)
    return lib.InRange(listener, speaker, all) and not speaker:IsMuted() and speaker:GetVoiceVolumeScale() > 0
end

function lib.Collect(listener, playing, all, rows)
    local n = 0
    for ply in pairs(playing) do
        if not IsValid(ply) then
            playing[ply] = nil
        elseif lib.Audible(listener, ply, all) then
            n = n + 1
            rows[n] = ply
        end
    end
    for i = n + 1, #rows do rows[i] = nil end
end
