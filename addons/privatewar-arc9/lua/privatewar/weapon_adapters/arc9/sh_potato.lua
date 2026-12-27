-- Deliberately limited to conventional, magazine-fed stock guns. ARC9's DamageMax/Min are per pellet
-- and its raw range is in Hammer units (unlike the converted Gunsmith display stats).
local models = {
    arc9_go_ak47 = "rif_ak47", arc9_go_deagle = "pist_deagle", arc9_go_galilar = "rif_ak47",
    arc9_fas_m4a1 = "rif_m4a1"
}

---@param class string
---@param model string
---@return PW.PotatoProfile?
local function profile(class, model)
    local s = weapons.GetStored(class) --[[@as table<string, any>?]]
    if s == nil or not s.Spawnable or s.AdminOnly or s.ShootEnt or s.ShotgunReload or s.ManualAction
        or s.Akimbo or s.Throwable or s.TriggerDelay or not istable(s.Firemodes) then return nil end
    local mode = s.Firemodes[1] --[[@as table<string, any>]]
    if not istable(mode) or (mode.Mode ~= -1 and mode.Mode ~= 1) then return nil end
    local pistol = model == "pist_deagle"
    return {
        source = class, name = s.PrintName, world = "models/weapons/w_" .. model .. ".mdl",
        sound = s.ShootSound, hold = pistol and "pistol" or "ar2", ammo = s.Ammo,
        automatic = mode.Mode == -1, rpm = s.RPM, magazine = s.ClipSize, pellets = s.Num or 1,
        near = s.DamageMax, far = s.DamageMin, start = s.RangeMin, finish = s.RangeMax,
        spread = pistol and 0.025 or 0.03, reload = pistol and 40 / 30 or 55 / 30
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
