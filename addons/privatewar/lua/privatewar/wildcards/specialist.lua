WILDCARD.Name = "Specialist"
WILDCARD.Description = "Replace streak rewards with up to three additional perks earned in the chosen order."
WILDCARD.Cost = 1
WILDCARD.RequiresModules = { "perks", "streaks" }

---@param slots table<string, PW.LoadoutSlot>
function WILDCARD:ModifySlots(slots)
    for id, slot in pairs(slots) do
        if slot.kind == "streaks" then slots[id] = nil end
    end
    slots.specialist = { id = "specialist", kind = "perks", count = 3, distinct = true, deferred = true, free = true }
end
