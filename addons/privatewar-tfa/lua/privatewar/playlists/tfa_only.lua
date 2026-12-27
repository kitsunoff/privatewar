PLAYLIST.Name = "TFA Only"
PLAYLIST.Description = "TDM and FFA using only weapons registered for the TFA adapter."
PLAYLIST.Modes = { tdm = 1, ffa = 1 }
PLAYLIST.Weapons = { bases = { "tfa" } }
PLAYLIST._BorrowPresetLevels = true
function PLAYLIST:IsActive(now) return assert(PW.Playlist)._RotationWindow("tfa_only", now) end
