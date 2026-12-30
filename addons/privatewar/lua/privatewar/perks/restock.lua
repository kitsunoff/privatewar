PERK.Name = "Restock"
PERK.Group = 1
PERK.Cost = 1
PERK.Unlock = 1
PERK.Description = "Recover one charge of each depleted eligible equipment item every 30 seconds."

function PERK:OnEquip(owner)
    local equipment = PW.Equipment
    if equipment ~= nil and equipment._StartRestock ~= nil then
        equipment._StartRestock(owner, self --[[@as PW.Instance]])
    end
end

function PERK:OnUnequip(owner)
    local equipment = PW.Equipment
    if equipment ~= nil and equipment._StopRestock ~= nil then
        equipment._StopRestock(owner, self --[[@as PW.Instance]])
    end
end
