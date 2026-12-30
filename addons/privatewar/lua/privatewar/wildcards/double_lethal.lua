WILDCARD.Name = "Double Lethal"
WILDCARD.Description = "Replace tactical equipment with a second different lethal item."
WILDCARD.Cost = 1
WILDCARD.ExclusiveGroup = "dual_equipment"
WILDCARD.RequiresModules = { "equipment" }

---@param slots table<string, PW.LoadoutSlot>
function WILDCARD:ModifySlots(slots)
    local slot = slots.lethal
    if slot == nil or slot.kind ~= "equipment" then return end
    slot.count, slot.distinct, slot.distinctResources = 2, true, true
    slots.tactical = nil
end
