-- IW3 stock AK bodies are verified single models. Other bodies (including replacements or assemblies)
-- use CS:S until their third-person fit has been checked. This never gates firearm admission.
local substitutes = { iw3_ak47 = "models/weapons/w_rif_ak47.mdl", iw3_ak74u = "models/weapons/w_smg_mp5.mdl" }

---@type PW.PotatoReader
local function profile(class, s, defaults, soundOf)
    if (s.ProjectileEntity and s.ProjectileEntity ~= "") or s.IsGrenade == true or s.IsMelee == true
        or s.IsBow == true or not istable(s.Primary) then return nil end
    local p = s.Primary --[[@as table<string, any>]]
    if (p.Projectile and p.Projectile ~= "") or not isnumber(p.Damage) or p.Damage <= 0 then return nil end
    local shot = soundOf(p.Sound_World) or soundOf(p.Sound)
    if not shot then return nil end
    local rpm, delay = p.RPM, p.Delay
    if rpm == nil and isnumber(delay) and delay > 0 then
        ---@cast delay number
        rpm = 60 / delay
    end
    local world = "models/weapons/w_" .. class .. ".mdl"
    local complete = substitutes[class] ~= nil and s.WorldModel == world
        and (s.WorldModelElements == nil or (istable(s.WorldModelElements) and next(s.WorldModelElements) == nil))
    return {
        source = class, name = s.PrintName, world = complete and world or substitutes[class] or defaults.model,
        pose = complete and { right = 1, up = 0.5, pitch = -9, roll = 180 } or nil,
        sound = shot, hold = defaults.hold, ammo = p.Ammo, automatic = not s.OnlyBurstFire and p.Automatic,
        rpm = rpm, magazine = p.ClipSize, pellets = p.NumShots or 1,
        near = p.Damage, far = p.Damage, start = 0, finish = 1,
        spread = defaults.spread, reload = defaults.reload
    }
end

function ADAPTER:ListPotatoWeapons()
    return PW.Potato._Profiles(self, profile, PW.Tfa.Stored)
end
