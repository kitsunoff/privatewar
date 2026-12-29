-- Publish alongside the phase so late joiners receive the same HUD restrictions as existing players.
local lib = assert(PW.HUD)

---@param phase PW.PhaseName
function MODULE:PW_PhaseChange(phase)
    SetGlobal2Int("pw_hud_mask", lib._MatchMask(phase, PW.Setting))
end
