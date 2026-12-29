local lib = assert(PW.Voice)
---@type table<Player, boolean>
local playing = {}

function lib.BotStarted(ply)
    if lib.Enabled() and IsValid(ply) and ply:IsBot() then playing[ply] = true end
end

function lib.BotEnded(ply)
    playing[ply] = nil
end

function lib.Speakers(listener, rows)
    if next(playing) == nil or not lib.Enabled() then
        for i = 1, #rows do rows[i] = nil end
        return false
    end
    lib.Collect(listener, playing, lib.All(), rows)
    return #rows > 0
end

-- The base gamemode owns this utterance unless our replacement is actually running.
PW.HookFor(MODULE, "PlayerStartVoice", function(_, ply)
    if not lib.Enabled() or not IsValid(ply) or ply:IsBot() or ply == LocalPlayer() then return end
    local element = PW.Hud and PW.Hud.Get("voice")
    if element == nil or not IsValid(element) or not PW.Call(element, "ReplacesVoice") then return end
    playing[ply] = true
    return true
end)

PW.HookFor(MODULE, "PlayerEndVoice", function(_, ply)
    playing[ply] = nil
end)

PW.HookFor(MODULE, "EntityRemoved", function(_, ent)
    playing[ent] = nil
end)

-- Disable unsubscribes the owner before notifying; re-enable only resubscribes it.
hook.Add("PW_EntityDisabled", "PW.Voice.Cleanup", function(kind, id)
    if kind == "modules" and id == "voice" then playing = {} end
end)
