local lib = assert(PW.Voice)

-- The engine already plays received human voice. Suppress the base gamemode's duplicate name panel.
PW.HookFor(MODULE, "PlayerStartVoice", function(_, ply)
    if IsValid(ply) and not ply:IsBot() and ply ~= LocalPlayer() then lib.Playing[ply] = true end
    return true
end)

PW.HookFor(MODULE, "PlayerEndVoice", function(_, ply)
    lib.Playing[ply] = nil
end)

PW.HookFor(MODULE, "EntityRemoved", function(_, ent)
    lib.Playing[ent] = nil
end)
