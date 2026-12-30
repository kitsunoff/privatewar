PERK.Name = "Stockpile"
PERK.Group = 1
PERK.Cost = 1
PERK.Unlock = 1
PERK.Description = "One extra charge per equipped item. Earning Stockpile with Specialist adds it once per life."

function PERK:OnEquip(owner)
    if PW.Equipment == nil or self.PerkSource == "specialist" then return end
    PW.Equipment.CountSource(owner, "perk_stockpile", function(_, slot)
        return (slot == "lethal" or slot == "tactical") and 1 or 0
    end)
end

function PERK:OnUnequip(owner)
    if PW.Equipment ~= nil and self.PerkSource ~= "specialist" then
        PW.Equipment.CountSource(owner, "perk_stockpile", nil)
    end
end
