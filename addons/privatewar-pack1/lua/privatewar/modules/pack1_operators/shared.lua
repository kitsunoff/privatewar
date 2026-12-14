MODULE.Name = "Crossfire operator dependencies"

local terror = "models/sirgibs/ragdolls/css/terror_"
local paths = {
    pack1_operator_arctic = terror .. "arctic_player.mdl",
    pack1_operator_guerilla = terror .. "guerilla_player.mdl",
    pack1_operator_leet = terror .. "leet_player.mdl",
    pack1_operator_phoenix = terror .. "phoenix_player.mdl",
    pack1_operator_seb = "models/css_seb_swat/css_seb.mdl",
    pack1_operator_swat = "models/css_seb_swat/css_swat.mdl"
}

-- Checked at registration, when mounted content is already visible. Do not register player_manager aliases.
---@param kind string
---@param id string
---@param definition table<string, any>
hook.Add("PW_PreRegister", "PW.Crossfire.Models", function(kind, id, definition)
    local path = kind == "models" and paths[id] or nil
    if path == nil then return end
    if definition.Model ~= path or not file.Exists(path, "GAME")
        or (SERVER and not util.IsValidModel(path)) then return false end
end)

-- Reserve exactly these bodies even when one definition fails registration or a host disables it.
---@param reserved table<string, boolean>
hook.Add("_PW_ReserveOperatorPaths", "PW.Crossfire.Models", function(reserved)
    for _, path in pairs(paths) do reserved[path] = true end
end)
