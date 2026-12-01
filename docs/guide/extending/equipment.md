# Recipe: an equipment item

Back to [Extending Private War](../extending.md).

| | |
| --- | --- |
| Folder | `lua/privatewar/equipment/` |
| Global table | `EQUIPMENT` |
| Required | `Name` (string), `Count` (number: uses per life), `OnUse(owner, use?)` (function) |
| Optional | `Category` (`"lethal"` or `"tactical"`: the slot it fits), `Weapon` (a grenade SWEP class), `Cook`, `Cost` (Pick X, default 1), `Unlock` |
| Enable ConVar | `pw_equipment_<id>_enabled` |
| Contract | [equipment.md](../../api/equipment.md) |

## When to use it

- Something the player throws: give the item a grenade SWEP (`Weapon`), example 1. The player takes it in hand with
  the slot key (G or 4) and throws by releasing attack; the count is the SWEP's ammo.
- Something used instantly from the slot key without a weapon in hand: leave `Weapon` out, example 2.

## How an item lives

- On every spawn in LIVE the item becomes a per-player instance (`PW.Instance`), refilled to `Count`. `OnUse` runs on
  that instance through `PW.Call`, so `self` holds state for this life, and `self:Hook` and `self:Timer` end with it.
  Death, disconnect and the match end end the instance; `OnUnequip(owner)` runs then.
- `OnUse(owner, use)`: return `false` to refuse. A refused use keeps the charge and does not start the slot cooldown
  (0.75 seconds). Any other return spends one charge.
- `use` (grenade SWEPs and bots) has `cooked` (seconds cooked in hand), `drop` (the cook reached its cap), `death`
  (the owner died while cooking) and `weapon` (the SWEP).
- Bots throw only the lethal slot (behaviour `throw_equipment`, through `PW.Equipment.Use(bot, "lethal")`). A
  tactical item is used by bots only if you write a [bot behaviour](bots.md) for it.

## Example 1: a thrown grenade with its own SWEP

A tactical grenade that reveals enemies near where it lands. Three files: the item, its SWEP and the SWEP's ammo type.

```lua
-- lua/privatewar/equipment/my_pack_pulse.lua
EQUIPMENT.Name = "Pulse Grenade"
EQUIPMENT.Category = "tactical"
EQUIPMENT.Count = 1
EQUIPMENT.Weapon = "weapon_my_pack_pulse"
EQUIPMENT.Cook = false
EQUIPMENT.Fuse = 1.5
EQUIPMENT.Radius = 600
EQUIPMENT.RevealSeconds = 2
EQUIPMENT.Model = "models/weapons/w_grenade.mdl"

-- The SWEP's ammo type. Ammo types exist only when added while the game loads (the built-in grenades do the same in
-- modules/equipment/sh_grenades.lua); the guard stops pw_reload from adding it twice.
MyPack = MyPack or {}
if not MyPack.PulseAmmo then
    MyPack.PulseAmmo = true
    game.AddAmmoType({ name = "my_pack_pulse", dmgtype = DMG_GENERIC, tracer = TRACER_NONE, plydmg = 0, npcdmg = 0,
        force = 0, maxcarry = 9 })
end

---Server, on release of the SWEP (or a bot's use).
---@param owner Player
---@return boolean
function EQUIPMENT:OnUse(owner)
    if PW.Throw == nil or PW.Throwables == nil or PW.Streaks == nil or PW.Reveal == nil then return false end
    local radius, seconds = self.Radius, self.RevealSeconds
    local opts = {
        fuse = self.Fuse,
        model = self.Model,
        color = Color(255, 200, 80),
        detonate = function(grenade, thrower)
            if not IsValid(thrower) then return end
            local pos = grenade:GetPos()
            local found = {}
            for _, enemy in ipairs(PW.Streaks.Enemies(thrower)) do
                if enemy:GetPos():DistToSqr(pos) <= radius * radius then
                    local tr = util.TraceLine({ start = pos, endpos = enemy:EyePos(), filter = { grenade, enemy },
                        mask = MASK_OPAQUE })
                    if not tr.Hit then found[#found + 1] = enemy end
                end
            end
            PW.Reveal(PW.Streaks.Viewer(thrower), found, seconds, thrower)
        end
    }
    return PW.Throw(owner, PW.Throwables.EntityClass, opts) ~= nil
end
```

```lua
-- lua/weapons/weapon_my_pack_pulse.lua
SWEP.Base = "weapon_pw_grenade"
SWEP.PrintName = "Pulse Grenade"
SWEP.Spawnable = false
SWEP.PWSlot = "tactical"
SWEP.SlotPos = 2
SWEP.Primary = { ClipSize = -1, DefaultClip = 0, Automatic = true, Ammo = "my_pack_pulse" }
```

- `weapon_pw_grenade` (in `gamemodes/privatewar/entities/weapons/`) does the input, the animations, the cooking, the
  throw on release and the switch back. Your SWEP sets only `PWSlot` (the equipment slot), its own ammo type and the
  names. It exists only in the Private War gamemode.
- `PW.Throw(ply, class, opts)` spawns the projectile `PW.Throwables.EntityClass` (`pw_grenade`) along the aim and
  calls `opts.detonate(entity, owner)` when the fuse ends. `fuse` (or `cook`) is in seconds; `speed`, `lift`,
  `forward`, `model`, `color` and `drop` are the other options.
- Positions of enemies reach players only through `PW.Reveal`; it applies Counter-UAV and the `PW_CanReveal`
  question (the Ghost perk) for you.
- A grenade that cooks (`Cook = true`) must subtract `use.cooked` from its fuse and handle `use.death` (dropped at the
  body) and `use.drop` (set off in hand); read the built-in `equipment/frag.lua` for the pattern.

## Example 2: a weapon-less item

Recon Ping: pulses the radar three times around the owner. Only one ping runs at a time; a second press while it runs
is refused and keeps the charge.

```lua
-- lua/privatewar/equipment/my_pack_recon_ping.lua
EQUIPMENT.Name = "Recon Ping"
EQUIPMENT.Category = "tactical"
EQUIPMENT.Count = 2
EQUIPMENT.Radius = 1200
EQUIPMENT.Pulses = 3
EQUIPMENT.Interval = 1

---One pulse: reveal living enemies near the owner, tagged with this item's source token.
---@param owner Player
function EQUIPMENT:Pulse(owner)
    if not IsValid(owner) or not owner:Alive() then return end
    local near = {}
    local radiusSqr = self.Radius * self.Radius
    for _, enemy in ipairs(PW.Streaks.Enemies(owner)) do
        if enemy:GetPos():DistToSqr(owner:GetPos()) <= radiusSqr then near[#near + 1] = enemy end
    end
    PW.Reveal(PW.Streaks.Viewer(owner), near, self.Interval + 0.5, owner, self.Source)
end

---@param owner Player
---@return boolean
function EQUIPMENT:OnUse(owner)
    if PW.Reveal == nil or PW.Streaks == nil then return false end
    if CurTime() < (self.BusyUntil or 0) then return false end -- a ping is running: refuse, keep the charge
    self.BusyUntil = CurTime() + self.Pulses * self.Interval
    self.Source = self.Source or {}
    self:Pulse(owner)
    self:Timer(self.Interval, self.Pulses - 1, function(item) item:Pulse(owner) end)
    return true
end

---The life ended: take this item's blips off the radar at once.
function EQUIPMENT:OnUnequip()
    if self.Source ~= nil and PW.Streaks ~= nil then PW.Streaks.RetireRevealSource(self.Source) end
end
```

- The slot key (4 for tactical) sends a slot request for a weapon-less item; the server checks the life, the charge
  and the cooldown, then calls `OnUse`.
- `self:Timer` stops with the instance, so pulses never outlive the owner's life.
- The fifth argument of `PW.Reveal` is an opaque source token (any table); `PW.Streaks.RetireRevealSource(token)`
  removes only the blips of that source and leaves UAVs and other reveals alone.

## Pitfalls

- An error in `OnUse` returns nothing, which is not `false`: the charge is spent and the instance ends. Guard
  everything that can be missing and return `false` explicitly.
- Do not keep per-life state on the definition (`EQUIPMENT.X = ...` at run time); write it on `self`.
- A grenade SWEP needs its own ammo type; the built-in list `PW.Equipment.AmmoTypes` covers only `pw_frag` and
  `pw_flash`.
- Equipment counts can be raised by perks (`PW_EquipmentCount`, `PW.Equipment.CountSource`); do not refill charges
  yourself.
- The HUD equipment line shows `Name` upper-cased and the count; keep names short.

## Testing

```lua
-- lua/tests/my_pack/my_pack_equipment.lua
return {
    groupName = "My pack equipment",
    cases = {
        {
            name = "Recon Ping refuses a second use while a ping runs",
            func = function()
                local def = PW.Registries.equipment.Get("my_pack_recon_ping")
                expect(def).to.exist()
                local owner = { IsValid = function() return true end, Alive = function() return true end }
                local item = PW.Instance(def, owner)
                item.BusyUntil = CurTime() + 5
                expect(item:OnUse(owner)).to.beFalse()
                item:Remove()
            end
        },
        {
            name = "The pulse grenade gives its SWEP with its own ammo type",
            func = function()
                local def = PW.Registries.equipment.Get("my_pack_pulse")
                expect(def.Weapon).to.equal("weapon_my_pack_pulse")
                local swep = weapons.GetStored("weapon_my_pack_pulse")
                expect(swep).to.exist()
                expect(swep.Primary.Ammo).to.equal("my_pack_pulse")
                expect(swep.PWSlot).to.equal("tactical")
            end
        }
    }
}
```

In the game: put the item in the tactical slot of a class, spawn, press 4 (the grenade comes to hand; hold and release
attack) and check the radar blips, the count on the HUD line and that the count refills on the next life.

## Read next

- [equipment.md](../../api/equipment.md): slots, keys, grenade SWEPs, `PW.Throw`, `PW.Throwables`, count sources.
- [streaks.md](../../api/streaks.md), "`PW.Reveal`".
