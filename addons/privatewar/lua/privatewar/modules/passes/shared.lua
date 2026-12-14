MODULE.Name = "Battle passes"
local module = MODULE
local lib = (rawget(PW, "Passes") or {}) --[[@as PW.PassesLib]]
PW.Passes = lib
if SERVER then
    AddCSLuaFile("privatewar/modules/passes/sh_pass.lua")
    AddCSLuaFile("privatewar/modules/passes/sh_storage.lua")
    AddCSLuaFile("privatewar/modules/passes/sh_wire.lua")
end
include("privatewar/modules/passes/sh_pass.lua")
include("privatewar/modules/passes/sh_storage.lua")
include("privatewar/modules/passes/sh_wire.lua")

---@type table<PW.Entity, PW.Pass|false>
local compiled = setmetatable({}, { __mode = "k" })

---@param kind string
---@return boolean
local function rewardKind(kind)
    if kind == "attachments" or kind == "camos" or kind == "camo" then return true end
    return kind ~= "bundles" and kind ~= "classes" and PW.Registries[kind] ~= nil
end

---@param entity PW.Entity
---@return PW.Pass?
local function definition(entity)
    local found = compiled[entity]
    if found ~= nil then return found or nil end
    local pass, reason = lib._Compile(entity.ClassName, entity, rewardKind)
    compiled[entity] = pass or false
    if pass == nil then print("[PW] pass " .. entity.ClassName .. " rejected: " .. (reason or "invalid")) end
    return pass
end

function lib.Definitions()
    local registry = PW.Registries.passes
    ---@type PW.Pass[]
    local list = {}
    if not module:IsValid() or registry == nil then return list end
    for _, entity in ipairs(registry.GetEnabledList()) do
        local pass = definition(entity)
        if pass ~= nil then list[#list + 1] = pass end
    end
    table.sort(list, function(a, b)
        return a.order == b.order and a.id < b.id or a.order < b.order
    end)
    local limit = lib.MaxInstalledPasses
    if #list > limit then
        -- The built-in Vanilla Pass must not displace a pack that would otherwise make the cut.
        for i = 1, limit do
            if list[i].id == "vanilla" then
                table.remove(list, i)
                break
            end
        end
    end
    for i = #list, limit + 1, -1 do list[i] = nil end
    return list
end

function lib.GetDefinition(id)
    for _, pass in ipairs(lib.Definitions()) do if pass.id == id then return pass end end
    return nil
end

function lib.IsOwned(ply, pass)
    local economy, unlocks = PW.Economy, PW.Unlocks
    if pass.price == 0 or economy == nil or not economy._Active() then return true end
    return unlocks ~= nil and unlocks.IsEntitled(ply, "passes", pass.id)
end
