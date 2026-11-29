# Recipe: a killstreak

Back to [Extending Private War](../extending.md).

| | |
| --- | --- |
| Folder | `lua/privatewar/streaks/` |
| Global table | `STREAK` |
| Required | `Name` (string), `Kills` (number: the cost when earned by kills), `OnEquip` (function: the activation) |
| Optional | `Description`, `Score` (cost when earned by score, default `Kills` x 100), `Duration` (seconds, default 10), `OnUnequip`, `BotShouldUse(bot)`, `Prepare(owner)`, `Unlock` |
| Enable ConVar | `pw_streak_<id>_enabled` |
| Contract | [streaks.md](../../api/streaks.md), [support-devices.md](../../api/support-devices.md) |

## When to use it

- An effect that starts when the player uses the streak and ends after `Duration`: example 1.
- Something placed in the world that must not be spent when it cannot be placed: example 2, with `Prepare`.

## How a killstreak lives

1. The player earns it when the streak counter crosses its cost (kills or score, the match setting `streaks.earn`).
   It goes to the inventory; streaks cost nothing in Pick X and sit in the slots `streak1` to `streak3`.
2. Key 5 (`pw_streak`) uses the selected one; bots use the first inventory streak whose `BotShouldUse(bot)` returns
   exactly `true` (absent method: always).
3. Using it, on the server: `Prepare(owner)` runs first when it exists; `nil`, `false` or an error refuses the use
   and keeps the streak in the inventory. Then a `PW.Instance` is created and `OnEquip(owner)` runs; the returned
   `Prepare` table is `self.Activation`. If `OnEquip` removes or breaks the instance, the use is refused and the streak
   stays in the inventory.
4. The module ends the instance after `Duration` seconds (and at the match end). `OnUnequip(owner)` runs then, and
   `self:Hook` and `self:Timer` end with it.

## Example 1: a timed effect

```lua
-- lua/privatewar/streaks/my_pack_field_medic.lua
STREAK.Name = "Field Medic"
STREAK.Description = "Restore 8 health every second for 10 seconds."
STREAK.Kills = 4
STREAK.Duration = 10

---@param owner Player
function STREAK:OnEquip(owner)
    if not SERVER then return end
    self:Timer(1, 10, function()
        if not IsValid(owner) or not owner:Alive() then return end
        owner:SetHealth(math.min(owner:GetMaxHealth(), owner:Health() + 8))
    end)
end

---@param bot Player
---@return boolean
function STREAK:BotShouldUse(bot)
    return bot:Health() < bot:GetMaxHealth() * 0.6
end
```

## Example 2: a deployed device

A barrier placed in front of the player for 60 seconds. `Prepare` validates the place first; a refusal keeps the
streak.

```lua
-- lua/privatewar/streaks/my_pack_barricade.lua
STREAK.Name = "Field Barricade"
STREAK.Description = "Deploy a concrete barrier in front of you for 60 seconds."
STREAK.Kills = 3
STREAK.Duration = 60
STREAK.Model = "models/props_c17/concrete_barrier001a.mdl"

---Server, called on the definition before the instance exists. Returns the placement or nil to refuse.
---@param owner Player
---@return { pos: Vector, yaw: number }?
function STREAK:Prepare(owner)
    if not util.IsValidModel(self.Model) or not owner:IsOnGround() then return nil end
    local forward = owner:GetAimVector()
    forward.z = 0
    if forward:LengthSqr() < 0.01 then return nil end
    forward:Normalize()
    local point = owner:GetPos() + forward * 96
    local floor = util.TraceLine({ start = point + Vector(0, 0, 48), endpos = point - Vector(0, 0, 64),
        filter = owner, mask = MASK_PLAYERSOLID })
    if not floor.HitWorld then return nil end
    local clear = util.TraceHull({ start = floor.HitPos + Vector(0, 0, 8), endpos = floor.HitPos + Vector(0, 0, 8),
        mins = Vector(-32, -32, 0), maxs = Vector(32, 32, 48), filter = owner, mask = MASK_PLAYERSOLID })
    if clear.Hit or clear.StartSolid then return nil end
    return { pos = floor.HitPos, yaw = owner:EyeAngles().y }
end

---@param owner Player
function STREAK:OnEquip(owner)
    if CLIENT then return end
    local plan = self.Activation
    local prop = ents.Create("prop_physics")
    if not IsValid(prop) then
        self:Remove() -- refuses the use: the streak stays in the inventory
        return
    end
    self.Barrier = prop
    prop:SetModel(self.Model)
    local mins = prop:GetModelBounds()
    prop:SetPos(plan.pos - Vector(0, 0, mins.z))
    prop:SetAngles(Angle(0, plan.yaw + 90, 0))
    prop:Spawn()
    local phys = prop:GetPhysicsObject()
    if IsValid(phys) then phys:EnableMotion(false) end
    -- Round modes keep instances across rounds: clear the barrier when the next round is prepared.
    self:Hook("PW_RoundPreparing", function(streak) streak:Remove() end)
end

function STREAK:OnUnequip()
    if IsValid(self.Barrier) then self.Barrier:Remove() end
end

---@return boolean
function STREAK:BotShouldUse()
    return false
end
```

- `Prepare` is called on the definition (`self` is the registered table), not on an instance: keep no per-use state
  there; return it in the table instead.
- `OnEquip` owns the entity as soon as it exists (`self.Barrier`), so `OnUnequip` can remove it on every path: the end
  of `Duration`, the match end, a failure, or the streak being disabled.
- The built-in support devices (`ammo_cache`, `medical_station`, `ground_sensor`) go further through the support
  devices module (`PW.Devices`): stricter placement, a per-owner and global device cap, damage by enemies, bot
  counterplay. That module serves only its built-in device kinds; for your own device follow the pattern above and
  read [support-devices.md](../../api/support-devices.md) for the rules worth copying.
- Revealing enemies goes only through `PW.Reveal(viewer, targets, duration, owner, sourceToken?)` with
  `PW.Streaks.Viewer(owner)` and `PW.Streaks.Enemies(owner)` (see the built-in `uav`); never send positions yourself.

## Pitfalls

- An error in `Prepare` or `BotShouldUse` runs on the definition and disables the whole streak until the next map;
  keep them defensive.
- `BotShouldUse` must return exactly `true` to let a bot use the streak; any other value (also a truthy number) means
  no.
- Damage dealt by your streak should run inside `PW.Streaks.StreakDamage(fn, ...)`, so its kills do not feed the
  streak counter unless the host enabled `streaks.chain`.
- Physical props block bots and players: check the place first and remove the prop on every end path.

## Testing

```lua
-- lua/tests/my_pack/my_pack_barricade.lua
return {
    groupName = "My pack Field Barricade",
    cases = {
        {
            name = "A player in the air cannot deploy it and keeps the streak",
            func = function()
                local def = PW.Registries.streaks.Get("my_pack_barricade")
                expect(def).to.exist()
                local airborne = { IsOnGround = function() return false end }
                expect(def:Prepare(airborne)).to.beNil()
            end
        },
        {
            name = "Bots never use it",
            func = function()
                expect(PW.Registries.streaks.Get("my_pack_barricade"):BotShouldUse()).to.beFalse()
            end
        }
    }
}
```

In the game: put the streak in a class (`streak1` to `streak3`), earn it in a match (or give it with
`PW.Streaks.Give(ply, "my_pack_barricade")` from a test), press 5 facing a wall and on open ground: the first use must
be refused with the streak kept, the second must place the barrier, which disappears after 60 seconds.

## Read next

- [streaks.md](../../api/streaks.md): slots, settings, `PW.Streaks`, `PW.Reveal`, wire.
- [support-devices.md](../../api/support-devices.md): transactional activation and device ownership.
- [core.md](../../api/core.md), "Instances".
