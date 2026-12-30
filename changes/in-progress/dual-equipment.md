# Dual equipment wildcards

Status: `in-progress`

Owner: loadout and equipment lanes. Updated 2026-12-30: native throw, Breach reselection and same-kit reissue
host observations recorded; integrated static and game gates passed. Physical controls, P2P, human HUD acceptance
and per-class gameplay verification remain open.

Recorded: 2026-12-29

Add **two mutually exclusive wildcards**: one allows two **different lethal** items and the other allows two
**different tactical** items. They replace the opposite category, never add a third item or duplicate a charge.
Preserve `05-loadout.md` d.1–5, d.11–12
and d.14: runtime grenades are inventory SWEPs, weapon-less items own their behavior, and saved classes are
portable. See [Restock](restock.md) for recharge policy and [Specialist](specialist.md) for perk lifecycle
interactions. Neither grants extra equipment picks. This plan does not authorize gameplay or design edits.

## Maintainer decisions (2026-12-29, confirmed 2026-12-30)

Each wildcard costs **one** Pick X point; each additional equipment pick costs its ordinary point separately.
Keep the deliberately generous first balance pass: Stockpile adds **one use to every finite equipped item** at grant,
including both picks of the same category. Maximum two equipment positions in every layout. See the
[loadout d.17 exceptions](../../design/05-loadout.md#L284).
Reuse the **two existing binds as positions**, not category cycling. With two tactical items the old lethal
bind (G / D-down) addresses tactical 1; the old tactical bind (4 / D-left) addresses tactical 2. A press selects
the addressed grenade or requests that exact stim. No tap/hold delay, extra buttons, modifier or automatic fallback.
Double Lethal uses lethal 1 / lethal 2 in the same order. Ordinary classes retain lethal / tactical.

## Integration candidate

- The [slot rules](../../addons/privatewar/lua/privatewar/modules/loadout/sh_slot_rules.lua) and shared repair check
  exclusive cards, distinct picks and known ammo/SWEP aliases. `PW_LoadoutGiven` passes the applied kit. Both physical
  positions use exact entries with independent charges and cooldown; selection does not spend or throw.
- The old two-bit weapon-less message and entry-one readers remain for ordinary layouts. Remapped use requires
  the current owner generation and exact position. Stale use cannot fall through to another item. The
  [equipment contract](../../docs/api/equipment.md) covers ownership, refill and optional effect rollback.
- The [ARC9 addon](../../docs/api/adapter.md#arc9-equipment-16-candidate) issues the original SWEPs for admitted
  picks. An equipment bind only selects; native controls perform the throw. Finite charge accounting includes
  reserve plus nonnegative `Clip1()`. Armed FA:S Claymore and Breach can qualify for empty selection only if the
  exact SWEP/device/entry pairing is verified; the device's engine owner can clear to `NULL` but cannot be foreign.
  Rock has no Restock or Stockpile.
  Sonar uses its original SWEP with a derived projectile, an owner-only `PW.Reveal` pulse and no native target list.
- The original ARC9 items have no autonomous bot use. Built-in Frag can be thrown by bots and optional Heal Stim
  may use either tactical index. The candidate masks `IN_GRENADE1` while any carried curated SWEP is flagged
  `IsQuickGrenade`; this does not change what the equipment position bind selects. Keyboard and controller input,
  the quick-throw path and actual detonator behavior remain separate checks.

See [historical test-first evidence](restock.md#integration-candidate), the integrated control and the final gate
results below. Native input, P2P and each mounted device's gameplay are separate verification steps.

## Integrated native evidence (2026-12-30)

- The first integrated native candidate passed `make check` and the full `make test` run: **3232 passed, 0 failed,
  1 skipped**, 331 groups, 271.623 s. The skip was the TFA conflicting-build case. These results predate further
   armed-device ownership, same-kit reissue and HUD contrast work; they are not final gates or human acceptance.
- All 18 original class offers matched on Deck server and client. An isolated matrix used `PW.Loadout.Give` and
  explicit native `ThrowGrenade` calls on the actual SWEPs with the original ARC9 hooks. All 18 were issued and
  selected; each produced one `ARC9_Hook_GrenadeThrown` and one `ARC9_Hook_GrenadeCreated` event. The ledger changed
  from 1 to 0 and set a Restock deadline for each of the 17 finite items; Rock stayed infinite without a deadline.
  This did not exercise physical key/controller throws, quick deploy, or all native effects and animations, and
  does not verify autonomous bot use.
- The native Sonar GLuaTest group passed all six cases, including guarded payload behavior, Ghost, hostile CUAV,
  and stale or unauthorized attempts. A live Double Tactical HUD probe used a Speed Stim and original Sonar via
  `pw_lethal` and `pw_tactical`. A server throw created one guarded `pw_arc9_sonar`. The
  [Specialist record](specialist.md#integration-candidate) records the synthetic score and later refill observations.
- Breach's planted entity lost its engine owner in this first probe. See the follow-up below for reselection.
  M84/GO Flashbang compatibility with Flash Guard is still unresolved. No effect, prediction, HUD contrast or P2P
  acceptance claim follows from this control.

## Follow-up listen-host observations

- Breach's planted device changed its engine owner to `NULL` roughly 0.45 s after planting. The verified pairing
  kept the armed SWEP selectable through the last sample at 7 s and rejected foreign ownership. This was a
  scripted reselection check, not a physical-input or detonation check.
- In the Frag and Rock kit, native Frag started with two in reserve and an empty clip. After the throw, it had
  one in the clip and none in reserve. After same-kit `PW.Loadout.Give`, it had one in reserve and an empty clip;
  Rock remained selectable and infinite. The equipment owner reissued only the verified remaining balance;
  the give did not restore the spent charge.
- The dark HUD backdrop was inspected on the host at 1280×720. Human acceptance, physical controls and P2P
  are still pending.

## Final integration gates (2026-12-30)

- `nix develop --command make check` exited 0. The full `nix develop --command make test` exited 0:
  **3238 passed, 0 failed, 1 skipped**, 332 groups in 287.660 s. The skip was the TFA conflicting-build case.
- Passing regressions include armed-device ownership, same-kit native reissue, the HUD backdrop, Sonar and S&D.
  The run verified that GLuaTest restored five match ConVars. This is not human acceptance or performance evidence.

## Historical evidence and dependencies at `3eea3bf`

- The [Perk 2 Greed declaration](../../addons/privatewar/lua/privatewar/wildcards/perk2_greed.lua#L1-L10)
  already sets `count` and `distinct` on an existing slot; [shared validation](../../addons/privatewar/lua/privatewar/modules/loadout/shared.lua)
  rejected duplicate ids. [Class repair](../../addons/privatewar/lua/privatewar/modules/loadout/sh_classes_repair.lua)
  did not check `distinct`; it also applied transforms before repairing wildcard picks.
  A locked but installed wildcard can therefore shape repair even though it will not survive it. The trusted
  [Give path](../../addons/privatewar/lua/privatewar/modules/loadout/init.lua#L154-L194) deduplicates distinct
  lists before notifying owners, but only gives weapon-kind slots itself.
- The [class codec](../../addons/privatewar/lua/privatewar/modules/loadout/sh_classes.lua#L82-L121) carries ordered
  item lists already, with 3 bits per item count field. Keep the existing JSON and class upload/state messages.
  The [editor model](../../addons/privatewar/lua/privatewar/modules/loadout_ui/sh_editor.lua#L163-L239) already
  builds numbered rows and marks a sibling's id `PICKED`; [normalization](../../addons/privatewar/lua/privatewar/modules/loadout_ui/sh_editor.lua#L254-L313)
  compacts picks and trims a slot when its allowance shrinks. Server repair and explicit editor saves are distinct:
  a server with an item/addon unavailable must not overwrite the client's stored class.
- [Equipment spawn](../../addons/privatewar/lua/privatewar/modules/equipment/init.lua#L104-L136) takes only the
  first item of each slot. The [client input](../../addons/privatewar/lua/privatewar/modules/equipment/cl_init.lua#L36-L79)
  and [server receiver/release](../../addons/privatewar/lua/privatewar/modules/equipment/init.lua#L186-L216) target
  a slot rather than a specific entry. SWEP cook lookup uses the class's `PWSlot` as the exact
  [item selector](../../addons/privatewar/gamemodes/privatewar/entities/weapons/weapon_pw_grenade.lua#L56-L72);
  delayed return and death drop make the [same assumption](../../addons/privatewar/lua/privatewar/modules/equipment/sv_grenades.lua#L83-L99).
  Grenade ammo is keyed by engine ammo type per player, not by loadout entry.
- Core ships only [Frag](../../addons/privatewar/lua/privatewar/equipment/frag.lua#L1) as lethal and
  [Flash](../../addons/privatewar/lua/privatewar/equipment/flash.lua#L1) as tactical; each optional
  [stim](../../docs/api/stims.md#settings-and-items) is a different weapon-less tactical item. Two usable lethal
  choices require a second supported lethal from a mounted addon or a separately approved content task. Do not
  fake a second lethal by registering a second id for the same SWEP/ammo. Use test fixtures for both distinct
  grenade classes and shared-resource rejection until real supported content is mounted.

## Implementation plan and remaining checks

1. **Allow and repair picks.** Add two `WILDCARD` definitions, each with a guarded/scratch `ModifySlots` that sets
   the existing category slot to two and `distinct = true` while leaving its category filter intact. Compare
   canonical registry ids within the category, not localized names, charges or base class. Zero or one item is
   valid; no implicit duplicate for an empty row. Removing row one promotes row two only in the draft/repair.
   Disable the opposite category in the effective layout. Reject both cards together in either order before
   applying transforms. For stored-class repair keep the first legal card, report the conflict and remove
   displaced picks from the effective copy only. One card leaves one of the [two wildcard positions](../../docs/api/loadout.md#wildcards)
   available for Greed or Specialist. Keep single
   values and compact ordered arrays under `lethal`/`tactical`; no new declared slot ids, wildcard capacity, default
   classes or serializer widths. Use normal item prices and `PW_LoadoutCost`. Repair eligible wildcard picks first,
   then compute effective slots from survivors; keep the first legal unique pick(s) in submitted order and report
   duplicate/excess/missing/disabled/locked/wrong-category removals. Avoid broad changes to legacy wildcard
   policy; final over-budget and playlist-unavailable classes still show N/A, not auto-trimmed to budget.
   Cover clean class upload, preset copy, addons on/off, server repair reports and explicit editor normalization.
2. **Give and track exact entries.** Make the equipment owner consume the actual applied loadout on
   `PW_LoadoutGiven` (not a fresh resolution that might name a different mode/class). Respect the spawn/first-grant
   lifecycle and `PW_CanUseLoadoutKind` for equipment and wildcard allowance. Validate capacity, category and
   resource identity even for trusted/mode inputs; invalid optional content should not leave a usable ghost entry.
   Use bounded stable `(category, position)` keys for that applied generation, one instance, count and cooldown
   per pick; repair may compact before grant, but do not reindex a living generation on disable. Repeated grant of
   the same applied entries mirrors remaining counts, not initial counts. True replacement/revoke ends old effects,
   clears owned ammo/weapon and invalidates queued grant/return actions before applying another set. Preserve
   scoped weapon-playlist rules, no replacement of the ordinary weapon Give path.
3. **Separate selection and spend.** Map an owned grenade SWEP/class back to the exact equipped entry on both
   realms (`PWSlot` can remain category metadata for legacy subclasses). Validate ownership, current entry/class,
   ammo and role on release, auto-return and death drop. Preserve select-only grenade keys, cooking/holster cancel,
   death drop, 0.5-second empty return to the last ordinary weapon, wheel/bumpers and existing attribution. Refuse
   pairs whose SWEP class **or ammo type** aliases; prefer an explicit validation/repair reason when metadata is
   available and fail closed on later native grant failures. Verify optional addon SWEP/ammo registration order and
   pickup allowlisting; never mutate third-party SWEP definitions. Weapon-less items invoke only the exact selected
   instance through validated use, without a weapon switch. A flash plus stim must not trigger the stim when the
   intent was to select a grenade, including with a spent first item or while a grenade is cooking.
4. **Keep control and addon contracts explicit.** Leave keyboard G/4, commands `pw_lethal`/`pw_tactical` and
   [gamepad D-down/D-left](../../addons/privatewar/lua/privatewar/modules/ui_kit/sh_gamepad.lua#L21-L30) behavior
   unchanged for ordinary classes. Resolve a physical bind against the current applied layout, not its old label.
   The server independently resolves the same position and generation. Preserve the legacy two-bit
   weapon-less request for ordinary layouts only. For both remapped positions add a bounded, versioned request
   (not a change that reinterprets old invalid indices); enforce exact message length, owner, rate, `LIVE`, alive,
   current entry/generation, cooldown and role. Reject stale requests across layout changes using an
   owner-issued generation token in the new path, not a client item id or client charge/count claim. Serverside
   requests never throw grenades. Keep one input dispatch path per physical press; do not swallow flashlight, weapon
   cycling, navigation or another engine bind when the alternate action is unavailable.
5. **Integrate modifiers, bots and HUD.** Preserve legacy one-argument category address in `Item/Count/Use` as the
   first entry (not a sum or automatic fallback); add an optional index to readers and an explicit indexed `Use`
   seam without reordering the old `Use(ply, slot, use?)` arguments. Offer bounded read-only enumeration/readiness
   for owners and bots, not writable instances. Inventory uses the legacy first-answer count modifier then sorted
   additive sources once per entry; add optional trailing entry metadata in count callbacks, and explicitly adapt
   built-in Stockpile once per equipped entry. Do not reuse a stim instance or make core depend on the addon.
   [Bot facts](../../addons/privatewar/lua/privatewar/modules/bots_tactics/init.lua#L143-L175) now include indexed
   picks. Choose an eligible charged throwable or Heal Stim by exact index, recheck immediately before
   spending, and retain prior ranking/knowledge/cooldown policy. Speed/Armor/Flash do not gain new bot tactics.
   Bot class selection uses ordinary match validation, not human progression, and must remain valid without stims.
   Extend [equipment HUD](../../addons/privatewar/lua/privatewar/hud/equipment.lua#L122-L145) to show each equipped
   item's charge, selection and actual input hint; keep positions stable and use cached text. Coordinate the fixed
   [stim HUD anchor](../../addons/privatewar-stims/lua/privatewar/hud/stims.lua#L1-L6) against both equipment rows.

The shared delta belongs to loadout/equipment, UI/input and bot/addon owners; orchestrator freezes the changed
[loadout](../../docs/api/loadout.md), [equipment](../../docs/api/equipment.md), [UI](../../docs/api/ui.md),
[bots](../../docs/api/bots-blackboard.md) and [stim](../../docs/api/stims.md) contracts and matching LuaCATS types.
The original category NW2 keys still mirror entry one; a separate bounded projection carries both positions to the owner.
Align this entry identity with Restock before either branch introduces a competing equipment store.

## Mounted equipment inventory and integration

Approved 2026-12-30: integrate **all 18 ARC9 items listed below**, including Rock, mines, C4 and Sonar, with
balance tuning deferred. The subsequent clarification calls for genuine equipped ARC9 SWEPs on spawn (no PW
wrappers), native Rock with infinite use, and the owner-only Sonar detonation described above. Include applicable
MW Base and TFA items when available; none are implemented here. A weapon list entry is not an equipment definition.

**Mounted metadata cross-check:** all 18 confirmed sources matched between server and client. All 18 `ShootEnt`
classes were registered and their models were present. The native `Ammo` field accounted for 17 unique values plus
FA:S Claymore's `slam`; only Rock reported infinite ammo. The candidate checks those original resources and rejects
simultaneous reserve aliases. These are source observations, not proof of debit, prediction or gameplay.

**Deck registry check, 2026-12-30:** restored a clean local `origin/main` (`3eea3bf`) including integrations
and dev bridge. The locked fresh run reached `gm_construct` / `privatewar` with both realms ready, completed
the server probe and exited normally. The game was stopped again; the requested build remains installed.
Inspected `weapons.GetList()` with inherited definitions, ancestry, flags, hold type, names and PW catalog kind.
No weapon was issued or fired. These are mounted server candidates, not proof of equipment or client compatibility.

- ARC9: **18** spawnable non-admin `arc9_base_nade` subclasses with `Throwable` and PW kind `throwable`.
  Five `arc9_fas_` suffixes: `claymore`, `flare`, `m18`, `m67`, `m84`. Thirteen `arc9_go_nade_` suffixes:
  `breach`, `c4`, `claymores`, `decoy`, `flashbang`, `frag`, `incendiary`, `landmines`, `mines`, `molotov`,
  `rock`, `smoke`, `sonar`. The FAS Claymore was not identified by the previous ammo-name list. All 18 returned
  empty `Primary.Ammo` strings in that probe; ARC9's native `Ammo` field above is separate. Test deployed charges,
  mines, remote actions and information effects separately from throws.
- TFA: only non-spawnable `tfa_nade_base` and `tfa_cssnade_base` matched the grenade flag. No concrete grenade
  was identified. MW Base: no standalone lethal or tactical candidate identified among 40 `mg_base` descendants
  or by the wider metadata scan. These negatives apply to this session and detection method, not all Workshop packs.

**Deck preflight, 2026-12-29:** an authorized fresh `gm_construct` session reported that the `privatewar`
gamemode was not found. Server bridge readiness timed out at boot (240 s shared budget, wrapper exit 124);
the inventory probe never ran. No deployment. The owned process was closed and the stopped state verified.
Startup output exposed 17 distinct ARC9 equipment-related **ammo names**, not 17 confirmed usable SWEPs:
GO C4, incendiary, flashbang, decoy, mines, claymores, smoke, sonar, Molotov, rock, frag, breach and landmines;
FAS M84, flare, M67 and M18. Treat these as additional search leads only. No MW Base or TFA inventory verdict.
Verify the installed gamemode and dev bridge with permission before retrying; do not infer missing packs from
an unavailable observer. Keep console artifacts private.

| Base | Current evidence | First check |
| --- | --- | --- |
| MW Base | [Discovery](../../addons/privatewar-mwbase/lua/privatewar/weapon_adapters/mwbase/shared.lua#L25-L40) filters `mg_base` and `Customization`; [classification](../../addons/privatewar-mwbase/lua/privatewar/modules/mwbase/shared.lua#L112-L124) has no throwable branch. | Check mounted packs outside the gun filter as well. Grenade key names or explosion effects do not prove standalone usable items. |
| ARC9 | [Equipment profiles](../../addons/privatewar-arc9/lua/privatewar/modules/arc9/sh_equipment.lua#L5-L28) classify each reviewed source; the ordinary classifier is not the equipment admission list. | Verify availability, effects, lethal/tactical category and whether each is thrown or deployed. |
| TFA | [Rules](../../addons/privatewar-tfa/lua/privatewar/modules/tfa/sh_rules.lua#L79-L95) recognize `IsGrenade`; [adapter research](../../notes/08-weapon-adapters.md#L322) warns of removal on empty. | Enumerate concrete subclasses and test final use, return, reissue and independent ammo. |

1. With renewed permission and a free Deck, announce launch/map/artifacts, use locked Nix readiness and server/client
   eval to cross-check the server inventory against client availability. Compare public class/base metadata, spawnability, ammo,
   projectile, cook/release and effect types against each adapter's list; include non-gun families. No mass spawning,
   copied addon code/assets or raw dumps in git. Record supported, absent and unresolved classes per pack with reasons.
2. Add optional equipment providers in the owning integration addons using public APIs. Stable source-qualified
   ids, explicit category and resource semantics, server ownership and availability checks; never trust client
   classification. Exclude non-items (abstract bases, admin tools, underbarrel fire modes). Surface unsupported
   devices as gaps to resolve, not silently substituted Frag. For finite originals verify exactly one native debit,
   one committed equipment spend and the expected effects; test Rock separately without a finite debit. Check that
   ordinary gun resupply, unrestricted pickup and third-party definition mutation remain excluded. Use the
   [shared refill boundary](restock.md#shared-refill-boundary-maintainer-request-2026-12-29).
3. Verify each family separately, then mixed pairs across bases, missing peers and absent addons. Check slot/budget,
   death while primed, cancellation, last charge, Stockpile, depleted weapon restoration, attribution, autonomous
   bot exclusion and controller conflicts. Require a per-class result for all 18: category, selection, actual use,
   resource accounting, effects, cleanup and optional-content fallback. For M84 and GO Flashbang, native effects
   bypass the PW flash path in the candidate; Flash Guard and flash-policy compatibility are unresolved and no
   exception was approved. For Sonar, verify that only the eligible owner gets a pulse, Ghost/CUAV still veto it,
   and the native target-list path does not run, including on revocation before detonation. Report unsupported
   items as outstanding; one working pair does not complete the integration.

## Editor and compatibility checks

- **Availability:** no global Pick 10 change. An eight-point class swapping a one-point tactical for a one-point
  second lethal reaches nine with the card, not ten. Never charge for the displaced pick. Preview the replacement
  and budget before saving. Recommend an unavailable reason if fewer than two legal items exist. See
  [Pick 10 budget research](../planned/pick-10-budget-research.md) for separate balance evidence.
- **Positions:** test all three mappings, empty positions and both grenade/stim orders, rebinding, stale packets
  on layout change and correct HUD glyphs. Keep bot validation identical. Never silently delete a saved item.
- **Other modifiers:** preserve first-answer plus additive composition; document whether category-only third-party
  callbacks affect both entries. Earned Specialist Stockpile immediately grants +1 charge and +1 maximum per
  finite equipped item within its cap, once. Restock replenishes eligible items independently every 30 seconds
  after consumption.

## Tests and acceptance

- GLuaTest first: each wildcard grants only its own second pick, mutual exclusion, distinct/alias/count/filter
  checks, duplicate wildcard, unmounted/disabled/locked wildcard and items, deterministic repair on removal and
  original storage untouched, over-budget N/A, precedence of playlist restrictions, legacy round trip and upgraded
  JSON/upload/state array round trips, editor rows/options/normalization and cost meter. Use the
  [mandatory map](../../docs/agent-test-map.md#wildcards) including T-4.1/T-4.2/T-4.3/T-4.7 and preserve T-4.4,
  T-4.5, T-5.13, T-11.4, T-11.17 and T-11.20.
- Test Stockpile with both picks (each gets exactly +1, including a multi-charge stim), no repeat on reissue.
  Test Perk 1 Greed plus one dual card with Restock and Stockpile on both items. Repeat with one dual card
  and Specialist earning Stockpile. Reject any third equipment item, including trusted mode and bot inputs.
- Native smoke: two different SWEPs and mixed Flash/Heal plus two weapon-less stims when mounted; distinct
  ammo/cooldown/effects, empty first does not consume second, malformed/legacy requests and grenade refusal,
  role/death/round/reload/disable cleanup, last-held/generation-safe return including deferred bot holster, and
  bot class/spend of an eligible second item through the same path. Regress single-item and no-addon sessions.
- Candidate source includes `pw16_native_supply.lua`, `pw16_arc9_equipment.lua` and `pw16_sonar.lua` for original
  grants, alias checks, Rock HUD, ARC9 admission and one conditional mounted frag throw, plus guarded Sonar cases.
  Their presence is not proof of all 18 devices' gameplay, native input/prediction or P2P.
- Manual acceptance, after authorization: save/reopen on host and another server with an addon absent, switch
  keyboard/gamepad bindings incl. Steam Deck at 720p and Desktop, select each entry with/without ammo, verify no
  throw on key selection and no accidental injection, verify readable two-row HUD alongside active stims/streaks/
  XP, and observe one bot using a second legitimate item. Run ordinary implementation gates separately from
   human approval. Mounted metadata is not a gameplay or acceptance pass.
