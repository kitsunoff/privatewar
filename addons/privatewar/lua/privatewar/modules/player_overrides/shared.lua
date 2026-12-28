-- Temporary role stats; ordinary player initialization remains owned by the base spawn path.
MODULE.Name = "Player overrides"
MODULE.Settings = {
    maxhealth = { scope = "match", weaponPlaylist = true, type = "int", default = 0, min = 0, max = 1000,
        label = "Spawn and maximum health", description = "0 keeps the mode's health rules." },
    speedscale = { scope = "match", weaponPlaylist = true, type = "float", default = 1, min = 0.1, max = 3,
        label = "Walk and run speed multiplier" }
}
local lib = (rawget(PW, "PlayerOverrides") or {}) --[[@as PW.PlayerOverridesLib]]
PW.PlayerOverrides = lib

function lib._SpeedFactor(sources)
    if sources == nil then return 1 end
    local ids = table.GetKeys(sources) --[[@as string[] ]]
    table.sort(ids)
    local product = 1
    for _, id in ipairs(ids) do
        local value = sources[id]
        if isnumber(value) and value > 0 and value < math.huge then
            local factor = value --[[@as number]]
            product = product * factor
        end
    end
    return product
end
