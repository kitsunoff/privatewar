# Recipe: a weapon-base adapter or weapon curation

Back to [Extending Private War](../extending.md).

| | |
| --- | --- |
| Folder | `lua/privatewar/weapon_adapters/` (adapters), `lua/privatewar/weapons/` (curation files) |
| Global table | `ADAPTER`, `WEAPON` |
| Required | `ADAPTER`: `IsAvailable()`, `Claims(class)`, `ListWeapons()`; `WEAPON`: none (the id is the SWEP class) |
| Enable ConVar | `pw_adapter_<id>_enabled`, `pw_weapon_<class>_enabled` |
| Contract | [adapter.md](../../api/adapter.md) |
| Agent skill | [privatewar-weapon-adapter](../../../.opencode/skills/privatewar-weapon-adapter/SKILL.md) |

## When to use it

- Support a whole weapon base (its catalogue, gunsmith, ammo, stat mods, bot input): an integration addon, see
  "An integration addon".
- Change how bots fire one SWEP class: a small adapter that claims only that class (example 1).
- Change the unlock level, Pick X cost, category or attachment curation of weapons that are already listed: weapon
  curation (example 2).

## How weapons reach the game

1. SWEPs load after the gamemode. After `InitPostEntity` the core fires `PW_RegisterWeapons(reg)` and then
   `PW_WeaponsLoaded`, on both realms, and again after every `pw_reload`.
2. In that phase the `weapons_catalog` module calls `ListWeapons()` of every enabled and available adapter (highest
   `Priority` first) and registers each class with a soft registration.
3. For a live weapon, the adapter with the highest `Priority` whose `Claims(class)` is true answers every adapter
   method; methods it does not define fall back to the core defaults. The built-in fallback adapter
   (`weapon_adapters/sweps.lua`, `Priority = -100`) claims every Lua SWEP and the HL2 weapons, without a gunsmith.

## Example 1: bot input rules for one SWEP

The Infection addon ships this kind of adapter for `weapon_fists` (`weapon_adapters/pw_infection_fists.lua`). The same
pattern for a hypothetical semi-automatic SWEP of your pack:

```lua
-- lua/privatewar/weapon_adapters/my_pack_bolt_rifle.lua
ADAPTER.Name = "Bolt rifle input"
ADAPTER.Priority = 50

function ADAPTER:IsAvailable() return weapons.GetStored("weapon_my_pack_bolt") ~= nil end

-- The fallback adapter already lists the SWEP in the catalogue; this adapter only specializes its input.
function ADAPTER:ListWeapons() return {} end

function ADAPTER:Claims(class) return class == "weapon_my_pack_bolt" end

function ADAPTER:GetInputRules()
    return { releaseBetweenShots = true }
end
```

`GetInputRules`, `GetFireInfo`, `GetRecoil` and `BotAction` tell the single bot input writer how to press buttons for
that weapon; the bot still acts only through `CUserCmd`.

## Example 2: weapon curation

A module that fills curation fields during the weapon phase:

```lua
-- lua/privatewar/modules/my_pack_weapons/shared.lua
MODULE.Name = "My pack weapon curation"

---@param reg PW.Registry the weapons registry
function MODULE:PW_RegisterWeapons(reg)
    -- soft: fill only fields nobody set; automatic unlock levels fill Unlock later only when it is still empty.
    reg.Register({ Unlock = 12, Cost = 2 }, "weapon_ar2", { soft = true })
end
```

| `WEAPON` field | Meaning |
| --- | --- |
| `Category` | `"ar"`, `"smg"`, `"lmg"`, `"sniper"`, `"shotgun"`, `"pistol"`, ...; slot filters match it |
| `Name` | Display name |
| `Unlock` | Player level, `false` (grant only) or a table (see [progression](progression.md)) |
| `Cost` | Pick X cost, default 1 |
| `Price` | Store price |
| `Attachments` | Per option id: `Unlock` (weapon level), `Cost`, `Hidden` |
| `Camos` | Per camo id: `Unlock` (weapon level) |
| `Kind`, `Slot` | Filled from the adapter's `ListWeapons` |

- `{ soft = true }` fills only missing fields and merges nested tables per key, so hand curation wins field by field.
  Without `soft`, a registration replaces the entry (the catalogue still adds the fields it found during the phase).
- A declarative file `lua/privatewar/weapons/<class>.lua` with a `WEAPON` table works too, but its path is the class
  name: two packs curating the same class would collide. Prefer the programmatic soft form.
- Register only inside `PW_RegisterWeapons`; consumers read the registry again on every `PW_WeaponsLoaded`.

## An integration addon

One weapon base is one addon, `addons/privatewar-<base>/`, with:

```text
lua/privatewar/weapon_adapters/<base>/shared.lua   ADAPTER: discovery, catalogue, stats, slots, options, input rules
lua/privatewar/weapon_adapters/<base>/init.lua     ADAPTER: server Validate, Apply, customization lock, ammo, bots
lua/privatewar/modules/<base>/                     MODULE: base ConVars, curation, base-specific rules
lua/privatewar/modules/bots_<base>_loadouts/       optional: generated bot loadouts for the base
```

References in this repository: `addons/privatewar-arc9/`, `addons/privatewar-tfa/`, `addons/privatewar-mwbase/`.

Steps (the [adapter skill](../../../.opencode/skills/privatewar-weapon-adapter/SKILL.md) has the full workflow):

1. Inspect the base's public tables and methods; use only its public API, never copy its code.
2. Write `IsAvailable` so it returns `false` without touching the base when the base is not installed; guard the
   file with `if not PW or PW.API ~= 1 then return end`.
3. `Claims(class)` must be disjoint from other bases (the integrations use `weapons.IsBasedOn`); set `Priority`
   above the fallback.
4. `ListWeapons()` returns `{ class, name, kind, category?, slot }` for spawnable, non-base, non-admin weapons only
   (`kind` is `"gun"`, `"melee"`, `"throwable"`, `"launcher"` or `"other"`; `slot` 1 primary, 2 secondary, 3
   equipment).
5. For the gunsmith: `GetSlots`, `GetOptions`, server `Validate` and `Apply` (return what actually stuck), and
   `SetCustomizationLocked(true)` so players cannot customize outside the loadout.
6. Optional: ammo (`SuppressDefaultAmmo`, `GetAmmoType`), stat mods (`SupportedStatMods`, `InstallStatMods`,
   `RefreshStatMods`, reading `PW.GetStatMod`), option stats for automatic unlock levels, bot fire info and actions.
7. Test with a real mounted pack: absent, malformed, disabled and erroring cases, plus actual bot weapons.

## Pitfalls

- Every adapter method runs through `PW.Call`: an error disables the adapter until the next map, and the fallback
  takes over. Do not let one broken weapon break the whole base; validate per class.
- Discovery is expensive: cache it outside hot paths and rebuild it when the content changes. The integration
  modules set their session state on `PW_WeaponsLoaded`, once every base is mounted.
- Never multiply damage or change bot aim in an adapter; stat mods change handling only.
- A weapon base that gives its own default ammo must be stopped in `SuppressDefaultAmmo`; the core owns ammo.

## Testing

```lua
-- lua/tests/my_pack/my_pack_bolt_rifle.lua
return {
    groupName = "My pack bolt rifle adapter",
    cases = {
        {
            name = "Claims only its class and asks bots to release between shots",
            func = function()
                local adapter = PW.Registries.weapon_adapters.Get("my_pack_bolt_rifle")
                expect(adapter).to.exist()
                expect(adapter:Claims("weapon_my_pack_bolt")).to.beTrue()
                expect(adapter:Claims("weapon_ar2")).to.beFalse()
                expect(adapter:GetInputRules().releaseBetweenShots).to.beTrue()
            end
        }
    }
}
```

The repository suites `weapon_adapters.lua`, `weapons_catalog.lua` and `integration_<base>.lua` show the lookup,
catalogue and integration cases.

## Read next

- [adapter.md](../../api/adapter.md): the full interface, defaults, stat mods, ammo, catalogue, integration addons.
- [core.md](../../api/core.md), "Weapon registration phase".
