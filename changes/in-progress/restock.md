# Restock: regenerate equipment charges

Status: `in-progress`

Owner: equipment lane. Updated 2026-12-30: integrated static and game gates passed; human acceptance pending.

Recorded: 2026-12-29

Add **Restock** as a tier 1 perk that restores equipment charges, not weapon reserves, health or streaks.
The approved midlife refill and earned Stockpile bonus are narrow exceptions to `05-loadout.md` d.11 and d.16.
See [loadout d.17](../../design/05-loadout.md#L284) for the approved revision.
See [Dual equipment](dual-equipment.md) for two different items in one category and [Specialist](specialist.md)
for temporary access to perks. Neither feature is needed for a single-item Restock release.

## Integration candidate

- The [equipment owner](../../addons/privatewar/lua/privatewar/modules/equipment/sv_inventory.lua) separates
  remaining charges from capacity. The [refill transaction](../../addons/privatewar/lua/privatewar/modules/equipment/sv_refill.lua)
  binds exact entry references and one-shot receipts to a live, exact owner instance. Only a committed positive
  grant publishes or notifies. `OnUse` can supply an optional effect rollback on a failed spend.
- The [Restock scheduler](../../addons/privatewar/lua/privatewar/modules/equipment/sv_restock.lua) arms one 30 s
  timer per depleted eligible entry, pauses intro time, and retires on invalidation. Earned Restock starts a fresh
  interval on an existing deficit; earned Stockpile increments both current and maximum within the resource cap.
  Frag, Flash, installed stims and admitted finite original ARC9 SWEPs opt in; no ordinary resupply path is added.
  Native Rock remains infinite and opts out of both Restock and Stockpile. ARC9 spends its own finite charges;
  the equipment owner observes the exact decrease in reserve plus nonnegative `Clip1()` and can restore the original
  disposable on a valid refill receipt.
- Physical position HUD rows publish absolute deadlines to the owner only and display rounded seconds, not a
  separate `+1` animation. See [equipment](../../docs/api/equipment.md) and [dual equipment](dual-equipment.md).

Shared integration evidence: first test-first run **3134 passed / 77 failed / 1 skipped**, including fixture issues.
A clean runtime baseline with fixed new tests gave **3135 passed / 76 failed / 1 skipped**, with **0 empty suites**.
The first partial integration was not green. These results precede the native SWEP revision and are not final gate
results or human acceptance.

In the [first integrated native control](dual-equipment.md#integrated-native-evidence-2026-12-30), all 17 finite
ARC9 SWEPs set a deadline after a one-charge spend, and Rock set none. The live Double Tactical probe also observed
independent refills of Speed Stim and Sonar after an earned Stockpile increment. This does not verify later revisions
or restoration of every native disposable after depletion.

The [same-kit reissue probe](dual-equipment.md#follow-up-listen-host-observations) separately observed native Frag
remain at one charge after spending one of two. `PW.Loadout.Give` is not a refill: equipment captures the exact
charged SWEP before stripping and uses a verified grant to mirror the remaining balance for the same entry.
The [final integration gates](dual-equipment.md#final-integration-gates-2026-12-30) include the reissue regression.

## Historical behavior at `3eea3bf`

- [WeaponAmmo.Resupply](../../addons/privatewar/lua/privatewar/modules/weapons_ammo/sv_resupply.lua#L14-L42)
  deliberately rejects `PWGrenade` and equipment ammo types. [Scavenger](../../addons/privatewar/lua/privatewar/perks/scavenger.lua#L13)
  uses that reserve path; the [supply cache](../../addons/privatewar/lua/privatewar/modules/support_devices/sv_effects.lua#L28-L55)
  further restricts it to catalogued guns. Neither updates equipment entries or weapon-less stims. Keep those
  exclusions and test that neither path can shorten Restock or obtain utility by spending a cache receipt.
- [Perk 1 Greed](../../addons/privatewar/lua/privatewar/wildcards/perk_greed.lua#L6-L10) can already pair Stockpile
  with another tier-one perk. It increments count without setting `distinct`; enforce one Restock source per owner
  even on duplicate input, not a second scheduler. Do not silently change existing Greed rules.
- The equipment owner stores one entry per slot. Spawn builds instances and publishes initial charges;
  `PW_LoadoutGiven` schedules a guarded grant after perk setup. The first grant resolves `PW_EquipmentCount`
  (legacy first answer) and sorted additive sources into the same `count` field later spent; there is no separate
  capacity. See the [equipment store](../../addons/privatewar/lua/privatewar/modules/equipment/init.lua),
  [grenade glue](../../addons/privatewar/lua/privatewar/modules/equipment/sv_grenades.lua),
  [count composition](../../addons/privatewar/lua/privatewar/modules/equipment/sh_counts.lua#L12-L27) and
  [Stockpile](../../addons/privatewar/lua/privatewar/perks/stockpile.lua#L1-L16). `Stockpile` adds one lethal and
  one tactical use on the first grant, not on re-grant. With dual equipment the approved bonus is one per item;
  Restock can recover that bonus. Built-in grenade ammo definitions have `maxcarry = 9`;
   legacy count normalization
  is not itself a finite, hardware-aware cap.
- Server spend and input converge
  at `_Spend` for human SWEP release, direct bot throw and weapon-less use. Grenade SWEP selection/cook by itself
  spends nothing; death drop
  deliberately calls `OnUse` outside `_Spend`. A stim can decline at full health/armor or during its own effect;
  see [heal](../../addons/privatewar-stims/lua/privatewar/equipment/stim_heal.lua#L47-L69) and
  [stim API](../../docs/api/stims.md#settings-and-items). `PW.Call` can return nil on failure as well as on ordinary
  success; verify the exact live instance and generation again after `OnUse` before treating a spend as committed.
- Cleanup distinguishes clearing
  entries from revoking weapons/projectiles. Equipment clears on death/disconnect/match end, and revokes on round
  prepare; [S&D also revokes on round end](../../addons/privatewar/lua/privatewar/modes/snd.lua#L241-L251). The
  equipment store survives reload and has no equipment-side `PW_EntityDisabled` observer here. Perks already have
  [exact-definition and module cleanup](../../addons/privatewar/lua/privatewar/modules/perks/sv_effects.lua#L33);
  same-life `PW_LoadoutGiven` refreshes perks, but equipment re-grants its existing entries, not the payload's new items.

## Shared refill boundary (maintainer request, 2026-12-29)

Refactor equipment replenishment for multiple sources, not a Restock-only mutation. Security is a release
condition. This approves the direction, not a rule for any source. No automatic refill from ammo pickups,
Scavenger, supply caches or arbitrary addons. Keep the existing spawn grant separate from restoring spent uses.

1. **Authority.** Equipment owns the only write path. Proposed server-only contract: register a trusted source
   with its module/instance owner and bounded policy, return a scoped handle with `TryRestore` and `Retire`.
   Bind a request to an equipment-issued entry reference (owner, life, round, loadout generation, slot, position,
   item), source instance and server-issued opportunity. No client refill RPC, amount, source id, deadline or
   entitlement. Client use messages can request ordinary use only. An arbitrary string or possession of a slot
   is not authorization. Server Lua addons share trust; this is not isolation from malicious server code.
2. **Admission.** Default deny. Check active registered owner, source entitlement and source-specific evidence
   (e.g. due Restock deadline, or a future verified in-range device receipt), current identity, active match,
   role, living non-observer, exact equipped item, opt-in resource type and finite positive integral policy limits.
   Re-resolve after callbacks. Reject stale/foreign handles, disabled sources, missing slots and malformed amounts;
   clamp to missing capacity. The refill API cannot raise capacity, reset cooldowns or equip new items.
3. **Accounting.** Serialize per entry, guard reentrancy, deduplicate opportunities in bounded source-owned state,
   and define a stable order for simultaneous sources. Recheck remaining room at commit. Return actual delta and
   a typed reason; charge a provider only for a committed positive grant. No saved credit for full inventory.
   Stage any grenade restoration, verify owned SWEP and ammo mirror, roll back partial failure without overwriting
   newer state. Publish once after commit, then notify. Never deserialize live balances, handles or timers from
   class saves. Retire on owner/entry invalidation; no catch-up after reconnect or reload.
4. **Tests before consumers.** A second synthetic server provider must restore a spent stim and grenade without
   Restock. Cover spoofed use/replayed requests, bot/human parity, another owner, expired generation, disable in
   callback, recursion, duplicate and simultaneous sources at cap, zero/negative/fractional/NaN/infinite values,
   loss of SWEP, mirror failure and cleanup. Assert no gain, receipt debit, effect replay or publication on denial;
   a successful grant never exceeds capacity. Freeze the API and types with the orchestrator before wiring Restock.

## Approved rules (2026-12-30)

Each eligible finite equipped item independently recovers **one charge every 30 seconds after successful consumption** up to
its effective starting maximum including Stockpile. No spawn wave, shared queue or per-category throttle. Two
items spent together both recover at 30 s; spends at 0 and 5 s recover at 30 and 35 s even within one category.

Schedule one deadline per depleted entry. Further spends do not postpone it; if still short after a grant,
schedule another full interval. No catch-up bursts, banking at full, timer from failed use or double grant when
another source fills the last deficit. For Specialist acquisition with a prior deficit, propose starting a fresh
interval without instant recovery. A late Stockpile grant increases remaining and maximum by one together, so
it preserves any deficit and pending deadline. Example: 0/1 becomes 1/2 immediately, then 2/2 at the original due time.

## Implementation plan and remaining checks

1. **Make grants explicit in the equipment owner.** Cache a finite initial capacity separately from remaining
   charges. Track the once-only Specialist Stockpile increment separately, never by rerunning spawn modifiers.
   Test the first-grant ordering gap: spending unarmed must not be
   undone by the deferred grant. Arm Restock only after a committed PW spend or a confirmed one-unit native debit
   on the current entry. Refusal, error, failed constructor, stale entry, holster cancel and PW death drop do not arm it.
   Refilling clamps `remaining + delta` to capacity, preserves the last-use cooldown and active effect/cook, and
   publishes count and ammo together. If a spent SWEP is missing, restore it only through the equipment-owned grant
   path for that exact entry and only on success; do not auto-select, resurrect removed inventory or re-apply perks.
2. **Own schedule and teardown.** Put a pure deadline/amount resolver under the equipment owner; use a bounded
   owner/entry scheduler or one owned wake-up per relevant owner, not a per-frame player scan. Bind each wake-up to
   the exact life, applied equipment identity, round and Restock instance; validate `LIVE`, alive, equipment/role
   permission, valid definitions and the combat gate before any mutation. Do not grant during intro, intermission
   or to spectators. Proposed freeze handling: pause the remaining interval until playable;
   never grant in the gate or backfill. Cancel deadlines and their presentation immediately on death, disconnect,
   round end/preparation, match end/abort, role revocation, genuine applied equipment replacement, perk or module
   disable, and reload/removal. Selecting a different saved class for next spawn or re-giving unchanged equipment
   must not refill the living player's inventory or duplicate timers. Distinguish an ordinary repeated give from a
   genuine mode-driven replacement; test both and preserve cooked death drops and live-projectile ownership.
   Perk-only removal (including Specialist expiry) stops future restores without taking back already restored
   charges. Definition/module cleanup is retirement only and re-enabling does not revive old state.
3. **Expose only what consumers need.** Document and annotate proposed changes in [equipment](../../docs/api/equipment.md)
   and [perks](../../docs/api/perks.md): existing `Count/Item/Use` semantics and legacy count hook unchanged; a
    read-only capacity/deadline view and scoped source lifecycle as above; no public arbitrary ammo
   setter or private-store access by perks/addons. If a spend notification is needed, emit it after commit with
   stable entry identity, not as a permission hook. Restock uses equip/unequip, not a flag that follows class previews.
   If Specialist grants it midlife, document acquisition/revocation semantics jointly; late acquisition cannot
   resnapshot spawn count modifiers. Dual equipment should reuse the same entry-level spend/grant seam, not a
    second recharge implementation. Keep deadlines in server memory only; persist just the class perk id. Propose
    explicit recharge eligibility for finite charge items (opt in Frag, Flash and installed stims); absent entries,
    toggles, deployables and custom resources default out unless their owner declares safe capacity and restoration.
    Never replay `OnUse`, extend a running stim or spawn a projectile on recharge.
4. **Ship UI and bot parity.** Extend the existing [equipment HUD](../../addons/privatewar/lua/privatewar/hud/equipment.lua#L122-L145)
   with owner-only changed deadlines, local time-to-next-charge and an honest description in the perk picker;
    do not send countdown ticks. Try a rounded seconds label beside the item plus a short `+1` on confirmed grant,
    not color alone; compare with a progress ring at 1280x800. No extra bind. Do not show a timer on full/absent
    entries, after cleanup or for a spectated enemy.
   Keep cached text and layout clear of weapon ammo, streaks, XP and [stim effects](../../docs/api/stims.md#library).
   Bots gain the same counts and timing and use the ordinary equipment API; first release needs no new throw/heal
    tactics or privileged readiness. [Bot facts](../../addons/privatewar/lua/privatewar/modules/bots_tactics/init.lua#L143-L175)
   already sample remaining charges; keep existing behavior rank and cooldown rules.

## Tests and acceptance

- GLuaTest first: fake-clock scheduling for the approved trigger, exact expiry, repeated spend, full/zero-capacity,
  no catch-up, independent same-category timers, simultaneous grants and effective cap; two owners; refused/failed/reentrant uses, stale
  callbacks, and disable/reload/role/round/death/class cleanup under different listener order. Assert actual grant
  result, timer count and publication, not only a predicate. Use a controllable clock instead of real-time waits.
- Native smoke: stocked frag/flash and an optional stim; weapon ammo and charges match before/after replenish,
  firing/release and empty weapon return unchanged, no free stim on rejected use, bot can use a restored charge.
  Verify original ARC9 disposable re-grant and reserve mirroring without selection, duplicate ammo or replaying
  effects; there is no timer or finite debit for Rock. Same-life reissue must not restore a depleted original.
  Preserve [T-4.4/T-4.5](../../TASKS.md#mandatory-test-cases), T-11.4, T-11.17 and
  [T-11.20](../../TASKS.md#t-1120-tactical-stims), including `equipment_count_sources.lua`, `grenades_inventory.lua`,
  `role_policy.lua` and the optional-addon suites in the [test map](../../docs/agent-test-map.md#tactical-stims-t-1120).
- Manual acceptance after authorization: Steam Deck at 720p and desktop, keyboard/controller, host and remote
  owner, Flash and stim HUD, spend before/after the boundary, die or change class just before refill, round transition
  and both perks together if legal. Compare actual cadence and grenade/stim volume with and without Restock on the
  same playlist. Runtime gates and human acceptance are separate; nothing in this record has been playtested.
