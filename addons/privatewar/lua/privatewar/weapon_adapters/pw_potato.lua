-- Private runtime classes are never candidates for classes, progression or weapon-pool sampling.
ADAPTER.Priority = 110
function ADAPTER:IsAvailable() return PW.Potato ~= nil end
function ADAPTER:Claims(class) return PW.Potato.sources[class] ~= nil end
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
