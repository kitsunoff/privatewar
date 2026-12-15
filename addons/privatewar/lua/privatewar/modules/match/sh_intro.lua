local lib = assert(PW.MatchIntro)

function lib._Window(phase, seq, introSeq, phaseEnd, deadline)
    if phase == "PREMATCH" and seq == introSeq and deadline >= 0 and deadline == phaseEnd then return deadline end
    return nil
end

function lib._Saturation(now, startsAt, endsAt)
    local span = math.Clamp(endsAt - startsAt, 0, 1)
    if span <= 0 then return 1 end
    local t = math.Clamp(1 - (endsAt - now) / span, 0, 1)
    return t * t * (3 - 2 * t)
end

function lib._MapName(bsp, display)
    if display ~= nil and display ~= "" and display ~= bsp then return display end
    local pretty = string.gsub(bsp, "[_%-]+", " ")
    return (string.gsub(pretty, "%a[%w]*", function(word) return string.upper(string.sub(word, 1, 1))
        .. string.sub(word, 2) end))
end
