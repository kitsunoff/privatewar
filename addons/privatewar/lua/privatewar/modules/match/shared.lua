-- Match-scoped intro settings own the match.* namespace.
MODULE.Name = "Match intro"
MODULE.Settings = {
    introfreeze = { scope = "match", type = "int", default = 5, min = 0, max = 30,
        label = "PREMATCH intro (s, 0 = off)" },
    roundfreeze = { scope = "match", type = "int", default = 3, min = 0, max = 30,
        label = "Legacy round freeze (unused)" }
}

local lib = (rawget(PW, "MatchIntro") or { _End = -1 }) --[[@as PW.MatchIntroLib]]
PW.MatchIntro = lib
lib.StartKey, lib.EndKey, lib.SeqKey = "pw_freeze_start", "pw_freeze_end", "pw_freeze_seq"
lib.RoundKey = "pw_freeze_round"
lib.ModeKey, lib.BadgeKey = "pw_intro_mode", "pw_intro_badge"
lib.FFAKey = "pw_intro_ffa"

if SERVER then AddCSLuaFile("privatewar/modules/match/sh_intro.lua") end
include("privatewar/modules/match/sh_intro.lua")

-- Kept for add-ons using the previously documented LIVE clock helpers.
function lib.HudNow(now) return now end
function lib.PlayAt(_, now) return now end

function lib.Window()
    if SERVER then
        local store = PW._Match
        return lib._Window(store.phase, store.seq, lib._Sequence, store.endsAt, lib._End)
    end
    local phase = PW.Phase.GetPhase()
    if phase ~= "PREMATCH" or not IsValid(PW.Modules.Get("match")) then return nil end
    return lib._Window(phase, PW.Phase._GetSeq(), GetGlobal2Int(lib.SeqKey, -1),
        PW.Phase.GetEnd(), GetGlobal2Float(lib.EndKey, -1))
end

function lib.Freezes(_) return lib.Window() ~= nil end

function lib._ClearCommand(cmd)
    cmd:ClearMovement()
    cmd:ClearButtons()
end

PW.HookFor(MODULE, "StartCommand", function(_, ply, cmd)
    if lib.Freezes(ply) then lib._ClearCommand(cmd) end
    if SERVER and lib._LockedActor(ply) then cmd:SetImpulse(0) end
end)

-- Also clear residual momentum without changing observer target, FL_FROZEN or view angles.
PW.HookFor(MODULE, "SetupMove", function(_, ply, move)
    if not lib.Freezes(ply) then return end
    move:SetButtons(0)
    move:SetForwardSpeed(0)
    move:SetSideSpeed(0)
    move:SetUpSpeed(0)
    move:SetVelocity(vector_origin)
end)
