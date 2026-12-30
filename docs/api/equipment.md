# Equipment API: items, slots, grenade SWEPs, throwing, blinding

Status: added after T-4.5 (2026-11-07); grenades became inventory SWEPs in T-11.4 (2026-11-07). The code wins over any
description here.

Modules `equipment` (`lua/privatewar/modules/equipment/`: `shared.lua` slots, keys, pure rules; `sh_grenades.lua` pure
grenade rules and the grenade ammo types; `init.lua` per-player state and use, server; `sv_grenades.lua` the grenade
SWEPs' server glue; `cl_init.lua` slot keys, client) and `throwables` (`lua/privatewar/modules/throwables/`:
`shared.lua` pure throw and flash rules and the `pw_grenade` entity; `init.lua` `PW.Throw` and blinding, server;
`cl_init.lua` the white screen, client). Kind `equipment` (`kinds/equipment.lua`), items in
`lua/privatewar/equipment/`, grenade SWEPs in `gamemodes/privatewar/entities/weapons/` (`weapon_pw_grenade` base,
`weapon_pw_frag`, `weapon_pw_flash`), HUD element `lua/privatewar/hud/equipment.lua`. Types:
`lua/privatewar/types/equipment.lua`, `types/throwables.lua`. Source decisions: `design/05-loadout.md` d.11 (equipment is
an item in a slot, its behaviour belongs to the item; revision 2026-11-07: grenades are inventory SWEPs, the count is
the SWEP's ammo, bots switch to the grenade and throw it), `design/01-extensibility.md` d.12, d.16, d.18. It sits on top
of `core.md` (kinds, instances, `PW.Call`) and `loadout.md` (slots, Pick X) and does not repeat them.

## Kind `equipment` and `EQUIPMENT`

One file per item in `lua/privatewar/equipment/` with an `EQUIPMENT` table. Folder `equipment`, global `EQUIPMENT`,
`Subscribe = "never"` (d.18: the module makes an instance of the item per player), enable ConVar
`pw_equipment_<id>_enabled`. `Required = { Name = "string", Count = "number", OnUse = "function" }`.

| Field | Type | Required | Meaning |
| --- | --- | --- | --- |
| `Name` | string | yes | Display name (the HUD upper-cases it) |
| `Count` | number | yes | Uses per life, refilled on spawn; rounded down, negative counts as 0 |
| `OnUse` | `function(self, owner, use?) -> boolean?, function?` | yes | Runs on the item's instance via `PW.Call` for PW-controlled use, not native fire. `false` refuses without spending or starting cooldown. A successful legacy `nil` still works while the entry remains valid. `true, undo` can supply an effect rollback if commit fails |
| `Weapon` | string | no | The grenade SWEP class the item gives; the count is that SWEP's ammo. A weapon-less item instead calls `OnUse` directly through the slot request or `PW.Equipment.Use` |
| `Cook` | boolean | no | Whether holding attack cooks the grenade (its fuse runs in hand) |
| `Category` | string | no | The slot filter value: `"lethal"` or `"tactical"`; the built-in slots accept only their own category |
| `Cost` | number | no | Pick X cost (`loadout.md`), default 1 |
| `Refillable` | boolean | no | Explicit opt-in to finite, server-owned charge restoration |
| `BotThrowable` | boolean | no | Explicit opt-in to ordinary lethal bot throws for a weapon-backed item; Frag opts in, ARC9 equipment does not |
| `NativeAmmo` | string | no | Declares an original SWEP that controls firing and debits its own engine reserve; must match the SWEP's registered ammo |
| `NativeInfinite` | boolean | no | Intrinsic infinite native use; excludes finite count composition, Stockpile and refill |
| `CanSelectEmpty` | `function(wep) -> boolean` | no | Read-only definition callback that can enable selection at zero charges; not permission to fire or detonate |

`PW.EquipmentUse`: `cooked` (seconds cooked in hand, 0 for an item that does not cook), `drop` (the cook reached the cap:
the grenade goes off in hand), `death` (the owner died while cooking: the live grenade drops at the body), `weapon` (the
SWEP that threw it).

On spawn the item becomes a per-player instance (`PW.Instance(def, ply)`, `core.md`), so `OnUse` may keep state on `self`
and use `self:Hook` and `self:Timer`, which end with the life. Other fields are free data of the item (the samples use
`Fuse`, `Damage`, `Radius`, `Model`).

### Built-in items

| Item | Category | Count | SWEP | Behaviour |
| --- | --- | --- | --- | --- |
| `frag` ("Frag") | `lethal` | 1 | `weapon_pw_frag`, ammo `pw_frag` | Cooks. `PW.Throw` with fuse 3 s less the time cooked; at the end `util.BlastDamage` of 150 damage, radius 350 (linear falloff), stock explosion effect, scorch decal and screen shake. The thrower is the attacker and the grenade SWEP the inflictor, so kills count for the thrower and weapon XP goes to `weapon_pw_frag`; the grenade still goes off when the thrower died meanwhile. Dying while cooking drops it live at the body with the remaining fuse (3 s less the time cooked, at least `DeathMinFuse`) |
| `flash` ("Flash") | `tactical` | 1 | `weapon_pw_flash`, ammo `pw_flash` | Does not cook: the fuse starts on release. `PW.Throw` with fuse 1.5 s, tinted pale blue; at the end a bang and a flare, then `PW.Throwables.FlashAt` blinds the players it reaches. No damage |
| `stim_heal` ("Heal Stim") | `tactical` | 1 | None | Restore up to 60 health over 1.5 s by default |
| `stim_speed` ("Speed Stim") | `tactical` | 2 | None | Multiply walk and run speed by 1.2 for 6 s by default; no stacking on the same item |
| `stim_armor` ("Armor Stim") | `tactical` | 1 | None | Add 50 armor over 1 s, up to 150 by default |

The grenades use stock HL2 models, animations and effects. The three stims are not part of the core gamemode:
they ship in the optional `privatewar-stims` addon (see [stims](stims.md)) and are listed here because they are
ordinary equipment items. They use stock sound and an optional integration for animation; nothing is vendored.

## Grenade SWEPs

`weapon_pw_grenade` is the base (not spawnable, never given); `weapon_pw_frag` and `weapon_pw_flash` derive from it and
set `PWSlot` and `Primary.Ammo`. All are `Spawnable = false`, so the weapon catalogue never lists them. Fields:
`PWGrenade = true` (marks a grenade SWEP), `PWSlot` (the equipment slot), GMod `Slot = 4` (the fifth weapon bucket),
`HoldType = "grenade"`, `Primary.ClipSize = -1` (the ammo is the count; the HL2 ammo panel shows it), `AutoSwitchTo =
false`. The ammo types `pw_frag` and `pw_flash` (`PW.Equipment.AmmoTypes`) are added once at load (`game.AddAmmoType`,
max 9), so an empty grenade is skipped by the weapon wheel and the bumpers.

| Input | Behaviour |
| --- | --- |
| Hold primary attack | Pulls the pin. For an item that cooks, the fuse runs in hand; at `CookCap` (3 s) the grenade goes off in hand (thrown with no speed and the minimum fuse) |
| Release primary attack | Throws: on the server `PW.Equipment._Release` calls the item's `OnUse` with the cooked time, takes one ammo and starts the cooldown |
| Last grenade thrown | After `SwitchDelay` (0.5 s) the player returns to the weapon held before the grenade (else another non-grenade weapon) |
| Holster while cooking | Cancels the cook; nothing is thrown and no ammo is used |
| Death while cooking | Drops the live grenade at the body (`DoPlayerDeath`, `_DropOnDeath`): the item's `OnUse` runs with `death = true`; it goes off after the remaining fuse with the dead thrower as the attacker (user decision 2026-11-07) |

The cook state lives in the SWEP's data table float 0 (`CurTime` when the pin was pulled, 0 when idle), predicted on the
owner's client. Bots never cook through the SWEP: eligible bot throws use `PW.Equipment.Use`.

## Slots and the module library

The slots `lethal` and `tactical` (kind `equipment`, filter `{ slot }`) are declared in the loadout module
(`loadout.md`). The default loadout and the class presets carry `frag` and `flash`.

`PW.Equipment` (the module library; the registry is `PW.Registries.equipment`):

| Field or function | Contract |
| --- | --- |
| `Slots` | `{ "lethal", "tactical" }` |
| `Keys` | Per slot `{ command, convar, default }`: `lethal` is `pw_lethal`, `pw_key_lethal`, `g`; `tactical` is `pw_tactical`, `pw_key_tactical`, `4` |
| `Cooldown` | 0.75 seconds between uses of the same entry |
| `CookCap`, `SwitchDelay`, `BotHold`, `DeathMinFuse`, `AmmoTypes` | 3 s; 0.5 s; 0.3 s; 0.1 s; `{ "pw_frag", "pw_flash" }` |
| `BotPoll`, `BotPollMax` | 0.25 s; 3 s: after a bot throw the switch back is checked every `BotPoll` seconds until `BotPollMax` |
| `BotThrowing(ply, now?)` | Server. Whether a bot throw of the player is still inside its window (the switch back has not happened yet); the bot weapon guard (`bots-blackboard.md`) leaves the selection alone meanwhile |
| `Count(ply, slot, index?)` | Uses left (integer), or 0 when empty. Server: authoritative balance. Client: local owner's ammo when the corresponding SWEP is owned (reserve plus nonnegative `Clip1()` for native items), otherwise the projected balance. Infinite native items use the numeric sentinel below |
| `Item(ply, slot, index?)` | Item id at that index, or `nil`; client reads only the local owner |
| `Use(ply, slot, use?, index?)` | Server. Checks `LIVE`, life, role, intro freeze, charges and cooldown. Weapon-less use calls `OnUse` directly; the PW grenade bot path selects the SWEP, passes it to `OnUse` and polls for delayed holster/return (`BotHold`, `BotPoll`, `BotPollMax`). A successful commit debits a charge, sets cooldown and publishes. Returns success; native items refuse this path |
| `Revoke(ply)` | Server. Removes owned PW throwables, cancels a PW cook, strips equipment SWEPs and clears owned ammo, ends instances and forgets the previous weapon. Native providers own their separate projectile cleanup ([role policy](role-policy.md)) |
| `_Release(ply, wep, use?)` | Server. Spends the exact entry for the owned, active SWEP; on success schedules the normal empty return |
| `_ClientUse(ply, slot)` | Server. Resolve a usable entry; reject missing entries and any item with a grenade SWEP. Return whether spending the weapon-less use succeeded |
| `_KeyAction(itemId, weaponClass, count)` | Shared, pure. Return nil for no item or no charge, `"select"` for a grenade SWEP or `"use"` for a weapon-less item |
| `_GiveWeapons(ply)` | Server. Gives every equipped slot's grenade SWEP (when missing) and sets its ammo to the count. On the first give of a life the count is the answer of `PW_EquipmentCount` |
| `_ReturnTo(ply)` | Server. Selects the weapon held before the grenade (remembered on `PlayerSwitchWeapon`, then `GetPreviousWeapon`), else the first non-grenade weapon; returns the class |
| `_Equip`, `_Clear`, `_OnSpawn`, `_NewStore`, `_UsableEntry`, `_Spend`, `_BotThrow`, `_AfterThrow`, `_Remember`, `_Inflictor` | Server internals for tests: equip the resolved loadout with full counts, end the instances and empty the slots, the spawn hook body (equips in `LIVE` only), a store over injectable engine calls (`lookup`, `resolve`, `publish`, `clock`, `phase`, `alive`, `afterThrow`), the entry a player may use now, one use of an entry, the bot path, the default `afterThrow`, the `PlayerSwitchWeapon` body, the inflictor of a grenade's damage |
| `_Refill`, `_CanUse`, `_KeySlot`, `_ItemKey`, `_CountKey`, `_DeclareSlots` | Pure helpers: uses per life; whether an entry can be used (`false` and `"empty"`, `"invalid"` or `"cooldown"`); the slot of a pressed key; the NW2 keys; the slot declaration |
| `_DropOnDeath(ply)` | Server. The `DoPlayerDeath` body: when the dying player's active grenade SWEP is being cooked by an item that cooks, calls its `OnUse` with `{ cooked, death = true, weapon }`; returns whether a grenade was dropped |
| `_RemainingFuse`, `_DeathDrop` | Pure death-drop rules: the fuse less the cook, never below a minimum; the seconds cooked when the pin is pulled on an item that cooks, else `nil` (nothing drops) |
| `_CookState`, `_CookedFuse`, `_ShouldSwitchBack`, `_ReturnWeapon`, `_SlotWeapon`, `_KeyWeapon`, `_CountFor`, `_WeaponOf`, `_ThrowOptions` | Pure grenade rules: `"idle"`, `"hold"`, `"throw"` or `"overcook"` and the seconds cooked; the fuse less the cook; whether a count means switching back; the weapon to return to; the grenade SWEP of a slot or a pressed key when it has ammo; the count after a `PW_EquipmentCount` answer; the SWEP class of an item; the `PW.ThrowOptions` of a use |
| `_AmmoOf`, `_Lookup`, `_ItemWeapon` | Shared: the ammo type of a SWEP class; the valid definition of an item id; the SWEP class of an item id |

In `LIVE`, spawn initializes equipment; `PW_LoadoutGiven` applies the actual issued equipment plan and schedules
weapon delivery/count composition one tick later. An identical plan in the same life does not refill counts.
When `PW.Loadout.Give` strips that kit, equipment can reissue a native SWEP only with pre-strip proof of the
exact owned weapon and unchanged live entry with a positive balance matching its ammo. The deferred grant
verifies the replacement and mirrors only the remaining balance. A missing, depleted or unproven original is
not restored by a repeated give; a depleted finite entry needs an authorized refill. A changed equipment plan
retires its instances, weapons, ammo and old entry references. A failed initial native grant
retires its entry. Death, disconnect and match end clear inventory. Round end blocks use and clears deadlines;
round preparation and equipment role denial revoke equipment. Disabled definitions retire their entries without
reindexing; reload does not adopt old inventory or refill entitlements.

## 1.6 equipment contract (integration in progress)

`05-loadout.md` d.17 extends the single-item rules. `Item`, `Count` and `Use` default to entry one, not a sum or fallback.
`Position(ply, position)` maps physical position 1 or 2 to `(slot, index)` even if empty: lethal 1 / tactical 1,
lethal 1 / 2 or tactical 1 / 2. `Capacity` and `Deadline` take the same arguments as `Count`; a deadline is absolute
simulation time or nil.

`pw_equipment_state_v2` sends changed projections only to the human owner: UInt32 generation (0 for none), UInt2
layout (ordinary / Double Lethal / Double Tactical), then two position records. Each is a presence bit followed if
present by string id, UInt8 count and capacity, and a presence bit plus optional float deadline. No countdown ticks.
Legacy NW2 `pw_eq_<slot>` and `pw_eqn_<slot>` still mirror entry one; local readers fall back before the first owner
snapshot. They do not read equipment for spectated players.

`pw_equipment_use_v2` accepts exactly 33 bits (UInt1 zero-based position, UInt32 nonzero applied generation), at
4 per second, maximum 5 bytes, `LIVE` only. Ordinary layouts reject it and remapped layouts reject legacy requests.
Both requests are weapon-less only and never trust a client's item, count or source.

### Addon use and selection

PW grenade-base items use a registered, isolated finite `Primary.Ammo` type. `PWSlot` remains category metadata,
not exact identity. For original native SWEPs, `Weapon` and `NativeAmmo` declare the class and expected reserve;
the equipment owner issues and tracks the exact entity and rejects conflicting weapon or ammo ownership. The finite
balance is reserve plus `max(0, wep:Clip1())`. When mirroring a grant or refill, set only the reserve remainder after
counting loaded charges and verify the combined balance; do not treat a native transfer into the clip as a spend.
`CanSelectEmpty(wep)` on the native item definition can enable selection for an armed remote, not use or
detonation. For [ARC9](adapter.md#arc9-equipment-16-candidate), clearing the device's engine owner to `NULL`
does not invalidate a verified SWEP/device/entry pairing; a foreign owner does. Non-native SWEPs retain the
optional `PWCanSelectEmpty(wep)` callback with the same selection-only meaning.

- `IsNativeOwned(ply, wep)` checks the exact entity against its current entry, without requiring an active
  weapon or a charge.
- `CanUseNative(ply, wep, armed?)` checks active ownership, playable life/role, reserve ownership and finite
  balance/cooldown. The provider must first verify an armed detonator before passing `true`, which skips the
  new-throw charge check. Infinite items likewise skip finite balance and cooldown checks.
- `RecordNativeUse(ply, wep)` observes an exact one-unit post-fire drop in that combined balance once, mirrors the resulting
  balance and starts cooldown/Restock as applicable. It does not fire, grant or debit ammo. The provider must
  validate the launch and owns effects and native input; `Use`, `_Release` and weapon-less net requests do not
  fire native SWEPs. The built-in PW cook and return rules above are not imposed on those weapons.

If `OnUse` returns `true, undo` and post-use admission or ammo commit fails, the owner calls `undo()` at most once
under `pcall`. Only retire effects created by that call, not newer or foreign state. Cooked death drop is outside
the spend transaction. Server `PW_EquipmentRevoked(ply)` notifies after full revocation, not ordinary death;
it is a cleanup event, not permission to grant. See [ARC9 equipment](adapter.md#arc9-equipment-16-candidate).

### Refill source handles (server only)

- `EntryRef(ply, slot, index?)` returns an opaque exact-entry reference. `RegisterRefillSource(instance, policy)`
  requires a live player-owned PW instance, integral `max` in 1..255 and `authorize(ref, evidence)` returning a
  positive integral amount or nil. The handle binds the exact instance, owner, life and equipment store.
- `handle:Issue(ref, evidence)` accepts a fresh server-created evidence table for an opted-in, depleted, non-busy
  exact entry. Evidence cannot be issued twice. A newer opportunity supersedes the old one for that entry;
  the receipt expires after one second. `handle:Retire()` invalidates pending work.
- `handle:TryRestore(ref, opportunity) -> delta, reason` consumes the matching receipt on attempt. The owner rechecks
  admission and identity around authorization and ammo staging, clamps to missing capacity and can restore a missing
  SWEP for that exact entry without selecting it. For a native disposable this is a scoped grant of the original
  class, not a new life or a reset to full. A committed positive grant publishes and notifies
  `PW_EquipmentRestored(ply, slot, index, itemId, delta)`. No arbitrary setter, client refill RPC, cooldown reset or
  effect replay. Server Lua is trusted, not sandboxed.

Restock schedules independent 30 s deadlines for depleted, opted-in entries. Further spends cannot postpone a
deadline. Continued deficit starts a fresh interval, and intro freeze pauses remaining time. Earning Restock with
an existing deficit starts a fresh playable interval, not an immediate grant. `ExpandStockpile(ply, instance)` is
separate: the exact active earned Stockpile instance can add +1 current and +1 capacity per finite entry within its
limit, once per life, preserving deficit and timing. Neither path changes ordinary ammo resupply. Native infinite
Rock has no refill receipt or countdown; numeric count/capacity readers carry the `1` selection sentinel, not a
finite throw count.

## Hook `PW_EquipmentCount`

`PW_EquipmentCount(ply, slot, itemId, count, index) -> number?`: question (`PW.Ask`), server. Asked once per entry's
first grant, after perks and wildcards are equipped. A finite number replaces the count
(rounded down, at least 0) and becomes the SWEP's ammo; `nil` keeps it. The first listener that answers wins (GMod hook
order). A perk answers it from its instance: `self:Hook("PW_EquipmentCount", function(perk, ply, slot, id, count) ...
end)`.

### Deterministic additive count sources

Approved by `design/05-loadout.md` d.16; implemented after observed test-first RED.
The legacy question above retains its first-answer meaning. It is not converted into a chain.

- `PW.Equipment.CountSource(ply, id, fn?)`: register/replace an owner-local additive source;
  nil removes it. `fn(ply, slot, itemId, index)` returns an additional count, not a replacement. Old callbacks can
  ignore the trailing index; a category-only answer may apply to both entries of that category.
  Sources run in sorted id order, after the single legacy answer has been resolved.
- Ignore failed, negative, non-number and nonfinite source answers; floor finite nonnegative
  additions. `_ComposeCount(base, legacyAnswer, sources, ply, slot, itemId)` is the pure seam.
- Stockpile contributes +1 to each finite lethal or tactical entry, within its resource limit. A spend before the
  deferred grant remains a deficit. Repeated identical grants, weapon switches or selecting a
  different class midlife do not refill spent counts. Cached count and grenade ammo remain
  authoritative. Removing a source does not take back already-granted uses or grant more.
- A perk unregisters its source on unequip. Source ownership is separate from equipment
  instance lifetime, so spawn hook order cannot accidentally discard an equipped source.

Tests: `equipment_count_sources.lua`; the existing grenade inventory/cooking cases are unchanged.

## Keys

`pw_equipment_use` handles ordinary weapon-less equipment only. The client sends exactly two bits, the one-based index in
`PW.Equipment.Slots`. `PW.Net.Receive` uses the equipment module as owner, phase `LIVE`, `who = "any"`,
rate 4 and `maxLen = 1`. Invalid bit lengths or unknown slot indices are ignored. The server checks the current
life, charge and cooldown before spending, and never throws a grenade through this message.

Keys (client): the default physical keys are the client ConVars `pw_key_lethal` (default `g`) and `pw_key_tactical`
(default `4`), saved with the player's settings; a key name is anything `input.GetKeyCode` takes. The console commands
`pw_lethal` and `pw_tactical` do the same for players who bind keys themselves (`bind x pw_tactical`); the gamepad
d-pad down and left run them. These are positions, not category cycling. A press in `LIVE` selects a usable owned
SWEP (`input.SelectWeapon`), never throws, or sends an exact weapon-less use request without switching weapons.
The weapon wheel and bumpers still reach grenades. The equipment keyboard handler swallows the engine bind only
when an action is available; see [gamepad input](ui.md#gamepad-buttons-in-a-match) for d-pad routing.

HUD element `equipment` (`hud/equipment.lua`, order 30, phase `LIVE`): two fixed physical rows above the ammo panel.
A row shows its current bind, item, charges (`∞` for Rock), active SWEP highlight and rounded-up Restock seconds if
due. An absent row is not drawn; a spent, unselected row is dimmed.

## `PW.Throw` and `PW.Throwables`

`PW.Throw(ply, entClass, opts?)` (server; the same function as `PW.Throwables.Throw`) spawns `entClass` from the eye along
the aim with physics and runs the fuse. It returns the entity, or `nil` when `ply` is not a living player (a dead one only with `opts.drop`) or the entity
could not be made. The start point is pulled back when a wall is in the way. When the fuse ends, `opts.detonate(ent,
owner)` runs and the entity is removed.

| `PW.ThrowOptions` field | Meaning |
| --- | --- |
| `cook` | Seconds from the throw to detonation (the design's name; a bot's quick throw has no hold) |
| `fuse` | The same, used when `cook` is nil |
| `speed`, `lift`, `forward` | Throw speed along the aim, extra upward speed, spawn distance in front of the eye |
| `model`, `color` | World model and tint of the projectile |
| `detonate` | `function(ent, owner)`, run at the end of the fuse |
| `drop` | Drop at the owner's body (waist height, the body's velocity) instead of throwing from the eye; allowed for a dead owner |

Defaults (`PW.Throwables.Defaults`): speed 900 units per second along the aim plus 180 up, spawned 18 units in front of
the eye, the thrower's velocity added; fuse 3 s, clamped to 0.05 to 10 s (`minFuse`, `maxFuse`). The generic projectile is the entity
`pw_grenade` (`PW.Throwables.EntityClass`): a physics model with an owner that does not collide with it, bounce sounds
only. Live projectiles are removed without detonating at the end of the match (`PW.Throwables._RemoveAll`);
server `PW.Throwables.Revoke(owner)` removes only that owner's live projectiles, also without detonating.

| `PW.Throwables` | Contract |
| --- | --- |
| `Flash` | `{ radius = 1500, near = 300, behind = 0.2, maxTime = 4, minStrength = 0.05 }` |
| `Blind(ply, strength)` | Server. Returns whether it blinded; does nothing below `minStrength`. For a human it sends `pw_blind` and, at strength 0.5 or more, sets the ringing DSP; for everyone (bots too) it notifies `PW_Blinded` |
| `Impairment(ply, now?)` | Server. Current ordinary blind alpha from the authoritative resolved strength/start time; 0 without active status. Bot sight and firing use the same status and expiry, without changing difficulty or erasing memory |
| `ClearBlind(ply)`, `ClearBlinds()` | Server. Release one/all owned flash statuses, expiry timers, owned DSP and human overlays. Death, disconnect, round end, match end and throwables disable clean up owned state |
| `FlashAt(pos, inflictor?)` | Server. Blinds every living player within `radius` of `pos` by line of sight, angle and distance; returns how many were blinded |
| `Blinded` | Client. `{ strength, at }`: the blind being shown (strength 0 = none) and its start time |
| `_Launch`, `_Fuse`, `_FlashStrength`, `_BlindTime`, `_BlindAlpha`, `_EncodeStrength`, `_DecodeStrength` | Pure helpers (tests) |

Flash strength (`_FlashStrength(dist, dot, visible)`): 0 without line of sight (an opaque-mask trace from the flash to the
eye) or at `radius` and beyond; the distance factor is 1 inside 300 units and falls linearly to 0 at 1500; the angle
factor is 1 when the player faces the flash within 60 degrees, down to 0.2 when facing directly away. A full blind lasts
4 s (`_BlindTime` is `maxTime` times the strength); the white screen is held for the first 30 percent and then fades.

| Message | Direction | Content |
| --- | --- | --- |
| `pw_blind` | server to client | `uint(8)`: the strength times 255. The white screen is drawn in `RenderScreenspaceEffects`, not as a HUD element, so `pw_hud 0` does not remove it |

## Hook `PW_Blinded`

`PW_Blinded(ply, strength, seconds)`: notification (`PW.Notify`), server. Fired by `PW.Throwables.Blind` for every
blinded player, bots included, so the bot perception may listen. `strength` is 0..1, `seconds` is the blind duration.
Flash resistance (`PW.Stat(ply, "flash_strength", strength)`) scales strength before this notification. The resolved 8-bit strength and
its derived duration are identical for human packets and bot status. A weaker simultaneous
flash cannot shorten a stronger remaining status. Ordinary bots suppress new visual
recognition and weapon firing while impairment exceeds 0.05; legitimate old memory and
nonvisual awareness are not deleted. Difficulty parameters and recoil compensation are unchanged.

The canonical throwables `PW_RoundEnd` and `PW_MatchEnd` consumers both call the public
`ClearBlinds()` and `_RemoveAll()` owners: active flash state is not a field of the projectile
store. Human ringing DSP is marked owned only when this module actually applies DSP 35.
Weak flashes and bot status never reset unrelated DSP; a weaker replacement retains an
already-owned ringing effect until cleanup. The client overlay expiry does not write DSP.
No DSP getter, general audio mixer or unrelated audio-state restoration is introduced.

## Bots

The behaviour `throw_equipment` chooses the first eligible charged lethal position, then rechecks the exact pick
after aiming at the last known position of a recently lost enemy. Optional Heal Stim can use either tactical index;
ARC9 originals can be issued as equipment but have no autonomous bot use in this candidate. See
[bot behaviours](bots-blackboard.md).
