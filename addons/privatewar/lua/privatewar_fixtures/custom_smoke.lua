-- Real match phases with a case-local Custom selection, never changing the host's archived playlist.
---@class PW.TestCustomSmoke
local fixture = {}

local phaseValues = {
    pw_prematch_timeout = "0", pw_countdown = "0", pw_postmatch_time = "0.5", pw_vote_aftermatch = "lobby"
}

---@param state table<string, any>
function fixture.Install(state)
    local match, playlists = assert(PW.Match), assert(PW.Playlist)
    assert(match.GetPhase() == "LOBBY", "Custom smoke requires the lobby")
    local previous = PW._Playlist
    ---@type table<string, string>
    local saved = {}
    for name in pairs(phaseValues) do saved[name] = assert(GetConVar(name)):GetString() end
    state.stopSmoke = function()
        state.stopSmoke = nil
        if match.GetPhase() ~= "LOBBY" then
            local ok, reason = pcall(match.Abort, "Custom smoke cleanup")
            if not ok then ErrorNoHalt(tostring(reason) .. "\n") end
        end
        PW._Playlist = previous
        for name, value in pairs(saved) do assert(GetConVar(name)):SetString(value) end
    end
    local selected = ""
    PW._Playlist = playlists._NewStore({ luaEntries = function() return {} end, broadcast = function() end,
        getActive = function() return selected end, setActive = function(id) selected = id end })
    for name, value in pairs(phaseValues) do assert(GetConVar(name)):SetString(value) end
end

return fixture
