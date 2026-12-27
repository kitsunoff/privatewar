local lib = assert(PW.Voice)
PW.HookFor(MODULE, "PlayerCanHearPlayersVoice", function(_, listener, speaker)
    local all = lib.All()
    return lib.InRange(listener, speaker, all), not all
end)
