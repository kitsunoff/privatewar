PLAYLIST.Name = "MW Base Only"
PLAYLIST.Description = "TDM and FFA using only weapons registered for the MW Base adapter."
PLAYLIST.Modes = { tdm = 1, ffa = 1 }
PLAYLIST.Weapons = { bases = { "mwbase" } }
PLAYLIST._BorrowPresetLevels = true
function PLAYLIST:IsActive(now) return assert(PW.Playlist)._RotationWindow("mwbase_only", now) end
