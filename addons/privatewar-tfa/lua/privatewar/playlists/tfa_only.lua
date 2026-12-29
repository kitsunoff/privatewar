PLAYLIST.Name = "TFA Only"
PLAYLIST.Description = "TDM and FFA using only weapons registered for the TFA adapter."
PLAYLIST.Modes = { tdm = 1, ffa = 1 }
PLAYLIST.Weapons = { bases = { "tfa" } }
PLAYLIST._BorrowPresetLevels = true

-- Monday and Tuesday UTC. The Unix epoch was a Thursday.
---@param now number
---@return boolean, number
function PLAYLIST:IsActive(now)
    local day = 86400
    local monday = now - (now + 3 * day) % (7 * day)
    local active = now < monday + 2 * day
    return active, monday + (active and 2 or 7) * day
end
