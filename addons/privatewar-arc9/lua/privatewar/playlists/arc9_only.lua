PLAYLIST.Name = "ARC9 Only"
PLAYLIST.Description = "TDM and FFA using only weapons registered for the ARC9 adapter."
PLAYLIST.Modes = { tdm = 1, ffa = 1 }
PLAYLIST.Weapons = { bases = { "arc9" } }
PLAYLIST._BorrowPresetLevels = true
function PLAYLIST:IsActive(now) return assert(PW.Playlist)._RotationWindow("arc9_only", now) end
