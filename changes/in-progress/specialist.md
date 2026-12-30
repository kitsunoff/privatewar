# Specialist: earn perks instead of streak rewards

Status: `in-progress`

Owner: perks/streaks lane with loadout support. Updated 2026-12-30: integrated static and game gates passed;
human acceptance pending.

Recorded: 2026-12-29

Source audit: `origin/main` at `3eea3bf`.

## Maintainer decisions (2026-12-29, confirmed 2026-12-30)

- Specialist is a **one-point wildcard**, not a selector, playlist or in-match toggle. Its presence in the applied
  class replaces the three ordinary streak choices with three earnable additional perks. Removing the card restores
  ordinary streak selection. Keep spawn perks. Respect wildcard bans and the two-card limit; at most one other
  wildcard fits. No fourth perk, capstone or new reward currency.
- Pick freely across groups, including all three from one group. The server derives Specialist from the validated
  card, never a client flag. Use the existing `streaks.earn` kills/score rule, not a second accrual setting or a
  custom score-event whitelist. Continuity does not apply. Add **“Does not work with Specialist.”** to its
  localized description and surface the warning in the class editor even for an inherited default.
- Initial balance: **3 / 6 / 9 cumulative kills** in chosen order. The three deferred perk picks cost **zero**
  Pick X points for now; charge the card once (one point total), not the ordinary spawn perks' costs again.
  Score mode uses **300 / 600 / 900** cumulative points, matching the existing
  [100 points per kill fallback](../../docs/api/streaks.md#settings).
  Test 2→3, 5→6, 8→9, 299→300, 599→600, 899→900, multiple crossings in one award, no fourth grant, and
  adding three picks to a nine-point class with the card as its tenth point.

- All three picks must be distinct and different from equipped perks, including Greed picks. Same category is fine.
  Death removes every earned perk and resets Specialist progress to zero, independent of Continuity. The normal
  streak persistence path must not restore Specialist state. Earned Stockpile immediately adds one use and one
  capacity to each finite equipped item, once per life. The later native equipment clarification leaves Rock
  infinite and outside both Stockpile and Restock.

## Integration candidate

- The [loadout contract](../../docs/api/loadout.md#16-wildcard-contract-integration-in-progress) reserves an effective
  `specialist` slot for up to three ordered, free deferred perks. Validation and repair reject overlap with spawn
  perks, including Greed. An absent required module makes the card unavailable; an ordinary class stays Classic.
- The [streak owner](../../addons/privatewar/lua/privatewar/modules/streaks/sv_specialist.lua) routes approved score
  events to the applied life. Classic unused inventory is parked until a legal return; its progress does not accrue
  during Specialist. Already active streak effects are not retired solely by a track change. No Classic reward
  event is synthesized. Humans and bots share thresholds, and death clears Specialist regardless of Continuity.
- The [perk owner](../../addons/privatewar/lua/privatewar/modules/perks/sv_specialist.lua) grants and retires exact
  instances independently of ordinary effects. The owner-only HUD shows progress/units and tier states; there is no
  grant input. Classic activation remains available to eligible Classic peers. Shared reveal remains independent of
  track; retaining it also lets eligible Specialist owners use native Sonar's guarded pulse. See [streaks](../../docs/api/streaks.md).

See the [historical test-first evidence](restock.md#integration-candidate) and the
[first integrated native control](dual-equipment.md#integrated-native-evidence-2026-12-30). In the live HUD probe,
synthetic kill progress through `_OnScore` awarded Stockpile. After independent Restock refills the Double Tactical
Speed Stim and Sonar showed 3/3 and 2/2 respectively, and all three Specialist tiers showed active at 9/9.
The dark HUD backdrop was later inspected on the listen host at 1280×720. This is not a real combat earning,
physical input or P2P check, nor human acceptance. The [final integration gates](dual-equipment.md#final-integration-gates-2026-12-30)
include the HUD backdrop regression.

## Implementation defaults and remaining checks

Grant in order after the triggering event. Keep normal unlock checks; never grant for an empty position.
Measure per-life reach and active seconds at each threshold. Classic keeps unused inventory on death. Prefer parking it while the
applied track is Specialist and exposing it again only on a legal Classic return in that match, with no further
Classic progress meanwhile. Alternatively discard on track switch after a clear warning, subject to explicit
approval of the inventory exception. Test both directions, round intermission, stale activation requests and
in-flight effects; do not despawn a previously deployed team device merely to change its owner's HUD.

## Historical source audit at `3eea3bf` and implementation requirements

### Class shape, validation and budget

- [Slot validation and class resolution](../../addons/privatewar/lua/privatewar/modules/loadout/shared.lua) checked
  `distinct` only inside a slot; resolution chooses mode override, scoped/selected class, then default.
  The default contains both Continuity and UAV/CUAV/airstrike.
  [Ordinary perk group/id collection](../../addons/privatewar/lua/privatewar/modules/perks/shared.lua)
  reads every declared `perks`-kind slot; simply declaring Specialist rewards as `perks` slots would equip them at
  spawn. Use an explicit deferred purpose or separate bounded reward selection in the shared class model, still
  resolving ids and unlocks against `perks`. Do not make normal and earned copies of the same definition.
- [Wildcard expansion and trusted distinct normalization](../../addons/privatewar/lua/privatewar/modules/loadout/sh_wildcards.lua)
  only transform effective slots or deduplicate inside one slot. Keep existing equipment, attachment and ordinary
  Perk Greed effects unchanged. Other wildcards do not add, move or discount milestones; evaluate
  ordinary perks *after* wildcard expansion when checking overlap. Two distinct perks that share a stat already
  multiply; approve combinations with disproportionate effects, or exclude them explicitly rather than add a
  global cap to existing `PW.Stat`. Reject duplicate rewards and base/reward overlaps consistently in server
  validation and editor; defensively refuse a duplicate grant on trusted mode paths as well.
- [Pick X collection](../../addons/privatewar/lua/privatewar/modules/loadout/sh_budget.lua) originally skipped
  `streaks`, not generic perk picks. Make reward cost a deliberate rule shared by budget, availability, repair
  and UI; do not mislabel reward picks as Classic streaks just to get zero cost. Preserve cosmetic/attachment
  rules and over-budget N/A behavior. Review slot limits before choosing a schema: [class wire](../../addons/privatewar/lua/privatewar/modules/loadout/sh_classes.lua#L23-L34)
  allows 15 slot keys and seven ids per slot; [encoding](../../addons/privatewar/lua/privatewar/modules/loadout/sh_classes.lua#L80-L136)
  caps counts and sorts keys. Preserve approved ordering and fail visibly rather than truncating. Use an effective
  copy for mutually exclusive tracks, including fallback/borrowed classes; [repair](../../addons/privatewar/lua/privatewar/modules/loadout/sh_classes_repair.lua)
  drops unknown slots, so simply undeclaring streak slots would be destructive if applied to saved entries.
  Default old records to Classic, preserve dormant picks when switching back if approved, and never rewrite
  local classes just because a host/playlist does not support the active track.

### Earning, lifetime and perk effects

- [Classic streak rules](../../addons/privatewar/lua/privatewar/modules/streaks/shared.lua) already implement
  gain and threshold crossing; [runtime](../../addons/privatewar/lua/privatewar/modules/streaks/init.lua) feeds
  an inventory from score and keeps it on death. Refactor the streak owner to route one validated gain to exactly
  one destination, reusing `_Gain`, `_Counts` and `_Crossed`. Kills mode counts `kill` only; score mode uses
  nonnegative awarded points, including ordinary qualifying bonuses. Consume `PW_ScoreEvent`
  [after score is added](../../addons/privatewar/lua/privatewar/modules/score/init.lua#L86-L106),
  not parallel kill/score listeners. The [kill award path](../../addons/privatewar/lua/privatewar/modules/match_rules/init.lua#L178-L222)
  establishes enemy eligibility and carries `streakKill` provenance; Classic also detects synchronous
  `StreakDamage` for derived awards. A final kill/headshot or nested award must not grant twice. Score gain must
  be finite, positive and capped at the final milestone; one large award crosses each eligible milestone in
  order. Keep progress independent of XP/currency, HUD popups and medals; a grant must not retroactively affect
  the triggering kill. Exclude disallowed events, late/delayed events from a prior life, spectators, dead players,
  warmup, freeze, intermission and match teardown. LIVE alone is insufficient: [match wins](../../docs/api/modes.md#L245-L253)
  award from `PW_MatchEnd`, from which legacy listeners may still emit score events.
- [DOM](../../addons/privatewar/lua/privatewar/modes/dom.lua#L144-L149) and [KC](../../addons/privatewar/lua/privatewar/modes/kc.lua#L128-L138)
  have capture/tag events; [S&D](../../addons/privatewar/lua/privatewar/modes/snd.lua#L106-L124) awards plant and
  defuse. Use the same personal score awards as ordinary streaks. [Hardpoint](../../addons/privatewar/lua/privatewar/modules/hardpoint/init.lua#L75-L92)
  advances team state with no personal objective award. No conversion of occupancy, challenge time or team score.
- [Give](../../docs/api/loadout.md#giving-on-spawn-server) strips weapons and ammo;
  [Perks.Refresh](../../docs/api/perks.md#pwperks) ends old perks before
  re-equipping. Neither is a safe midlife grant. Give the perks owner a targeted, idempotent add/remove path
  for a named Specialist source: make one `PW.Instance`, publish it only if valid, preserve other instances,
  recompose cached weapon and player mods, and remove hooks/timers without touching weapons, health, ammo or unrelated
  sources. The Specialist owner tracks a bounded ordered plan, generation (match, round, life and applied class),
  progress and crossed/active ids. Revalidate role, generation, definition and ownership before granting; an invalid
  or failed reward stays inactive without farming retries, repeated feedback or blocking later tiers. Use the real
  applied loadout/issue, including [the staged intro activation path](../../addons/privatewar/lua/privatewar/modules/match_rules/init.lua#L284-L316),
  not a new lookup at each award or a callback guessed to run after another `PW_LoadoutGiven` listener.
- **Proposed resets:** start each life at zero; death always removes the active Specialist instances. Reset on
  a real applied class/plan or track change, even with the same chosen perk ids if the applied class changed;
  a draft edit or queued class selection does not change the live plan. Reset at `PW_RoundEnd` (including
  survivors), invalidate pending grants in `PW_RoundPreparing` before swap/reissue, and start only once the new
  life/round is playable. [Round notifications](../../addons/privatewar/lua/privatewar/modes/round_base.lua#L275-L292)
  fire `PW_RoundStart` after respawn, so it must not erase already installed eligible spawn effects. Revocation on
  role denial/conversion, team change, disconnect, match end/abort, and definition/module disable or reload
  replacement must retire state only for its owning generation; re-enable never resurrects an old grant.
  The [S&D phase policy](../../addons/privatewar/lua/privatewar/modes/snd.lua#L215-L220) already denies all loadout
  kinds at intermission; [Infection conversion](../../addons/privatewar-infection/lua/privatewar/modules/pw_infection_rules/sv_contact.lua#L32-L38)
  calls existing owners to revoke. Preserve the generic `perks` denial and synchronous perk revocation; an addon
  should not need to know the Specialist class representation to suppress it.
- **Continuity:** [the stock perk](../../addons/privatewar/lua/privatewar/perks/continuity.lua#L1-L11) answers
  `PW_StreaksPersist`; [death cleanup](../../docs/api/perks.md#approved-expansion-contract) deliberately
  snapshots before removing perk hooks. Leave Classic unchanged. Never use that perk-derived snapshot for
  Specialist, whether Continuity was equipped at spawn or earned; compare identical outcomes with and without it.
- **Equipment timing:** [Stockpile](../../addons/privatewar/lua/privatewar/perks/stockpile.lua#L1-L16) registers an
  owner-local count source; [equipment defers provisioning](../../addons/privatewar/lua/privatewar/modules/equipment/init.lua#L166-L179)
  and [resolves counts once](../../addons/privatewar/lua/privatewar/modules/equipment/sv_inventory.lua#L318-L338).
  For earned Stockpile use an equipment-owned, server-only capacity operation, separate from ordinary
  [refill](restock.md#shared-refill-boundary-maintainer-request-2026-12-29). Validate the active perk source,
  life and applied entries; deduplicate by life and perk, not callback instance. Add +1 current and +1 maximum
  within the finite resource cap even at full or empty; skip absent and infinite items. Preserve cooldown, cook,
  effects and Restock deadlines.
  Test 0/1→1/2, 1/1→2/2, dual stims, grenade ammo synchronization, duplicate notifications and death before
  commit. Never replay spawn grants or accumulate a second bonus on reissue. This seam precedes enabling Specialist.

### UI, progression, bots and compatibility

- **Class editor and progression:** replace the three streak rows in place when the wildcard is present; display
  milestone units, Pick X cost, duplicate errors, normal unlock reason and weapon-base support. The
  [editor](../../addons/privatewar/lua/privatewar/modules/loadout_ui/sh_editor.lua#L168-L207) now shows earn-mode
  thresholds, and the [picker](../../addons/privatewar/lua/privatewar/modules/loadout_ui/sh_editor.lua#L217-L239)
  checks overlap across tracks. Share the same validator/availability model with server and gamepad
  focus, including server [unlock context](../../addons/privatewar/lua/privatewar/modules/loadout/sv_classes.lua#L106-L117).
  Earned life state is not account ownership: no new unlock, receipt, progression file or postmatch level-up
  reward. Show the new track in lobby, class summary and match pause, and announce queued switches honestly.
- **HUD and input:** replace Classic inventory/selected indicators only for the active Specialist track; show
  current progress, next target and earned/active/withheld state, plus a single notification per actual unlock.
  Replicate bounded owner-only snapshots/deltas with a generation, clear stale state outside the active life and
  keep the drawing model cached. No new perk-use command or client request. [Classic input](../../docs/api/streaks.md#keys)
  uses 5/6 and D-up/D-right. [Gamepad routing](../../docs/api/ui.md#gamepad-buttons-in-a-match) leaves the streak
  buttons alone while the Specialist owner view is active. Keep
  D-LEFT/D-DOWN equipment and menu/scoreboard focus working, preserve classic activates, and reject `pw_streak_use`
  server-side for Specialist (including stale or malicious requests). Keep radar notices independent of the track.
- **Bots:** [class pooling and assignment](../../addons/privatewar/lua/privatewar/modules/bots_loadouts/init.lua#L93-L159)
  validates presets, borrowed and generated classes; [repick](../../addons/privatewar/lua/privatewar/modules/bots_loadouts/init.lua#L176-L199)
  can change the next life. Use the same applied class and earn/grant/reset rules without account gates for bots
  (existing policy), and no dedicated behavior for passive grants. `PW.Streaks.Ready` and `Use` are reached by
  the [bot objective bridge](../../addons/privatewar/lua/privatewar/modules/bots_objectives/shared.lua#L188-L201);
  ensure both reject Specialist. Validate stock presets, generated ARC9/TFA/MW Base class paths and scoped
  playlists; never grant bots a second reward track, synthetic progress, a difficulty boost or hidden knowledge.
- **Streak and challenge APIs:** gate Classic earning, `Give`, `Ready`, `Use`, network activation and state
  publication for Specialist; keep Classic peers and public activation/damage provenance unchanged.
  [Retaliation](../../addons/privatewar/lua/privatewar/perks/retaliation.lua#L12-L19) needs `PW.Streaks.Viewer` and
  `PW.Reveal`; the [streaks contract](../../docs/api/streaks.md) preserves Ghost, CUAV and retirement semantics.
  Do not disable the streaks module or fake `PW_StreakEarned`, `PW_StreakActivated` or streak-kill attribution for
  Specialist: [challenge listeners](../../addons/privatewar/lua/privatewar/modules/challenges/sv_events.lua#L379-L391)
  and [Crossfire](../../addons/privatewar-pack1/lua/privatewar/challenges/pack1_streaks.lua#L1-L8) use the real events.
  In mixed matches, Classic peers still use streaks and Specialist players remain subject to the ordinary world
  effects. For any Specialist-only playlist, decide how to signal unavailable streak tasks without changing existing
  rewards or claims. A new typed Specialist notification, if needed, should be additive and only fire once for a new
  successful grant, never for restoration; no automatic challenge mapping.

## Dependencies and changes to approve

- Specialist is downstream of the current loadout, perks and authoritative score owners. It requires no new weapon
  adapter, bot behavior, device deployment code or account progression subsystem. Specify optional-module fallback
  (Classic or explicit unavailable; no silent nonfunctional class) and validate current match settings at admission.
- Related work: [Restock](restock.md), [Dual equipment](dual-equipment.md),
  [Pick 10 research](../planned/pick-10-budget-research.md) and [AI streaks](../planned/ai-killstreaks.md). The equipment records are
  coordination, not hard dependencies. Keep the recent sentry/helicopter and Cold Blooded working in Classic
  (`9e7f7c5` is in the audited base); do not reimplement them from the historical planning record.
- See [Loadout](../../design/05-loadout.md) d.17, extending d.1–2, d.4–5, d.8–9, d.14 and d.16 for class
  representation, Pick X, wildcard policy, bot classes, timed perk sources and Continuity. Record any round, role or
  objective deltas in [Modes](../../design/02-modes.md) d.8, score/challenge eligibility in
  [Progression](../../design/06-progression.md) d.3 and d.8–9, bot behavior in [Bots](../../design/07-bots.md)
  d.13, and alternate HUD/focus in [HUD](../../design/09-hud.md) d.2 and [Frontend](../../design/10-frontend.md)
  d.7–8. No existing design decision is changed by this record.
- Through the orchestrator update the [API index](../../docs/api/README.md) and affected loadout, perks, streaks,
  role, score, progression, UI and bots contracts, plus LuaCATS types. Freeze the class/wire bounds, settings and
  availability, perk source add/remove and cleanup ownership, credit ordering/provenance and observer visibility.
  No foreign private-store writes; no new client-to-server message for automatic earning.

## Implementation slices and verification

1. **Rule model and class fixture:** add pure GLuaTest cases for both
   earning modes, three same-group perks, distinct ids, wildcard expansion/removal, cap, order, dormant legacy data, match rules,
   `budget = 0`, cost agreement, unlocks/bans, bounded round-trip and invalid/oversized uploads. Prove old presets and
   generated/scoped classes remain legal. Do not switch anyone's live track in this slice.
2. **Earning and incremental perks:** add tests for kills vs score/objective events, one-time threshold crossing,
   large/duplicate/zero/negative/nonfinite awards, provenance, simultaneous death and score, frozen and intermission
   gating, failed instances and no reset of ordinary perk timers/stats/ammo. Cover same-class death with/without
   Continuity under both listener orders; changed applied class, no-op selection, round (survivor, first staged
   spawn and side swap), reconnect, role conversion, disable/reload, abort and missing modules. Verify a second
   actor is unaffected. Only enable the rule after HUD/input accompanies it.
3. **Editor, HUD and parity:** test lock/reason/disabled rows, class switching, stale owner snapshots, one visible
   notice per earned milestone, controller focus/bind pass-through, spectator behavior, no Classic inventory for
   Specialist, unchanged Radar and legacy challenge notifications. Add one native listen-server bot/human scenario
   for equivalent thresholds/effects/cleanup (including next-life repick) and a mixed Classic/Specialist match.
4. **Regression and manual acceptance:** preserve [TASKS.md mandatory cases](../../TASKS.md#L419-L432) and the
  [perk and wildcard test map](../../docs/agent-test-map.md#perks), especially `loadout_budget.lua`, `loadout_classes.lua`,
   `wildcards.lua`, `perks.lua`, `perk_lifecycle.lua`, `perk_spawn_order.lua`, `streaks.lua`, `ai_streaks.lua`,
   `streak_support_runtime.lua`, `round_initial_spawn.lua`, `bots_loadouts.lua`, `hud_streaks_v2.lua`,
   `ui_classes_gunsmith.lua`, `gamepad_actions.lua` and `challenges_server_events.lua`. Run the static gate and,
   with explicit permission/free Deck, observe RED/GREEN and run the full game gate. On Deck plus a P2P guest,
   build/edit both tracks with keyboard and native gamepad, read units and remaining progress during combat,
   earn over a threshold in TDM and an objective mode, observe death/Continuity/class/round resets, check equipment
   and legacy streak activation, and inspect HUD spacing/readability alongside radar, spawn perk cards and stims.
   Exercise one denial/conversion and one restricted playlist; compare perk pacing without changing the global
   Pick 10 setting. Human acceptance and measured Deck performance remain separate from automated results.

The integrated gates do not establish human gameplay approval or measured performance.
