WILDCARD.Name = "Double Tactical"
WILDCARD.Description = "Replace lethal equipment with a second different tactical item."
WILDCARD.Cost = 1
WILDCARD.ExclusiveGroup = "dual_equipment"
WILDCARD.RequiresModules = { "equipment" }

---@param slots table<string, PW.LoadoutSlot>
function WILDCARD:ModifySlots(slots)
    local slot = slots.tactical
    if slot == nil or slot.kind ~= "equipment" then return end
    slot.count, slot.distinct, slot.distinctResources = 2, true, true
    slots.lethal = nil
end
