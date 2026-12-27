-- Run once at PW_WeaponsLoaded, not per bot. Use the adapter's current list rather than the merged
-- registry: curation can override a category or add classes that the base itself did not list.
local holds = { ar2 = "ar", smg = "smg", pistol = "pistol", revolver = "pistol", shotgun = "shotgun" }
local payloads = { rpg_round = true, grenade = true, smg1_grenade = true, slam = true, xbowbolt = true }

-- Freeze a source variation deterministically on both realms; never borrow another weapon's audio.
---@param value any
---@return string?
local function soundOf(value)
    if isstring(value) and value ~= "" then return value end
    if istable(value) then
        for _, variant in ipairs(value --[[@as any[] ]]) do
            if isstring(variant) and variant ~= "" then return variant end
        end
    end
    return nil
end

---@param info PW.WeaponInfo
---@param profile PW.PotatoReader
---@param lookup PW.PotatoLookup
---@return PW.PotatoProfile?
local function read(info, profile, lookup)
    local s = lookup(info.class)
    if s == nil or not istable(s) or s.Spawnable ~= true or s.AdminOnly then return nil end
    local category = info.category
    if category == nil then category = holds[s.HoldType] end
    local defaults = PW.Potato._Category(category)
    if defaults == nil then return nil end
    return profile(info.class, s, defaults, soundOf)
end

---@param adapter PW.Adapter
---@param profile PW.PotatoReader
---@param lookup? PW.PotatoLookup
---@return PW.PotatoProfile[]
local function profiles(adapter, profile, lookup)
    lookup = lookup or weapons.GetStored --[[@as PW.PotatoLookup]]
    ---@type PW.PotatoProfile[], table<string, boolean>
    local rows, seen = {}, {}
    for _, info in ipairs(adapter:ListWeapons()) do
        if not istable(info) or info.kind ~= "gun" or not isstring(info.class) or seen[info.class] then continue end
        -- A pack's inherited table may throw on lookup. Do not disable an entire adapter for one gun.
        local ok, row = pcall(read, info, profile, lookup)
        if not ok or row == nil or not PW.Potato._ValidProfile(row) or payloads[string.lower(row.ammo)] then
            continue
        end
        seen[info.class] = true
        rows[#rows + 1] = row
    end
    return rows
end

return profiles
