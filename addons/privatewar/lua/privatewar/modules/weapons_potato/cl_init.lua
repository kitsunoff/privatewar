local lib = PW.Potato

-- Some packs do not pre-register a kill icon. Route only our own runtime IDs to the stock death notice
-- with the original class, so late icon registration and GMod's fallback match an ordinary native kill.
PW.HookFor(MODULE, "AddDeathNotice", function(_, attacker, teamA, inflictor, victim, teamV, flags)
    local source = lib._NoticeSource(lib.sources, inflictor)
    if source == nil or killicon.Exists(inflictor) then return end
    local gm = gmod.GetGamemode() --[[@as table<string, any>]]
    if not isfunction(gm.AddDeathNotice) then return end
    gm:AddDeathNotice(attacker, teamA, source, victim, teamV, flags)
    return true
end)

local reportTimer = "PW.Potato.Report"
function lib._Report()
    local delay = lib._ReportDelay(lib.catalogReady, lib.lastReport, RealTime())
    if delay == nil then return end
    if delay > 0 then
        -- Read the latest catalogue when the timer fires, not the one at request time.
        timer.Create(reportTimer, delay, 1, lib._Report)
        return
    end
    timer.Remove(reportTimer)
    lib.lastReport = RealTime()
    local tokens = lib._Tokens(lib.active)
    net.Start("pw_potato_ready")
    net.WriteUInt(#tokens, 16)
    for _, token in ipairs(tokens) do net.WriteUInt(token, 32) end
    net.SendToServer()
end

net.Receive("pw_potato_ready", function() lib._Report() end)
