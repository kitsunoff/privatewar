# Recipe: a perk

Back to [Extending Private War](../extending.md).

| | |
| --- | --- |
| Folder | `lua/privatewar/perks/` |
| Global table | `PERK` |
| Required | `Name` (string), `Group` (number 1 to 3: the perk slot it fits) |
| Optional | `Description`, `Cost` (Pick X, default 1), `Unlock` (see [progression](progression.md)), `Stats`, event methods |
| Enable ConVar | `pw_perk_<id>_enabled` |
| Contract | [perks.md](../../api/perks.md) |
| Agent skill | [privatewar-perk](../../../.opencode/skills/privatewar-perk/SKILL.md) |

## When to use it

- A passive change to a number that some code already reads through `PW.Stat`: a `Stats` table, no code
  (example 1).
- A reaction to the owner's kills, deaths or damage, or to any other hook during the owner's life: event methods and
  instance hooks (example 2).

A perk sits in one of the slots `perk1`, `perk2`, `perk3`; the slot takes only perks of its `Group`. The player picks
it in the class editor; the perk applies from the next spawn.

## How a perk lives

- On every spawn in LIVE the perks module ends the old instances and creates one `PW.Instance` per equipped perk,
  server side. `OnEquip(owner)` runs then; `OnUnequip(owner)` runs when the instance ends: death, disconnect, match
  end, a new loadout, or the perk being disabled.
- Event methods get the owner first and are called only for the owner: `OnKill(owner, victim, dmg)`,
  `OnDeath(owner, attacker, dmg)`, `OnDamaged(owner, attacker, dmg)` (after the damage was applied),
  `OnDealDamage(owner, victim, dmg)`.
- `self` in every method is the instance: fields you write (`self.Used = true`) belong to this life only; reads fall
  back to the definition (`self.Scale`).
- `self:Hook(name, fn)` and `self:Timer(delay, reps, fn)` end with the instance. `fn` gets the instance first.

## Example 1: a passive stat perk

```lua
-- lua/privatewar/perks/my_pack_light_frame.lua
PERK.Name = "Light Frame"
PERK.Description = "Ordinary walk and run speeds +5%. Fall damage -30%."
PERK.Group = 1
PERK.Stats = { move_speed = 1.05, fall_damage = 0.7 }
```

`PW.Stat(ply, stat, base)` returns `base` times the product of the player's perk `Stats`, the wildcard `Stats` and the
active mode's `Stats`. A stat key does nothing unless some code reads it. The keys with a consumer today:

| Key | Read by |
| --- | --- |
| `move_speed` | Ordinary walk and run speed (`player_overrides` module) |
| `fall_damage` | Fall damage (`player_overrides` module) |
| `flash_strength` | Flash blinding strength (`throwables` module) |
| `reload_time`, `draw_time`, `ads_time`, `sprint_to_fire`, `recoil`, `spread` | Weapon stat mods, sent to the weapon base. A base honours a key only when its adapter lists it in `SupportedStatMods`; the HL2 fallback adapter supports none |

Your own code can read your own key, so a perk can strengthen a module of your pack. The kill-reward module of the
[modules recipe](modules-settings.md) reads `PW.Stat(attacker, "my_pack_kill_heal", heal)`; this perk doubles it:

```lua
-- lua/privatewar/perks/my_pack_field_dressing.lua
PERK.Name = "Field Dressing"
PERK.Description = "Kill rewards heal twice as much."
PERK.Group = 2
PERK.Stats = { my_pack_kill_heal = 2 }
```

## Example 2: an event-driven perk with an instance hook

```lua
-- lua/privatewar/perks/my_pack_last_stand.lua
PERK.Name = "Last Stand"
PERK.Description = "Once per life, dropping below 30 health halves incoming damage for 2 seconds."
PERK.Group = 3
PERK.Threshold = 30
PERK.Scale = 0.5
PERK.Seconds = 2

---@param owner Player
function PERK:OnEquip(owner)
    self.Used = false
    self.ActiveUntil = 0
    self:Hook("EntityTakeDamage", function(perk, target, dmg)
        if target == owner and CurTime() < perk.ActiveUntil then dmg:ScaleDamage(perk.Scale) end
    end)
end

---@param owner Player
function PERK:OnDamaged(owner)
    if self.Used or not owner:Alive() or owner:Health() >= self.Threshold then return end
    self.Used = true
    self.ActiveUntil = CurTime() + self.Seconds
end
```

- `OnEquip` resets the per-life state and adds an `EntityTakeDamage` listener that exists only while this instance
  lives. The callback returns nothing, so it never blocks the damage.
- `OnDamaged` arms the effect once per life. A timer example: the built-in `adrenaline` heals over time with
  `self:Timer(self.TickInterval, self.Ticks, fn)`, which stops when the owner dies.
- Kill rewards: `OnKill(owner, victim, dmg)` (the built-in `scavenger` and `adrenaline` use it).
- Other events: subscribe with `self:Hook` in `OnEquip`, for example `self:Hook("PW_ScoreEvent", fn)` with
  `fn(perk, ply, eventId, points, xp, weapon)` and a check `ply == owner`. Return nothing from a notification.

## Pitfalls

- Do not use the global `PERK` inside callbacks; use the instance argument (`perk`, `self`).
- Do not call `PW.SetStatMods` from a perk: the perks module composes the complete table from every source.
- Do not set walk or run speed directly; use `move_speed`, which composes with role and temporary multipliers
  without compounding.
- Clean up in `OnUnequip` anything that is not a `self:Hook` or `self:Timer` (an entity, an NW2 value, a count
  source). `OnUnequip` also runs when a failed `OnEquip` is cleaned up, so it must tolerate partial setup.
- An error in a callback ends the instance (and its hooks and timers), not the perk definition. An error in a method
  called on the definition disables the perk until the next map.
- Weapon stat keys need adapter support; the class editor warns when a selected weapon's base does not support a key.

## Testing

Call the methods on a fresh instance with stand-in tables; the instance core works without a real player.

```lua
-- lua/tests/my_pack/my_pack_last_stand.lua
---@param health integer
---@return table
local function owner(health)
    return { Alive = function() return true end, Health = function() return health end }
end

return {
    groupName = "My pack Last Stand",
    cases = {
        {
            name = "Arms once below the threshold and never again in the same life",
            func = function()
                local def = PW.Registries.perks.Get("my_pack_last_stand")
                expect(def).to.exist()
                local ply = owner(20)
                local perk = PW.Instance(def, ply)
                perk:OnDamaged(ply)
                expect(perk.Used).to.beTrue()
                local first = perk.ActiveUntil
                perk:OnDamaged(ply)
                expect(perk.ActiveUntil).to.equal(first)
                perk:Remove()
            end
        },
        {
            name = "Does not arm above the threshold",
            func = function()
                local ply = owner(80)
                local perk = PW.Instance(PW.Registries.perks.Get("my_pack_last_stand"), ply)
                perk:OnDamaged(ply)
                expect(perk.Used).to.beFalse()
                perk:Remove()
            end
        }
    }
}
```

In the game: equip the perk in a class, spawn in a match with bots, take damage below 30 health and check the
reduced damage for 2 seconds, then die and check that the next life can arm it again.

## Read next

- [perks.md](../../api/perks.md): slots and the group rule, `PW.Stat`, `PW.Perks`, recompute and cleanup.
- [core.md](../../api/core.md), "Instances".
- [player-overrides.md](../../api/player-overrides.md) for movement.
