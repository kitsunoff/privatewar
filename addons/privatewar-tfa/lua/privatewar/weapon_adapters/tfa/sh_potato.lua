-- IW3 stock AK bodies are verified single models. Other bodies (including replacements or assemblies)
-- use CS:S until their third-person fit has been checked. This never gates firearm admission.
local substitutes = { iw3_ak47 = "models/weapons/w_rif_ak47.mdl", iw3_ak74u = "models/weapons/w_smg_mp5.mdl" }

-- TFA normally resolves the -1/-1 pair at initialization. Run its detector on a disposable definition,
-- not on the inherited SWEP cached by Stored and not on a newly spawned weapon.
---@param source PW.PotatoSWEP
---@return table<string, any>?
local function detectedLut(source)
    if not isfunction(source.AutoDetectRange) then return nil end
    local copy = table.Copy(source) --[[@as PW.PotatoSWEP]]
    copy.Primary_TFA = copy.Primary
    ---@param self PW.PotatoSWEP
    copy.GetTable = function(self) return self end
    ---@param self PW.PotatoSWEP
    ---@param key string
    ---@param default any
    copy.GetStatL = function(self, key, default)
        local field = string.match(key, "^Primary%.([%w_]+)$")
        local value = self[key]
        if field then
            local primary = self.Primary --[[@as table<string, any>]]
            value = primary[field]
        end
        if value == nil then return default end
        return value
    end
    copy.GetStat = copy.GetStatL
    if not pcall(copy.AutoDetectRange, copy) then return nil end
    return copy.Primary.RangeFalloffLUT
end

-- The display stats may summarize a complex LUT; a live weapon must not flatten it to its endpoints.
---@param source PW.PotatoSWEP
---@param p table<string, any>
---@return number?, number?, number?
local function falloff(source, p)
    local lut = p.RangeFalloffLUT
    if lut == nil and p.Range == -1 and p.RangeFalloff == -1 and p.MinRangeStartFalloff == nil
        and p.MaxFalloff == nil and p.FalloffByMeter == nil then
        lut = detectedLut(source)
        if lut == nil then return end
    end
    if lut ~= nil then
        if not istable(lut) or not istable(lut.lut) or table.Count(lut.lut) ~= 2 then return end
        if (lut.bezier ~= nil and lut.bezier ~= false)
            or (lut.range_func ~= nil and lut.range_func ~= "linear") then return end
        local points = lut.lut --[[@as table<string, any>[] ]]
        local a, b = points[1], points[2]
        if not istable(a) or not istable(b) or a.damage ~= 1 or not isnumber(b.damage)
            or not (b.damage > 0 and b.damage < 1) or not isnumber(a.range) or not isnumber(b.range) then return end
        local units = string.lower(lut.units or "meters")
        if units ~= "meters" and units ~= "hammer" then return end
        local scale = units == "hammer" and 1 or 1 / 0.0254
        ---@type number, number
        local first, last = a.range, b.range
        return first * scale, last * scale, b.damage
    end
    if p.Range == nil and p.RangeFalloff == nil and p.MinRangeStartFalloff == nil
        and p.MaxFalloff == nil and p.FalloffByMeter == nil then return 0, 1, 1 end
    local modifier = GetConVar("sv_tfa_range_modifier")
    local first, last, fraction = PW.Tfa._RangeOf(p, modifier and modifier:GetFloat())
    if first == nil or last == nil or fraction == nil or fraction > 1 then return end
    return first / 0.0254, last / 0.0254, fraction
end

---@type PW.PotatoReader
local function profile(class, s, defaults, soundOf)
    if (s.ProjectileEntity and s.ProjectileEntity ~= "") or s.IsGrenade == true or s.IsMelee == true
        or s.IsBow == true or not istable(s.Primary) then return nil end
    local p = s.Primary --[[@as table<string, any>]]
    if (p.Projectile and p.Projectile ~= "") or not isnumber(p.Damage) or p.Damage <= 0 then return nil end
    local damage = p.Damage --[[@as number]]
    local shot = soundOf(p.Sound_World) or soundOf(p.Sound)
    if not shot then return nil end
    local first, last, fraction = falloff(s, p)
    if first == nil or last == nil or fraction == nil then return nil end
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
        near = damage, far = damage * fraction, start = first, finish = last,
        spread = defaults.spread, reload = defaults.reload
    }
end

ADAPTER.PotatoVersion = 1
function ADAPTER:ListPotatoWeapons(rows, readProfiles)
    if not istable(rows) or not isfunction(readProfiles) or PW.Tfa == nil or not isfunction(PW.Tfa.Stored) then
        return {}
    end
    return readProfiles(rows, profile, PW.Tfa.Stored)
end
