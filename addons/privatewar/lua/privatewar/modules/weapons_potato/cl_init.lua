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

function lib._Report()
    local count = table.Count(lib.active)
    if count < 1 or count > 32 then return end
    net.Start("pw_potato_ready")
    for _, row in pairs(lib.active) do net.WriteUInt(assert(tonumber(row.token)), 32) end
    net.SendToServer()
end
