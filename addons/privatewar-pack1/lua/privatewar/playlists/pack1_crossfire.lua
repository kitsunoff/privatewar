PLAYLIST.Name = "Crossfire Patrol"
PLAYLIST.Description = "Team Deathmatch and Kill Confirmed on audited Crossfire maps."
PLAYLIST.Modes = { tdm = 2, kc = 1 }
PLAYLIST.Settings = { ["bots.fill"] = 8 }
if not SERVER then return end

-- Verified BSP names from the six Workshop originals, not a claim of usable map geometry.
local candidates = { "dm_deconstruct", "gm_hl_killhouse_v3", "tdm_postbellum", "de_crookcounty" }

---@param value any
---@return boolean
local function finite(value) return type(value) == "number" and math.abs(value) < math.huge end

---@param spawns PW.MapSpawn[]?
---@return boolean
local function validTeam(spawns)
    if spawns == nil or not istable(spawns) or #spawns < 1 or #spawns > 64 then return false end
    for i = 1, #spawns do
        local point = spawns[i]
        if not istable(point) or not isvector(point.pos) or not finite(point.yaw)
            or not finite(point.pos.x) or not finite(point.pos.y) or not finite(point.pos.z) then return false end
    end
    return true
end

---@param map string
---@return string?
local function rejection(map)
    if not file.Exists("maps/" .. map .. ".bsp", "GAME") then return map .. " is not mounted" end
    local entry = PW.Map ~= nil and PW.Map.Get(map) or nil
    if entry == nil or entry.Pack1Audited ~= true then return map .. " has no audited spawn layout" end
    local spawns = entry.Spawns
    if spawns == nil or not istable(spawns) or not validTeam(spawns[1]) or not validTeam(spawns[2]) then
        return map .. " has invalid team spawns"
    end
    if not file.Exists("maps/" .. map .. ".nav", "GAME") then return map .. " has no mounted navmesh" end
end

function PLAYLIST:Maps()
    ---@type string[], string[]
    local maps, rejected = {}, {}
    for _, map in ipairs(candidates) do
        local reason = rejection(map)
        if reason == nil then maps[#maps + 1] = map else rejected[#rejected + 1] = reason end
    end
    -- A nil Maps field would mean all compatible maps. Reject once at startup instead.
    if #maps == 0 then error("Crossfire Patrol unavailable: " .. table.concat(rejected, "; ")) end
    self._PackReadyMaps = maps
    return maps
end

function PLAYLIST:IsActive()
    local maps = self._PackReadyMaps --[[@as string[]?]]
    -- A false schedule result can retain the selected playlist for one more start. Reject invalid content instead.
    if maps == nil or #maps == 0 then error("Crossfire Patrol unavailable: no audited map pool") end
    for _, map in ipairs(maps) do
        local reason = rejection(map)
        if reason ~= nil then error("Crossfire Patrol unavailable: " .. reason) end
    end
    return true
end
