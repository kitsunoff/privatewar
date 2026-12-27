-- Stock-only, opt-in bot weapons. The adapter owns its source data; neither the substitute model nor
-- the runtime SWEP is a loadout item. Never install a different class on top of a living one on reload.
MODULE.Name = "Potato Guns"
MODULE.Settings = {
    enabled = { type = "bool", default = false, label = "Lightweight stock guns for bots" }
}

local lib = (rawget(PW, "Potato") or { active = {}, peers = {}, sources = {} }) --[[@as PW.PotatoLib]]
PW.Potato = lib

---@param n any
---@param limit number
local function positive(n, limit)
    return isnumber(n) and n > 0 and n <= limit
end

function lib._Definition(row)
    if not istable(row) then return nil end
    ---@cast row PW.PotatoProfile
    for _, text in ipairs({ "source", "name", "world", "hold", "ammo", "sound" }) do
        local value = (row --[[@as table<string, any>]])[text]
        if not isstring(value) or value == "" then return nil end
    end
    if not string.match(row.source, "^[a-z0-9_]+$") or #row.source > 45 or row.source == "base"
        or not isbool(row.automatic) or not positive(row.rpm, 3000) or not positive(row.reload, 15)
        or not positive(row.magazine, 500) or row.magazine % 1 ~= 0
        or not positive(row.pellets, 64) or row.pellets % 1 ~= 0 or not positive(row.spread, 1)
        or not positive(row.near, 1000) or not positive(row.far, 1000) or not positive(row.finish, 1000000)
        or not isnumber(row.start) or not (row.start >= 0 and row.start < row.finish) then return nil end
    return {
        Base = "weapon_pw_potato_base", PWPotato = table.Copy(row), PrintName = row.name,
        WorldModel = row.world, HoldType = row.hold, Spawnable = false, AdminOnly = true,
        DoNotDuplicate = true, DisableDuplicator = true,
        Primary = { Ammo = row.ammo, DefaultClip = 0, ClipSize = row.magazine, Automatic = row.automatic,
            Damage = row.near, RPM = row.rpm, NumShots = row.pellets }
    }
end

function lib._Damage(row, distance)
    return Lerp(math.Clamp((distance - row.start) / (row.finish - row.start), 0, 1), row.near, row.far)
end

function lib._StockAllowed(enabled, bot, restricted, build)
    return enabled and bot and not restricted and (build == nil or (istable(build) and next(build) == nil))
end

function lib._Ready(peers, humans, token)
    for _, peer in ipairs(humans) do
        if peers[peer] == nil or not peers[peer][token] then return false end
    end
    return true
end

function lib._NoticeSource(sources, runtime)
    return sources[runtime]
end

function lib._Issue(ply, source, alternate, give)
    if alternate ~= nil then
        local wep = give(ply, alternate)
        if wep ~= nil then return wep, alternate end
    end
    return give(ply, source), source
end

---@param adapter PW.Adapter
---@param row PW.PotatoProfile
local function register(adapter, row)
    local def = lib._Definition(row)
    if def == nil or PW.Adapters.For(row.source) ~= adapter then return end
    local class = "weapon_pw_potato_" .. row.source
    local stored = weapons.GetStored(class)
    if stored ~= nil and lib.sources[class] ~= row.source then return end
    if stored == nil then
        weapons.Register(def, class)
        stored = weapons.GetStored(class)
    end
    if stored == nil or stored.Base ~= def.Base or stored.Spawnable ~= false then return end
    local original = (stored --[[@as table<string, any>]]).PWPotato
    if not istable(original) then return end
    -- Scalar source fields cannot change under a live weapon. New pack revisions need a fresh map.
    for key, value in pairs(row --[[@as table<string, any>]]) do
        if not istable(value) and original[key] ~= value then return end
    end
    lib.sources[class] = row.source
    if not file.Exists(row.world, "GAME") or not util.IsValidModel(row.world) then return end
    if game.GetAmmoID(row.ammo) < 0 then return end
    if not sound.GetProperties(row.sound) and not file.Exists("sound/" .. row.sound, "GAME") then return end
    if CLIENT then
        if killicon.Exists(row.source) then killicon.AddAlias(class, row.source) end
        language.Add(class, row.name)
    end
    local token = util.CRC(table.concat({ row.source, row.world, row.sound, row.ammo }, "|"))
    lib.active[row.source] = { class = class, adapter = adapter.ClassName, stored = stored, token = token }
end

function MODULE:PW_WeaponsLoaded()
    lib.active = {}
    if weapons.GetStored("weapon_pw_potato_base") == nil then return end
    for _, entry in ipairs(PW.WeaponAdapters.GetEnabledList()) do
        local adapter = entry --[[@as PW.Adapter]]
        if not isfunction(adapter.ListPotatoWeapons) then continue end
        if PW.Adapters.Call(adapter, "IsAvailable") ~= true then continue end
        local rows = PW.Adapters.Call(adapter, "ListPotatoWeapons") --[[@as PW.PotatoProfile[]?]]
        if rows == nil or not istable(rows) then continue end
        for _, row in ipairs(rows) do register(adapter, row) end
    end
    if CLIENT then lib._Report() end
end
