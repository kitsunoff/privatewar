PLAYLIST.Name = "MW Base Only"
PLAYLIST.Description = "TDM and FFA using only weapons registered for the MW Base adapter."
PLAYLIST.Modes = { tdm = 1, ffa = 1 }
PLAYLIST.Weapons = { bases = { "mwbase" } }
PLAYLIST._BorrowPresetLevels = true

-- Wednesday and Thursday UTC. The Unix epoch was a Thursday.
---@param now number
---@return boolean, number
function PLAYLIST:IsActive(now)
    local day = 86400
    local wednesday = now - (now + day) % (7 * day)
    local active = now < wednesday + 2 * day
    return active, wednesday + (active and 2 or 7) * day
end
