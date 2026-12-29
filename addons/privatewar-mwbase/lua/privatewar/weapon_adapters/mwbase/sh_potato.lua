-- Never instantiate a modular MW viewmodel or an attachment tree for a lightweight stock gun.
local manual = { ["Bolt-Action"] = true, ["Bolt Action"] = true, ["Lever-Action"] = true }

---@type PW.PotatoReader
local function profile(class, s, defaults, soundOf)
    if s.UseLauncherLogic or s.Explosive or not istable(s.Primary) or not istable(s.Bullet) then return nil end
    -- Only MW's ordinary sniper bullet can lose its flight time and gravity in the hitscan approximation.
    local projectile = s.Projectile
    if projectile and (not istable(projectile) or projectile.Class ~= "mg_sniper_bullet") then return nil end
    local p = s.Primary --[[@as table<string, any>]]
    local shot = soundOf(p.Sound)
    if not shot then return nil end
    local stats = PW.MwBase._StatsFrom(s)
    if stats.rangeNear == nil or stats.rangeFar == nil or stats.damageNear == nil or stats.damageFar == nil
        or not (stats.damageNear > 0 and stats.damageFar > 0) then return nil end
    local pellets = (s.Bullet --[[@as table<string, any>]]).NumBullets
    if pellets == nil then pellets = 1 end
    if not isnumber(pellets) or pellets < 1 or pellets % 1 ~= 0 then return nil end
    local automatic = p.Automatic
    local modes = s.Firemodes
    if istable(modes) and istable(modes[1]) then
        local first = modes[1] --[[@as table<string, any>]]
        if first.Name == "Full Auto" then automatic = true end
        if first.Name == "Semi Auto" or manual[first.Name] then automatic = false end
    end
    if s.HoldType == "BoltAction" or (isnumber(p.BurstRounds) and p.BurstRounds > 1) then automatic = false end
    -- MW provides damage per trigger pull, not per pellet (notes/29 section 2).
    local ak = class == "mg_akilo47" or class == "mg_gamma3"
    return {
        source = class, name = s.PrintName, world = ak and "models/weapons/w_rif_ak47.mdl" or defaults.model,
        sound = shot, hold = defaults.hold, ammo = p.Ammo, automatic = automatic,
        rpm = p.RPM, magazine = p.ClipSize, pellets = pellets,
        near = stats.damageNear / pellets, far = stats.damageFar / pellets, minimum = 1,
        start = stats.rangeNear / 0.0254, finish = stats.rangeFar / 0.0254, spread = defaults.spread,
        reload = PW.MwBase._AnimLength(s.Animations, "Reload") or defaults.reload
    }
end

ADAPTER.PotatoVersion = 1
function ADAPTER:ListPotatoWeapons(rows, readProfiles)
    if not istable(rows) or not isfunction(readProfiles) then return {} end
    return readProfiles(rows, profile)
end
