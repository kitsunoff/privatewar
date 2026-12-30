-- Opt-in bot replacements ignore attachments without changing the saved build. Neither the substitute model nor
-- the runtime SWEP is a loadout item. Never install a different class on top of a living one on reload.
MODULE.Name = "Potato Guns"
MODULE.Settings = {
    enabled = {
        scope = "server", type = "bool", default = false, label = "Potato Guns",
        description = "Use lightweight versions of supported bot guns without attachments. Applies on the next loadout."
    }
}

local lib = (rawget(PW, "Potato") or { active = {}, peers = {}, sources = {} }) --[[@as PW.PotatoLib]]
PW.Potato = lib
lib.catalogReady = false

if SERVER then AddCSLuaFile("privatewar/modules/weapons_potato/sh_profiles.lua") end
lib._ReadProfiles = include("privatewar/modules/weapons_potato/sh_profiles.lua")

-- Only the presentation and rough handling are shared. Ballistics and sound always come from the adapter.
---@type table<string, PW.PotatoCategory>
local categories = {
    ar = { model = "models/weapons/w_rif_m4a1.mdl", hold = "ar2", spread = 0.03, reload = 2 },
    smg = { model = "models/weapons/w_smg_mp5.mdl", hold = "smg", spread = 0.035, reload = 2 },
    pistol = { model = "models/weapons/w_pist_deagle.mdl", hold = "pistol", spread = 0.025, reload = 1.5 },
    dmr = { model = "models/weapons/w_snip_awp.mdl", hold = "ar2", spread = 0.015, reload = 2.5 },
    lmg = { model = "models/weapons/w_rif_ak47.mdl", hold = "ar2", spread = 0.04, reload = 5 },
    sniper = { model = "models/weapons/w_snip_awp.mdl", hold = "ar2", spread = 0.01, reload = 3 },
    shotgun = { model = "models/weapons/w_shot_m3super90.mdl", hold = "shotgun", spread = 0.08, reload = 4 }
}

-- Fit the visible CS:S grips in the right-hand frame; the model's weapon bone is not the grip reference.
-- Offsets are model-specific even where the meshes share the same orientation.
---@type table<string, PW.PotatoPose>
local stockPoses = {
    ["models/weapons/w_rif_ak47.mdl"] = { forward = 1, right = 1, up = 0.5, pitch = -10, roll = 180 },
    ["models/weapons/w_rif_m4a1.mdl"] = { forward = 1, right = 1, up = 0.5, pitch = -10, roll = 180 },
    ["models/weapons/w_smg_mp5.mdl"] = { forward = -0.5, right = 1, up = 2, pitch = -10, roll = 180 },
    ["models/weapons/w_pist_deagle.mdl"] = { right = 1, up = 1.5, pitch = -10, roll = 180 },
    ["models/weapons/w_snip_awp.mdl"] = { forward = 1, right = 1, up = 0.5, pitch = -10, roll = 180 },
    ["models/weapons/w_shot_m3super90.mdl"] = { forward = 2, right = 1, up = 1.5, pitch = -10, roll = 180 }
}

function lib._Category(category)
    if category == nil then return nil end
    return categories[category]
end

---@param n any
---@param limit number
local function positive(n, limit)
    return isnumber(n) and n > 0 and n <= limit
end

function lib._ValidProfile(row)
    if not istable(row) then return false end
    ---@cast row PW.PotatoProfile
    for _, text in ipairs({ "source", "name", "world", "hold", "ammo", "sound" }) do
        local value = (row --[[@as table<string, any>]])[text]
        if not isstring(value) or value == "" then return false end
    end
    if not string.match(row.source, "^[a-z0-9_]+$") or #row.source > 45 or row.source == "base"
        or not isbool(row.automatic) or not positive(row.rpm, 3000) or not positive(row.reload, 15)
        or not positive(row.magazine, 500) or row.magazine % 1 ~= 0
        or not positive(row.pellets, 64) or row.pellets % 1 ~= 0 or not positive(row.spread, 1)
        or not positive(row.near, 1000) or not positive(row.far, 1000) or not positive(row.finish, 1000000)
        or (row.minimum ~= nil and not positive(row.minimum, 1000))
        or not isnumber(row.start) or not (row.start >= 0 and row.start < row.finish) then return false end
    return true
end

function lib._Definition(row)
    if not lib._ValidProfile(row) then return nil end
    ---@cast row PW.PotatoProfile
    local runtime = table.Copy(row)
    local stockPose = stockPoses[row.world]
    if runtime.pose == nil and stockPose ~= nil then runtime.pose = table.Copy(stockPose) end
    return {
        Base = "weapon_pw_potato_base", PWPotato = runtime, PrintName = row.name,
        WorldModel = row.world, HoldType = row.hold, Spawnable = false, AdminOnly = true,
        DoNotDuplicate = true, DisableDuplicator = true,
        Primary = { Ammo = row.ammo, DefaultClip = 0, ClipSize = row.magazine, Automatic = row.automatic,
            Damage = row.near, RPM = row.rpm, NumShots = row.pellets }
    }
end

function lib._Damage(row, distance)
    local fraction = math.Clamp((distance - row.start) / (row.finish - row.start), 0, 1)
    return math.max(row.minimum or 0, Lerp(fraction, row.near, row.far))
end

function lib._StockAllowed(enabled, bot, build)
    return enabled and bot and (build == nil or istable(build))
end

function lib._Ready(peers, humans, token)
    for _, peer in ipairs(humans) do
        if peers[peer] == nil or not peers[peer][token] then return false end
    end
    return true
end

-- One reliable snapshot, including an explicit empty report. Above the wire budget only the omitted
-- profiles fall back to native weapons; sorting keeps that subset stable across reloads.
lib._ReportLimit = 1024

function lib._ReportDelay(ready, last, now)
    if not ready then return nil end
    if last == nil then return 0 end
    return math.max(0, last + 0.6 - now)
end

function lib._Tokens(active)
    ---@type integer[]
    local tokens = {}
    for _, row in pairs(active) do tokens[#tokens + 1] = assert(tonumber(row.token)) end
    table.sort(tokens)
    while #tokens > lib._ReportLimit do tokens[#tokens] = nil end
    return tokens
end

function lib._ReadReport(active, bits, read)
    if bits < 16 or bits > 16 + 32 * lib._ReportLimit or (bits - 16) % 32 ~= 0 then return {} end
    local count = read(16)
    if bits ~= 16 + count * 32 then return {} end
    ---@type table<string, boolean>
    local reported = {}
    for _ = 1, count do
        local token = tostring(read(32))
        if reported[token] then return {} end
        reported[token] = true
    end
    ---@type table<string, boolean>
    local received = {}
    for _, row in pairs(active) do
        if reported[row.token] then received[row.token] = true end
    end
    return received
end

function lib._NoticeSource(sources, runtime)
    return sources[runtime]
end

---@param adapter PW.Adapter
---@param row PW.PotatoProfile
local function register(adapter, row)
    local def = lib._Definition(row)
    if def == nil or PW.Weapons.Get(row.source) == nil or PW.Adapters.For(row.source) ~= adapter then return end
    local class = "weapon_pw_potato_" .. row.source
    if PW.Weapons.GetStored(class) ~= nil then return end
    local stored = weapons.GetStored(class)
    if stored ~= nil and (lib.sources[class] ~= row.source or PW.Adapters.CatalogClass(class) ~= row.source) then
        return
    end
    if stored == nil then
        weapons.Register(def, class)
        stored = weapons.GetStored(class)
    end
    if stored == nil or stored.Base ~= def.Base or stored.Spawnable ~= false then return end
    local original = (stored --[[@as table<string, any>]]).PWPotato
    if not istable(original) or original.minimum ~= row.minimum then return end
    -- Scalar source fields cannot change under a live weapon. New pack revisions need a fresh map.
    for key, value in pairs(row --[[@as table<string, any>]]) do
        if not istable(value) and original[key] ~= value then return end
    end
    if not PW.Adapters.RegisterRuntimeClass(class, row.source) then return end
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

local function registerProfiles()
    if PW.Adapters == nil or not isfunction(PW.Adapters.RegisterRuntimeClass)
        or not isfunction(PW.Adapters.CatalogClass) or PW.WeaponsCatalog == nil
        or not isfunction(PW.WeaponsCatalog.SourceRows) or not isfunction(lib._ReadProfiles) then return end
    if weapons.GetStored("weapon_pw_potato_base") == nil then return end
    for _, entry in ipairs(PW.WeaponAdapters.GetEnabledList()) do
        local adapter = entry --[[@as PW.Adapter]]
        -- An older provider may require a now-absent helper. Calling it could disable its native adapter.
        if adapter.PotatoVersion ~= 1 or not isfunction(adapter.ListPotatoWeapons) then continue end
        local source = PW.WeaponsCatalog.SourceRows(adapter)
        if source == nil then continue end
        if PW.Adapters.Call(adapter, "IsAvailable") ~= true then continue end
        ---@type PW.PotatoProfile[]?
        local rows = PW.Adapters.Call(adapter, "ListPotatoWeapons", source, lib._ReadProfiles)
        if rows == nil or not istable(rows) then continue end
        for _, row in ipairs(rows) do register(adapter, row) end
    end
end

function MODULE:PW_WeaponsLoaded()
    lib.active, lib.peers = {}, {}
    registerProfiles()
    lib.catalogReady = true
    if CLIENT then
        lib._Report()
    elseif #player.GetHumans() > 0 then
        -- A server-only reload also needs fresh acknowledgements from connected clients.
        net.Start("pw_potato_ready")
        net.Broadcast()
    end
end
