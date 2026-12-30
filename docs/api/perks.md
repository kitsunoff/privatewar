# Perks API: the `perks` kind, slots, `PW.Stat`

Status: added after T-4.4 (2026-11-07), extended for the approved twelve-perk expansion. Read current code/types
alongside this contract; decided design takes precedence and actual conflicts must be reported.

Module `perks` (`lua/privatewar/modules/perks/`: `shared.lua` slots, group rule, multiplier chain, `PW.Stat`; `init.lua`
server state, instances and hooks; `sh_effects.lua` footstep reader and retaliation seam; `sv_effects.lua` published
effects and disable cleanup). Kind: `lua/privatewar/kinds/perks.lua`. Perks: `lua/privatewar/perks/`. Types:
`lua/privatewar/types/perks.lua`. Source decisions: `design/05-loadout.md` d.4, d.8, `design/01-extensibility.md` d.12, d.16.
It builds on `loadout.md` (slots, validation, `PW_LoadoutGiven`), `adapter.md` (`PW.SetStatMods`) and `core.md`
(`PW.Instance`, `PW.HookFor`).

## 1.6 incremental perks (integration in progress)

Per `05-loadout.md` d.17, only ordinary picks participate in spawn collection. [Specialist](streaks.md#16-specialist-contract-integration-in-progress)
grants one additional owner instance after each qualifying threshold. Check the applied plan and reject duplicates
before construction. Publish only a live instance, recompute cached stats and effects without refreshing other
perks, and remove earned instances on retirement. Server `PW.Perks.IsEarned(ply, instance)` checks exact identity,
not merely a perk id. `PW_SpecialistPerkEarned(ply, id, instance)` notifies after publication once; the equipment
owner uses this to distinguish earned Stockpile from an ordinary spawn count source and to arm earned Restock.
`PW.Perks.Get(ply)` includes active earned ids. `PerkSource = "specialist"` is installed on the earned instance
before `OnEquip`; it does not change the registry definition. Neither `OnEquip` nor the notification is an addon
grant API. Earned removal recomposes cached effects without re-equipping ordinary perks.

## Kind `perks`

One file per perk in `lua/privatewar/perks/`, class table `PERK`. Never auto-subscribed (`KIND.Subscribe = "never"`):
the module makes a per-player instance (`PW.Instance`) of every equipped perk. Enable ConVar `pw_perk_<id>_enabled`.
The registry is `PW.Registries.perks`; `PW.Perks` is the module library.

| Field | Type | Required | Meaning |
| --- | --- | --- | --- |
| `Name` | string | yes | Display name |
| `Group` | number | yes | The perk slot group it fits (1 to 3) |
| `Description` | string | no | Text for the UI |
| `Icon` | string | no | Material path for the spawn HUD; absent or invalid uses a monogram from `Name` |
| `Cost` | number | no | Pick X cost (default 1, see `loadout.md` "Pick X") |
| `Stats` | `table<string, number>` | no | Multipliers by stat id, read through `PW.Stat`; weapon keys also go to `PW.SetStatMods` |
| `Unlock` | `PW.UnlockField` | no | Unlock rule ([progression](progression.md#unlock-authority-and-entitlements)); the twelve expansion perks use level 1 |
| `SilentFootsteps` | boolean | no | Mutes the owner's stock footsteps while equipped (see "Approved expansion contract") |

Methods, all optional. The module calls the event methods only for the owner of the instance; the owner is the
first argument.

| Method | Called when |
| --- | --- |
| `PERK:OnEquip(owner)` | The instance is created (from `PW.Instance`) |
| `PERK:OnUnequip(owner)` | The instance ends (from `PW.Instance`) |
| `PERK:OnKill(owner, victim, dmg)` | The owner killed `victim` (not itself) |
| `PERK:OnDeath(owner, attacker, dmg)` | The owner died |
| `PERK:OnDamaged(owner, attacker, dmg)` | The owner took damage (after it was applied) |
| `PERK:OnDealDamage(owner, victim, dmg)` | The owner damaged `victim` (not itself) |

For any other hook, subscribe from `OnEquip` with `self:Hook(name, fn)`; it ends with the instance. `self:Timer` works
the same way (see `core.md`, instances).

`WILDCARD.Icon` is also optional and has the same material path and monogram behavior. These fields are additive;
`PW.API` is unchanged.

## Slots and the group rule

The module declares `perk1`, `perk2`, `perk3` (kind `perks`, `group` = 1, 2, 3, label `#pw.slot.perkN`), at load and
again on `PW_RegistriesLoaded`. A `PW_ValidateLoadout` listener of the module checks that every perk in a perks-kind
slot has the slot's `Group`; a mismatch rejects the loadout with a reason such as
`sleight_of_hand is a group 2 perk, slot perk1 takes group 1`. A class with a wrong-group perk is shown `N/A` with
that reason; it is not repaired. A slot declared without `group` accepts any perk.

## Stats: `PW.Stat(ply, stat, base) -> number`

Returns `base` times the cached multiplier of `stat` for the player (`base` when there is none). The multiplier of a
stat is the product of, in this order:

1. the `Stats` of the player's equipped perks;
2. the tables returned by the registered stat sources, in sorted order of source id;
3. `PW.ActiveMode.Stats`, when the active mode has a `Stats` table (mode multipliers).

Only positive finite numbers count. The product is commutative; the order only fixes iteration.

Weapon keys (`reload_time`, `draw_time`, `ads_time`, `sprint_to_fire`, `recoil`, `spread`, or the keys of
`PW.StatMods._Keys` when present) are also sent to the weapon base through `PW.SetStatMods(ply, mods)`, only when
they changed. A base honours a key only if its adapter lists it in `SupportedStatMods`. **The HL2 fallback adapter
supports no stat mods, so the stat perks (Ready Up, Sleight of Hand) have no visible effect on HL2 weapons.** Player
stats require an explicit consumer: `move_speed` applies to ordinary walk/run through
`PW.PlayerOverrides`; `fall_damage` scales the ordinary fall baseline once; `flash_strength` resolves PW flash
impairment before human packets/DSP and bot perception/aim. The original ARC9 M84 and GO Flashbang do not call that
effect path; [Flash Guard compatibility](adapter.md#arc9-equipment-16-candidate) is unresolved, not a design exception.

## `PW.Perks`

| Function | Contract |
| --- | --- |
| `PW.Perks.Get(ply) -> string[]` | Server. A copy of the ids of the player's equipped perks; empty when none |
| `PW.Perks.Refresh(ply, loadout)` | Server. Ends the old instances, makes instances for the perks in the loadout (slot order; unknown ids skipped) and recomputes the stats. Revokes instead when the module is inactive or `PW_CanUseLoadoutKind(ply, "perks")` answers false |
| `PW.Perks.Revoke(ply)` | Server. Ends the player's instances, clears the cached stats, sends empty weapon mods and republishes the effects ([role policy](role-policy.md)) |
| `PW.Perks.FootstepsAudible(ply) -> boolean` | Shared. False while an equipped perk sets `SilentFootsteps`; the client reads the NW2 bool `pw_silent_steps`; true while the module is disabled |
| `PW.Perks.StatSource(id, fn)` | Registers (or replaces) a stat source: `fn(ply)` returns a list of `table<string, number>` multiplier tables, or nothing. A source that errors is skipped. This is the hook point for the wildcards (T-4.3): the loadout module registers the source `wildcards` (see `loadout.md`, "Wildcards"). The group rule is judged by `PW.Loadout._EffectiveSlots`, so a wildcard such as `perk_greed` (second perk in `perk1`) is accepted |
| `PW.Perks.Slots` | `{ "perk1", "perk2", "perk3" }` |

## When it recomputes

Ordinary refresh follows `PW_LoadoutGiven(ply, loadout)`, fired at the end of `PW.Loadout.Give` on a LIVE spawn or
mode issue. An equal live applied kit does not re-equip its perks. A class edit applies on the next spawn.
Incremental grants and retirement recompute through the perk owner separately.
A stat source whose answer changes later is not polled; call `PW.Perks.Refresh` or give the loadout again.
Direct `Refresh` also keeps only the first occurrence of each id in effective slots that set `distinct`.

## Instance cleanup

The instances of a player end on death (`PostPlayerDeath`), disconnect (`PlayerDisconnected`), the end of the match
(`PW_MatchEnd`) and when a new loadout is given. Death, disconnect and match end also clear the cached stats and send
empty weapon mods. Hooks and timers made through `self:Hook` and `self:Timer` end with the instance.

## Sample perks

| Id | Group | Effect |
| --- | --- | --- |
| `ready_up` | 1 | `Stats = { sprint_to_fire = 0.6 }` (fire 40% sooner after sprinting) |
| `flak_jacket` | 1 | `OnEquip` hooks `EntityTakeDamage` through `self:Hook` and scales explosive damage to the owner by 0.5 |
| `sleight_of_hand` | 2 | `Stats = { reload_time = 0.65 }` (reload 35% faster) |
| `adrenaline` | 2 | `OnKill` starts a timer: 8 ticks of 0.25 s, 5 health each (40 over 2 s), capped at max health; stops when the owner dies |

The twelve expansion perks (all `Cost = 1`, `Unlock = 1`):

| Id | Group | Effect |
| --- | --- | --- |
| `fleet_foot` | 1 | `Stats = { move_speed = 1.10 }` |
| `flash_guard` | 1 | `Stats = { flash_strength = 0.5 }` |
| `soft_landing` | 1 | `Stats = { fall_damage = 0.5 }` |
| `stockpile` | 1 | One extra use and capacity per finite equipped item; earned Stockpile expands without refilling the deficit ([equipment](equipment.md)) |
| `quick_draw` | 2 | `Stats = { draw_time = 0.75 }` |
| `recoil_control` | 2 | `Stats = { recoil = 0.8 }` |
| `sightline` | 2 | `Stats = { ads_time = 0.8 }` |
| `scavenger` | 2 | Direct enemy weapon kills restore reserve ammunition |
| `continuity` | 3 | Keeps Classic streak progress through death; does not work with Specialist |
| `ghost` | 3 | Owner-only `PW_CanReveal` veto |
| `quiet_steps` | 3 | `SilentFootsteps = true` |
| `retaliation` | 3 | Reveals a direct attacker (see below) |

Presets: Assault `flak_jacket`, `sleight_of_hand`, `continuity`; Close quarters and Run and gun `ready_up`,
`sleight_of_hand`, `continuity` (see `loadout.md`).

1.6 adds `restock` (group 1, cost 1, unlock 1). It restores only opted-in equipment charges at the cadence in
[equipment](equipment.md#refill-source-handles-server-only), not weapon reserves. It never restores health/armor
or replays a stim effect. Infinite Rock is not eligible. Unequipping stops future refills without taking back
charges already restored.

## Approved expansion contract

`design/05-loadout.md` d.16 freezes all twelve additional perks, groups, costs, unlocks,
strengths and information boundaries. All twelve are implemented; their focused tests precede
runtime. Automated and manual acceptance are separate. Adrenaline now belongs to group 2; its effect is unchanged.

- New player stat consumers: `move_speed` through `PW.PlayerOverrides`, `fall_damage` once
  against the ordinary fall baseline, and `flash_strength` before flash duration/network/DSP
  and ordinary bot impairment. Arbitrary `PW.Stat` keys still do nothing without a consumer.
- `SilentFootsteps` on a perk definition is owner-local state resolved at perk refresh.
  `PW.Perks.FootstepsAudible(ply)` is the shared reader for both the predicted stock footstep
  hook and bot hearing, including direct public footstep stimuli. The resolved flag uses
  `pw_silent_steps`, changes sparsely, and resets on removal. It never filters other sounds,
  visual contacts or memory. No per-frame aggregation or player search is added.
- `PW_CanReveal(viewer, target, sourceOwner?) -> boolean?`: server question. Exactly false
  vetoes a target before any position read, packet or bot stimulus. Every `PW.Reveal` call
  follows it, not merely UAV content. Existing CUAV filtering remains independent. Ghost
  supplies an owner-only veto; disappearing from a new pulse does not delete old contacts.
- Retaliation uses direct weapon provenance from `PW.WeaponAmmo.DamageWeapon`, enemy/living
  eligibility, one event-time LOS test, a five-second cooldown and the ordinary scoped
  1.5-second `PW.Reveal` pulse. `_RetaliationEligible(facts)` is the pure eligibility seam.
- Death persistence must be sampled before either owner's cleanup runs. Streaks keep a
  per-life snapshot until the next spawn, so either `PostPlayerDeath` listener order works;
  duplicate cleanup cannot change it. `PW.Streaks.SnapshotDeath(ply)` samples an equipped
  perk lifetime; legacy persistence questions outside perk cleanup remain live queries.
  Normal next-life persistence and inventory semantics remain unchanged. Role revocation
  never becomes death persistence.
- Content/module disable must synchronously revoke owned hooks, cached/replicated state and
  player effects. Re-enable alone does not re-equip an old life. Core's
  `PW_EntityDisabled(kind, id, definition, reason)` first ends exact-definition instances;
  the perks cleanup-only observer then removes only matching owner entries and recomputes.
  A disabled perks module revokes all its owners without relying on its removed gameplay hooks.
  Direct `Refresh`/`_Recompute` calls also respect module validity. An already-ended failed
  constructor never enters the equipped-id or cached-stat lists.
- `PW.LoadoutUI.PerkDescription(definition, selectedWeaponClasses)` uses each selected
  adapter's `SupportedStatMods` to append an unsupported-key warning. Picks stay valid;
  unsupported bases do not silently become compatible. Stock-footstep/custom-sound and
  movement limitations are part of the ordinary descriptions.

Equipment contribution and ordinary reserve contracts are in [equipment](equipment.md) and
[adapter](adapter.md). New tests: `perk_candidates.lua`, `perk_knowledge.lua`,
`perk_lifecycle.lua`, `perk_player_effects.lua`, `perk_rewards.lua`, `perk_support_ui.lua`.
Existing T-4.4 and grenade/cooking, bot loadout and progression cases remain mandatory.
`perk_engine_smoke.lua` also exercises actual player-bot grenade ammo, walk/run restoration,
replicated footsteps and ordinary flash gating through the public owner APIs.

## Mandatory cases

`TASKS.md` T-4.4 (tests in `lua/tests/privatewar/perks.lua`): the group rule, the multiplier chain, owner-only events,
instance cleanup, recompute on `PW_LoadoutGiven`. Manual checks: the local manual checklist (not published), section "Perks (T-4.4)".
