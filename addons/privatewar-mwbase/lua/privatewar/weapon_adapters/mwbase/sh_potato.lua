-- Never instantiate a modular MW viewmodel or an attachment tree for a lightweight stock gun.
local models = {
    mg_mpapa7 = "smg_mp5", mg_kilo433 = "rif_m4a1", mg_mike4 = "rif_m4a1", mg_akilo47 = "rif_ak47",
    mg_m9 = "pist_deagle", mg_makarov = "pist_deagle", mg_deagle = "pist_deagle", mg_gamma3 = "rif_ak47"
}

---@param class string
---@param model string
---@return PW.PotatoProfile?
local function profile(class, model)
    local s = weapons.GetStored(class) --[[@as table<string, any>?]]
    if s == nil or not s.Spawnable or s.AdminOnly or s.Projectile or not istable(s.Primary) then return nil end
    local p = s.Primary --[[@as table<string, any>]]
    if p.BurstRounds ~= nil and p.BurstRounds ~= 1 then return nil end
    local stats = PW.MwBase._StatsFrom(s)
    if stats.rangeNear == nil or stats.rangeFar == nil then return nil end
    local automatic = p.Automatic
    local modes = s.Firemodes
    if istable(modes) and istable(modes[1]) then
        local first = modes[1] --[[@as table<string, any>]]
        if first.Name == "Full Auto" then automatic = true end
        if first.Name == "Semi Auto" then automatic = false end
    end
    local pistol = model == "pist_deagle"
    return {
        source = class, name = s.PrintName, world = "models/weapons/w_" .. model .. ".mdl",
        sound = p.Sound, hold = pistol and "pistol" or "ar2", ammo = p.Ammo, automatic = automatic,
        rpm = p.RPM, magazine = p.ClipSize, pellets = stats.pellets or 1,
        near = stats.damageNear, far = stats.damageFar, start = stats.rangeNear / 0.0254,
        finish = stats.rangeFar / 0.0254, spread = pistol and 0.025 or 0.035,
        reload = PW.MwBase._AnimLength(s.Animations, "Reload") or (pistol and 1.5 or 2)
    }
end

function ADAPTER:ListPotatoWeapons()
    ---@type PW.PotatoProfile[]
    local rows = {}
    for class, model in pairs(models) do
        local row = profile(class, model)
        if row ~= nil then rows[#rows + 1] = row end
    end
    return rows
end
