WILDCARD.Name = "Perk 3 Greed"
WILDCARD.Description = "Take two different perks from the third perk group."

---@param slots table<string, PW.LoadoutSlot>
function WILDCARD:ModifySlots(slots)
    local slot = slots.perk3
    if slot == nil then return end
    slot.count = (slot.count or 1) + 1
    slot.distinct = true
end
