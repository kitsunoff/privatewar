PLAYLIST.Name = "ARC9 Only"
PLAYLIST.Description = "TDM and FFA using only weapons registered for the ARC9 adapter."
PLAYLIST.Modes = { tdm = 1, ffa = 1 }
PLAYLIST.Weapons = { bases = { "arc9" } }
PLAYLIST._BorrowPresetLevels = true

-- Friday through Sunday UTC. The Unix epoch was a Thursday.
---@param now number
---@return boolean, number
function PLAYLIST:IsActive(now)
    local day = 86400
    local friday = now - (now - day) % (7 * day)
    local active = now < friday + 3 * day
    return active, friday + (active and 3 or 7) * day
end
