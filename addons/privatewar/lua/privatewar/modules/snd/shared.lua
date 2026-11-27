-- Search and Destroy: pure authoritative rules; engine and bounded replication are separate wrappers.
MODULE.Name = "Search and Destroy"
local lib = (rawget(PW, "SND") or {}) --[[@as PW.SNDLib]]
PW.SND = lib

function lib.Inside(site, pos)
    local delta = pos - site.pos
    return delta.x * delta.x + delta.y * delta.y <= site.radius * site.radius
        and delta.z >= -site.below and delta.z <= site.above
end

---@param value any
---@return boolean
local function finite(value)
    return isnumber(value) and value == value and math.abs(value) < math.huge
end

---@param value any
---@return boolean
local function vector(value)
    return isvector(value) and finite(value.x) and finite(value.y) and finite(value.z)
end

---@param site table<string, any>
---@return boolean
local function validSite(site)
    return isstring(site.id) and #site.id > 0 and #site.id <= 32 and vector(site.pos) and vector(site.approach)
        and finite(site.radius) and site.radius > 0 and finite(site.above) and site.above >= 0
        and finite(site.below) and site.below >= 0 and lib.Inside(site --[[@as PW.SNDSite]], site.approach)
end

---@param value any
---@param size? integer
---@return boolean
local function dense(value, size)
    if not istable(value) then return false end
    ---@cast value table<any, any>
    local length, count = #value, 0
    if length < 1 or length > 64 or (size ~= nil and length ~= size) then return false end
    for key in pairs(value) do
        if not isnumber(key) or key < 1 or key > length or key ~= math.floor(key) then return false end
        count = count + 1
    end
    return count == length
end

function lib.Validate(data)
    ---@cast data table<string, any>
    if not istable(data) or not dense(data.sites, 2) or not vector(data.bomb)
        or not istable(data.spawns) then return false, "S&D needs two sites, a bomb point and side spawns" end
    for side in pairs(data.spawns --[[@as table<any, any>]]) do
        if side ~= 1 and side ~= 2 then return false, "S&D spawns must use side 1 or 2 only" end
    end
    ---@type table<string, boolean>
    local ids = {}
    for _, site in ipairs(data.sites --[[@as table<string, any>[] ]]) do
        if not istable(site) or not validSite(site) or ids[site.id] then return false, "Invalid S&D site" end
        ids[site.id] = true
    end
    for side = 1, 2 do
        local spawns = data.spawns[side] --[[@as table<string, any>[]?]]
        if not dense(spawns) then return false, "Missing or sparse S&D side spawns" end
        for _, spawn in ipairs(assert(spawns)) do
            if not istable(spawn) or not vector(spawn.pos) or not finite(spawn.yaw) then
                return false, "Invalid S&D spawn"
            end
        end
    end
    return true
end

function lib.PickAttackSite(sites, random)
    local count = #sites
    if count < 1 then return nil end
    local index = math.floor(tonumber(random(count)) or 1)
    return sites[math.Clamp(index, 1, count)].id
end

---@param sites PW.SNDSite[]
---@param id string?
---@return string?
local function knownSite(sites, id)
    for _, site in ipairs(sites) do if site.id == id then return id end end
    return sites[1] ~= nil and sites[1].id or nil
end

function lib.NewRound(map, actors, now, generation, carrierId, attackSite)
    ---@type PW.SNDState
    local state = { generation = generation, deadline = now + 120, map = map, roster = {}, phase = "dropped",
        pos = map.bomb, fuse = 0, attackSite = knownSite(map.sites, attackSite) }
    for _, actor in ipairs(actors) do
        state.roster[actor.id] = { userId = actor.userId, team = actor.team, alive = true,
            connected = true, spawned = false }
        if actor.team == 1 and (state.carrier == nil or actor.id == carrierId) then state.carrier = actor.id end
    end
    if state.carrier ~= nil then state.phase = "carried" end
    state.siteCarrier = state.carrier
    return state
end

function lib.RefreshAttackSite(state, random)
    if state.phase ~= "carried" or state.carrier == nil or state.carrier == state.siteCarrier then return false end
    state.siteCarrier = state.carrier
    state.attackSite = knownSite(state.map.sites, lib.PickAttackSite(state.map.sites, random))
    return true
end

function lib.Admit(state, id, userId)
    local member = state.roster[id]
    if member == nil or member.userId ~= userId or member.spawned or not member.connected
        or not member.alive then return false end
    member.spawned = true
    return true
end

function lib.Death(state, id, userId, pos, now)
    local member = state.roster[id]
    if member == nil or member.userId ~= userId or not member.alive then return false end
    member.alive = false
    if state.interaction ~= nil and state.interaction.id == id then state.interaction = nil end
    if state.carrier ~= id or state.phase ~= "carried" then return false end
    if now >= state.deadline then return false end
    state.phase, state.carrier = "dropped", nil
    state.pos = vector(pos) and pos or state.map.bomb
    return true
end

function lib.Disconnect(state, id, userId, pos, now)
    local dropped = lib.Death(state, id, userId, pos, now)
    local member = state.roster[id]
    if member ~= nil and member.userId == userId then member.connected = false end
    return dropped
end

if SERVER then AddCSLuaFile("privatewar/modules/snd/sh_round.lua") end
include("privatewar/modules/snd/sh_round.lua")
if SERVER then AddCSLuaFile("privatewar/modules/snd/sh_objectives.lua") end
include("privatewar/modules/snd/sh_objectives.lua")
if SERVER then AddCSLuaFile("privatewar/modules/snd/sh_autodetect.lua") end
include("privatewar/modules/snd/sh_autodetect.lua")
if SERVER then AddCSLuaFile("privatewar/modules/snd/sh_wire.lua") end
include("privatewar/modules/snd/sh_wire.lua")

-- Test-only native transport fixture. This path is excluded from published addons.
if SERVER and file.Exists("tests/privatewar/snd_wire_native.lua", "LUA") then
    -- Pool before clients connect, not in GLuaTest's beforeAll after the host has already loaded.
    util.AddNetworkString("pw_test_snd_wire_echo")
    util.AddNetworkString("pw_test_snd_wire_reply")
    AddCSLuaFile("tests/privatewar/snd_wire_native.lua")
end
