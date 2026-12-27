-- IW3 stock AK bodies are single complete models. A replacement path or a separately assembled
-- world model is not evidence of a complete body; use a mounted CS:S substitute in that case.
local models = { iw3_ak47 = "rif_ak47", iw3_ak74u = "smg_mp5", iw3_m4a1 = "rif_m4a1" }

---@param class string
---@param model string
---@return PW.PotatoProfile?
local function profile(class, model)
    local s = weapons.GetStored(class) --[[@as table<string, any>?]]
    if s == nil or not s.Spawnable or s.AdminOnly or s.ProjectileEntity or s.Shotgun or s.OnlyBurstFire
        or s.LoopedReload or not istable(s.Primary) then return nil end
    local p = s.Primary --[[@as table<string, any>]]
    if p.Projectile or not isnumber(p.Damage) or p.Damage <= 0 then return nil end
    local world = "models/weapons/w_" .. class .. ".mdl"
    local complete = (class == "iw3_ak47" or class == "iw3_ak74u") and s.WorldModel == world
        and (s.WorldModelElements == nil or (istable(s.WorldModelElements) and next(s.WorldModelElements) == nil))
    return {
        source = class, name = s.PrintName, world = complete and world or "models/weapons/w_" .. model .. ".mdl",
        pose = complete and { right = 1, up = 0.5, pitch = -9, roll = 180 } or nil,
        sound = p.Sound_World or p.Sound, hold = "ar2", ammo = p.Ammo, automatic = p.Automatic,
        rpm = p.RPM, magazine = p.ClipSize, pellets = p.NumShots or 1,
        near = p.Damage, far = p.Damage, start = 0, finish = 1,
        spread = p.Spread or 0.03, reload = 83 / 30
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
