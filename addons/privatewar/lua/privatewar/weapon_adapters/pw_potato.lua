-- Private runtime classes are never candidates for classes, progression or weapon-pool sampling.
ADAPTER.Priority = 110
function ADAPTER:IsAvailable()
    return istable(PW.Potato) and PW.Adapters ~= nil and isfunction(PW.Adapters.CatalogClass)
end
function ADAPTER:Claims(class, swep)
    if swep == nil or swep.Base ~= "weapon_pw_potato_base" or not self:IsAvailable() then return false end
    local profile = (swep --[[@as table<string, any>]]).PWPotato
    if not istable(profile) or not isstring(profile.source) then return false end
    return class == "weapon_pw_potato_" .. profile.source and PW.Adapters.CatalogClass(class) == profile.source
end
function ADAPTER:ListWeapons() return {} end
function ADAPTER:SetCustomizationLocked() end
function ADAPTER:IsReloading(wep) return (wep --[[@as PW.PotatoGun]]).PWReloadAt ~= nil end
function ADAPTER:CanFireNow(wep)
    return (wep --[[@as PW.PotatoGun]]).PWReloadAt == nil and wep:Clip1() > 0 and wep:GetNextPrimaryFire() <= CurTime()
end
function ADAPTER:GetInputRules(wep)
    local rules = PW.Adapters.Defaults.GetInputRules() --[[@as PW.InputRules]]
    local profile = (wep --[[@as PW.PotatoGun]]).PWPotato
    rules.releaseBetweenShots = profile == nil or not profile.automatic
    return rules
end
