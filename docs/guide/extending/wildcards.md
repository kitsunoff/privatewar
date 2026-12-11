# Recipe: a wildcard

Back to [Extending Private War](../extending.md).

| | |
| --- | --- |
| Folder | `lua/privatewar/wildcards/` |
| Global table | `WILDCARD` |
| Required | `Name` (string), `ModifySlots(slots)` (function) |
| Optional | `Description`, `Cost` (Pick X, default 1), `Stats`, `Unlock` |
| Enable ConVar | `pw_wildcard_<id>_enabled` |
| Contract | [loadout.md](../../api/loadout.md), "Wildcards" and "Pick X" |
| Agent skill | [privatewar-wildcard](../../../.opencode/skills/privatewar-wildcard/SKILL.md) |

## When to use it

A Pick X rule-breaker: one more item in an existing slot, another filter for a slot, a higher attachment cap, plus
optional `Stats` multipliers. A class carries up to two wildcards in the slot `wildcard`.

## How it works

- `ModifySlots(slots)` changes a copy of the declared slot set (`table<string, PW.LoadoutSlot>`, keyed by slot id).
  Validation, the Pick X budget, the class repair and the perk group rule all judge the loadout by the changed copy.
- A slot has `kind`, `filter` (allowed categories, `nil` = any), `count` (items in the slot, default 1) and, for a
  weapon slot, `maxattachments` (filled from the match setting `loadout.maxattachments` when the slot declares none).
- The callback runs inside a local `pcall` on a scratch copy: an error drops that wildcard's edits for that check but
  does not disable it. It must be deterministic and free of side effects.
- `Stats` reach `PW.Stat` like perk stats, from the next spawn (see [perks](perks.md)).
- The wildcard itself costs `Cost`; the extra picks it allows cost as usual.

## Example 1: one more perk in a group

```lua
-- lua/privatewar/wildcards/my_pack_perk_two_greed.lua
WILDCARD.Name = "Perk 2 Greed"
WILDCARD.Description = "Take two perks from the second perk group."

---@param slots table<string, PW.LoadoutSlot>
function WILDCARD:ModifySlots(slots)
    local slot = slots.perk2
    if slot == nil then return end
    slot.count = (slot.count or 1) + 1
end
```

With this example the class stores `perk2 = { "id_a", "id_b" }`; the perks module equips the list. The built-in
`perk_greed` expands `perk1`. The built-in `perk2_greed` and `perk3_greed` expand their respective slots and also
set `distinct = true` to prevent repeating an id within the slot.

## Example 2: a stronger, more expensive rule

```lua
-- lua/privatewar/wildcards/my_pack_sidearm_specialist.lua
WILDCARD.Name = "Sidearm Specialist"
WILDCARD.Description = "Two more attachments on the secondary weapon; it draws faster."
WILDCARD.Cost = 2
WILDCARD.Stats = { draw_time = 0.9 }

---@param slots table<string, PW.LoadoutSlot>
function WILDCARD:ModifySlots(slots)
    local slot = slots.secondary
    if slot == nil then return end
    slot.maxattachments = (slot.maxattachments or 0) + 2
end
```

`draw_time` is a weapon stat key: it acts only on weapon bases whose adapter supports it.

## Pitfalls

- Change existing slots (count, filter, cap). A wildcard may add a new slot key and validation accepts a pick in it,
  but nothing gives that slot at spawn: `PW.Loadout.Give` only walks the declared slots. A new runtime slot needs its
  own giving code, UI and tests.
- Never expand the `wildcard` slot itself; it stays as declared. Picking the same wildcard twice is rejected.
- Copy a filter before changing it (`table.Copy(slot.filter)`), as the built-in `overkill` does, so no shared table is
  changed.
- Check that the slot exists (`if slot == nil then return end`): a host may run without the module that declares it.

## Testing

`ModifySlots` is pure, so call it on plain slot tables:

```lua
-- lua/tests/my_pack/my_pack_wildcards.lua
return {
    groupName = "My pack wildcards",
    cases = {
        {
            name = "Perk 2 Greed adds one perk to perk2 only",
            func = function()
                local slots = { perk1 = { kind = "perks", group = 1 }, perk2 = { kind = "perks", group = 2 } }
                PW.Registries.wildcards.Get("my_pack_perk_two_greed"):ModifySlots(slots)
                expect(slots.perk2.count).to.equal(2)
                expect(slots.perk1.count).to.beNil()
            end
        },
        {
            name = "Sidearm Specialist raises the secondary cap by two and tolerates a missing slot",
            func = function()
                local def = PW.Registries.wildcards.Get("my_pack_sidearm_specialist")
                local slots = { secondary = { kind = "weapons", maxattachments = 5 } }
                def:ModifySlots(slots)
                expect(slots.secondary.maxattachments).to.equal(7)
                def:ModifySlots({})
            end
        }
    }
}
```

The repository's own suite `addons/privatewar/lua/tests/privatewar/wildcards.lua` shows validation and budget cases
through the loadout module. In the game: pick the wildcard in the class editor, check the extra pick, the Pick X total
and that the class is N/A when it goes over the budget.

## Read next

- [loadout.md](../../api/loadout.md): slots, validation, Pick X, classes, wildcards.
- [perks.md](../../api/perks.md): the group rule and `PW.Stat`.
