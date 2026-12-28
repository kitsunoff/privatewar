-- ARC9's DamageMax/Min are per pellet and its raw range is already in Hammer units.
---@type PW.PotatoReader
local function profile(class, s, defaults, soundOf)
    if s.NotAWeapon or s.ShootEnt or s.Throwable or s.PrimaryBash or not istable(s.Firemodes) then return nil end
    local mode = s.Firemodes[1] --[[@as table<string, any>]]
    if not istable(mode) or not isnumber(mode.Mode) then return nil end
    local fire = mode.Mode
    if fire ~= -1 and not (fire >= 1 and fire < math.huge and fire % 1 == 0) then return nil end
    local shot = soundOf(s.ShootSound)
    if not shot then return nil end
    -- Manual actions and bursts use a single shot per press, still gated by the source RPM.
    return {
        source = class, name = s.PrintName, hold = defaults.hold,
        world = class == "arc9_go_ak47" and "models/weapons/w_rif_ak47.mdl" or defaults.model,
        sound = shot, ammo = s.Ammo, automatic = fire == -1 and not s.ManualAction,
        rpm = s.RPM, magazine = s.ClipSize, pellets = s.Num or 1,
        near = s.DamageMax, far = s.DamageMin, start = s.RangeMin or 0, finish = s.RangeMax,
        spread = defaults.spread, reload = defaults.reload
    }
end

ADAPTER.PotatoVersion = 1
function ADAPTER:ListPotatoWeapons(rows, readProfiles)
    if not istable(rows) or not isfunction(readProfiles) then return {} end
    return readProfiles(rows, profile)
end
