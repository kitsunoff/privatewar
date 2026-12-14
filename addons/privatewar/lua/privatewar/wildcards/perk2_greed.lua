WILDCARD.Name = "Perk 2 Greed"
WILDCARD.Description = "Take two different perks from the second perk group."

---@param slots table<string, PW.LoadoutSlot>
function WILDCARD:ModifySlots(slots)
    local slot = slots.perk2
    if slot == nil then return end
    slot.count = (slot.count or 1) + 1
    slot.distinct = true
end
