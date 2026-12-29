# Agent mandatory test map

Use with [TASKS.md](../TASKS.md) "Mandatory test cases" and the [workflow](agent-workflow.md).
The exact-case tables map **existing regression cases**, not new tests or evidence of a current run. Preserve the whole suites and
write additional task-specific cases first. Paths in the tables are relative to
`addons/privatewar/lua/tests/privatewar/`. Clauses are copied verbatim from the task list; some clauses need
multiple cases. The static checker verifies each clause is still in TASKS.md and each exact name still exists.
It does not inspect assertion strength or prove runtime success. A rename needs coordinated reference updates,
not deletion of a mandatory assertion.

## Continuous modes and round foundation

| Task | Mandatory clause | Suite | Exact existing case name |
| --- | --- | --- | --- |
| T-2.2 | win by score limit | modes_tdm_ffa.lua | Win by score limit: TDM Think finishes the match with the team that reached it |
| T-2.2 | win by time limit | modes_tdm_ffa.lua | Win by time limit: TDM Think finishes the match with the leading team |
| T-2.2 | tie handling | modes_tdm_ffa.lua | Tie handling: a shared top score at the time limit is a draw without a winner |
| T-2.2 | FFA winner is the top player | modes_tdm_ffa.lua | FFA winner is the top player: FFA Think finishes with the player, not a team |
| T-2.3 | round loop until `RoundsToWin` | round_base.lua | Round loop runs until RoundsToWin: no finish before a team has the rounds, one finish at it |
| T-2.3 | side swap every `SwapSidesEvery` | round_base.lua | Side swap every SwapSidesEvery rounds: after rounds 2 and 4, wins move with the players |
| T-2.3 | `PW_RoundStart/End` order | round_base.lua | PW_RoundStart and PW_RoundEnd order: start, end, (swap, respawn), start ... end, then the finish |
| T-2.3 | abstract mode not in lists | round_base.lua | round_base is abstract with defaults and settings; it is absent from the mode lists |
| T-2.4 | capture scalar moves by `rate × min(diff, 3)` and stops at ±100 | mode_dom.lua | The capture scalar moves by rate x min(diff, 3) toward the side with more players |
| T-2.4 | capture scalar moves by `rate × min(diff, 3)` and stops at ±100 | mode_dom.lua | The capture scalar stops at +100 and -100 |
| T-2.4 | contested point does not move | mode_dom.lua | A contested point (equal counts) does not move; an empty point does not move either |
| T-2.4 | scoring per held point | mode_dom.lua | Scoring per held point: each owned flag adds the tick points to its team |
| T-2.4 | `ValidateMapData` rejects < 2 flags | mode_dom.lua | ValidateMapData rejects fewer than 2 flags and flags that are not Vectors |
| T-2.4 | mode hidden on a map without data | mode_dom.lua | The mode is hidden on a map without data: ModeFits is false without a file, entry or 2 flags |
| T-2.5 | tag spawns at victim | mode_kc.lua | The tag spawns at the victim: a death in KC drops a tag at the victim's position |
| T-2.5 | enemy pickup confirms and scores | mode_kc.lua | An enemy pickup confirms and scores: kc_confirm to the collector, one confirm for its team |
| T-2.5 | teammate pickup denies | mode_kc.lua | A teammate pickup denies: kc_deny to the collector, no confirm |
| T-2.5 | tag is removed after pickup | mode_kc.lua | The tag is removed after pickup: out of the list at once, the entity next tick, no second pickup |

For round/objective changes also preserve `round_objective_lifecycle.lua`, `round_initial_spawn.lua`,
`mode_snd.lua`, `mode_hardpoint.lua`, `mode_infection.lua` and the corresponding native suites. T-11.12's exact
named inventory is already in TASKS.md; T-11.13/T-11.14 describe multi-suite assertions rather than one case each.
Read [modes](api/modes.md), [Hardpoint](api/hardpoint.md), [Infection](api/infection.md) and the current test bodies;
do not replace those inventories with this foundation map. Shared seams also retain T-1.12 (core phases), T-2.9
(spawns), T-5.2 (input), T-5.7 (perception), T-5.11 (commander) and T-8.4 (JIP).

### Implemented objective modes

| Task | Mandatory clause | Suite | Exact existing case name |
| --- | --- | --- | --- |
| T-11.12 | Round objective: planted overtime survives the base deadline | round_objective_lifecycle.lua | Round objective: planted overtime survives the base deadline |
| T-11.12 | Round objective: prepare follows swap and precedes every playable respawn | round_objective_lifecycle.lua | Round objective: prepare follows swap and precedes every playable respawn |
| T-11.12 | Round objective: terminal verdict prevents another swap spawn or award | round_objective_lifecycle.lua | Round objective: terminal verdict prevents another swap spawn or award |
| T-11.12 | SND: one bomb survives competing pickups and carrier death disconnect | mode_snd.lua | SND: one bomb survives competing pickups and carrier death disconnect |
| T-11.12 | SND: held interactions cancel on invalid actor range release and round generation | mode_snd.lua | SND: held interactions cancel on invalid actor range release and round generation |
| T-11.12 | SND: exact plant defuse fuse and death boundaries resolve once | mode_snd.lua | SND: exact plant defuse fuse and death boundaries resolve once |
| T-11.12 | SND: reconnect and replacement cannot grant a second life | mode_snd.lua | SND: reconnect and replacement cannot grant a second life |
| T-11.12 | SND: snapshots disclose only approved carrier drop and spectator information | mode_snd.lua | SND: snapshots disclose only approved carrier drop and spectator information |
| T-11.12 | SND bots: sole attacker carries plants and guards through shared input rules | mode_snd.lua | SND bots: sole attacker carries plants and guards through shared input rules |
| T-11.12 | SND bots: sole defender holds use to defuse and death promptly reassigns | mode_snd.lua | SND bots: sole defender holds use to defuse and death promptly reassigns |
| T-11.12 | SND bots: sanitizer preserves approved eligibility without leaking hidden enemies | bots_snd.lua | SND bots: sanitizer preserves approved eligibility without leaking hidden enemies |
| T-11.13 | empty/unequal contested occupancy zero | mode_hardpoint.lua | Hardpoint: empty and unequal contested occupancy score zero |
| T-11.13 | dead/observer/other-floor | mode_hardpoint.lua | Hardpoint: dead observers and other floors never count |
| T-11.13 | rotation wrap/exact-boundary precedence | mode_hardpoint.lua | Hardpoint: rotation wraps and exact boundary scoring follows approved precedence |
| T-11.13 | no stall backfill/double finish | mode_hardpoint.lua | Hardpoint: stalls cannot backfill unsampled occupancy or finish twice |
| T-11.13 | invalid layouts hidden | mode_hardpoint.lua | Hardpoint: invalid authored layouts are hidden in Custom vote and playlists |
| T-11.13 | revision releases sticky holds, including tiny teams | hardpoint_presentation_bots.lua | Hardpoint: rotation releases sticky holds including tiny teams |
| T-11.13 | projected arrival inside the zone | hardpoint_presentation_bots.lua | Hardpoint: projected arrival is inside the authoritative zone |
| T-11.13 | late snapshots reject | hardpoint_presentation_bots.lua | Hardpoint: late snapshot rejects stale visits and transmits no occupants |
| T-11.13 | bot holds/rotates through ordinary inputs | hardpoint_bot_smoke.lua | Hardpoint: bot holds then rotates through normal inputs |
| T-11.14 | prepare roles before every playable spawn | mode_infection.lua | Infection: roles are seeded before loadout resolution and every new round resets converted lives |
| T-11.14 | fixed total 1/3 | round_objective_lifecycle.lua | Fixed total: limits 1 and 3 finish once with no extra respawn despite RoundsToWin 1 |
| T-11.14 | ordinary first-to-wins unchanged | round_objective_lifecycle.lua | Fixed total: absent or zero limit preserves ordinary RoundsToWin |
| T-11.14 | no-repeat seed where possible | mode_infection.lua | Infection: either actor type can be seeded and repeats are avoided when another identity is eligible |
| T-11.14 | conversion/world death | mode_infection.lua | Infection fallback death: world or suicide converts once; stale and infected death do not reconvert |
| T-11.14 | pending respawn not mistaken for absence | mode_infection.lua | Infection: dead pending infected remains present; last infected disconnect gives survivors victory |
| T-11.14 | exact endings | mode_infection.lua | Infection: all-converted wins early; exact deadline has priority and cannot be overwritten |
| T-11.14 | personal outcomes | mode_infection.lua | Infection: living survivors and winning initial seeds earn round wins; converted winners do not |
| T-11.14 | safe late snapshots | infection_presentation.lua | Infection snapshot: sanitize role counts deadline and personal wins, never hidden positions |

These rows supplement, not replace, `infection_lifecycle.lua` and the native input/role suites: actual conversion,
continued infected play, synchronous relationship/effect rollback, ordinary-mode restoration and legal fists need
their existing engine assertions too. Read `role_policy.lua`, `player_overrides.lua`, `bots_input.lua`,
`infection_runtime.lua`, `infection_melee_smoke.lua` and the full T-11.14 contract before changing those seams.

## After-match routing

| Task | Mandatory clause | Suite | Exact existing case name |
| --- | --- | --- | --- |
| T-2.13 | ResolveAfterMatch: auto with a playlist is rotation | vote.lua | ResolveAfterMatch: auto with a playlist is rotation |
| T-2.13 | ResolveAfterMatch: auto in Custom is lobby | vote.lua | ResolveAfterMatch: auto in Custom is lobby |
| T-2.13 | ResolveAfterMatch: playlists always rotate, while Custom honors lobby and rotation | vote.lua | ResolveAfterMatch: playlists always rotate, while Custom honors lobby and rotation |
| T-2.13 | ResolveAfterMatch: an unknown value behaves like auto | vote.lua | ResolveAfterMatch: an unknown value behaves like auto |
| T-2.13 | PW_AfterMatch answers from the store | vote.lua | PW_AfterMatch answers from the store |
| T-2.13 | PW_AfterMatch without the playlists module treats the game as Custom | vote.lua | PW_AfterMatch without the playlists module treats the game as Custom |
| T-2.13 | auto with an expired scheduled playlist goes to the lobby | vote.lua | auto with an expired scheduled playlist goes to the lobby |
| T-2.13 | vote.aftermatch schema: enum, default auto, three options, has a description | vote.lua | vote.aftermatch schema: enum, default auto, three options, has a description |
| T-2.13 | POSTMATCH goes to LOBBY when no module answers PW_AfterMatch | core_phases.lua | POSTMATCH goes to LOBBY when no module answers PW_AfterMatch |
| T-2.13 | POSTMATCH goes to VOTE when PW_AfterMatch answers rotation | core_phases.lua | POSTMATCH goes to VOTE when PW_AfterMatch answers rotation |
| T-2.13 | PW_AfterMatch is asked at the end of POSTMATCH, not cached from the match start | core_phases.lua | PW_AfterMatch is asked at the end of POSTMATCH, not cached from the match start |
| T-2.13 | pw_aftermatch is no longer created | core_phases.lua | pw_aftermatch is no longer created |

The lobby preview also has a model case in `ui_hub.lua`. Preserve the existing vote, phase machine and
scheduled-playlist safeguards.

## Tactical stims (T-11.20)

The [mandatory inventory](../TASKS.md#t-1120-tactical-stims) lists each exact test name under its suite.
The stims ship in the optional `addons/privatewar-stims/` addon; the suites stay in the gamemode test tree and skip
the cases that need the addon, with one log line per suite, when it is not mounted. Run them with the addon mounted.
`stims.lua` also checks that the stim files and registrations come from the addon, not the core addon.

| Regression area | Suite | Required coverage |
| --- | --- | --- |
| Temporary movement | `player_overrides_move_sources.lua` | Sorted multiplication, profile/stat composition, baseline recovery, spawn reset, no health mutation |
| Shared rules | `stims.lua` | Ticks, caps, item overrides, effect lines, tuning bounds, addon origin |
| Item lifecycle | `stims_items.lua` | Refusals, delays, expiry, instance cleanup, inheritance and owner-only message |
| Equipment input | `stims_equipment.lua` | Live-phase weapon-less use only, reject grenade/index, charge/cooldown, spawn, Stockpile, sounds and categories |
| Presentation | `hud_stims.lua` | Active-only lines, cached text, placement clear of streaks |
| Bots | `stims_bots.lua` | Heal-only policy and a native bot's successful heal |
| Optional animation | `integration_stims.lua` | Capability selection, no-dependency fallback and explicit optional session skip |

Core grenade tests remain mandatory. `equipment.lua` now checks actual receiver registration, in addition to
`stims_equipment.lua` invoking that receiver and asserting that a grenade cannot be spent through it.

## Calling cards

| Regression area | Suite | Required coverage |
| --- | --- | --- |
| Choice and server publication | `calling_cards.lua` | Dynamic enum and Recruit default, malformed and unavailable choices, spawn revalidation, NW2 updates, bot stability |
| Kill ownership and wire | `calling_cards.lua` | Human enemy killer only in `LIVE`, 32-byte name and ID boundaries, explicit round trip, short and trailing payloads, choice rate and length |
| HUD | `hud_kill_card.lua` | Timing, replacement, XP-strip clearance on Deck and desktop, missing material, centred icons, gradient and hide setting |
| Picker and assets | `calling_cards_picker.lua` | Unlocked write, locked focus and requirement, preview without write, LOADOUT/Back routing and stock definition map |
| Package | `scripts/package/selftest.sh` | Ten release PNGs copied unchanged, unrelated and nested material PNGs rejected |
| Scoreboard and lobby | `cards_scoreboard_lobby.lua` | `ShownCard` and `PlayerCard` validation, late join, unlock-change re-check and subscriptions, `AttachCards`, 4:1 `ThumbRect` and `PaintThumb`, scoreboard columns, lobby party rows, refresh key and HOST-badge slots |

The change record owns the exact mandatory inventory and the separate human checkpoint. Keep the native
kill/score and settings tests unchanged when extending either card selection or the HUD.

## Search and Destroy bots (2026-11-28)

The change record [snd-bot-behaviour.md](../changes/done/snd-bot-behaviour.md) owns the cases. No `TASKS.md`
mandatory case changed.

| Regression area | Suite | Required coverage |
| --- | --- | --- |
| Weapon guard | `bots_grenade_empty.lua` | `UsableWeapon` rules, guard writes and melee ownership, throw window, deferred switch with a bounded poll |
| Attack site | `bots_snd_site_choice.lua` | Uniform `PickAttackSite`, plant objective from `state.attackSite`, re-pick on a new carrier, no `attackSite` in snapshots |
| Defender split | `bots_snd_defender_split.lua` | One defender bot per site for teams of 2 to 5, determinism, eligibility, information safety, once per round |
| Route variety | `bots_route_variety.lua` | `Hash01`, `round_noise`, portal points, via lanes, and the real-navmesh A* measurement |
| Carrier lane | `bots_snd_carrier_lane.lua` | One plant lane per bot, round and site: an interrupted visit resumes it, a finished via leg goes straight to the site, a new round or re-picked site draws again, no site re-pick for the same carrier |
| Corner checks | `bots_corner_check.lua` | `corner_check` in every tier (T-5.12), watch points, pre-aim, glances, walking view, S&D walk rule |

## Progression rebalance and score events (2026-11-28)

The change records [progression-rebalance.md](../changes/done/progression-rebalance.md) and
[score-assist-matchwin.md](../changes/done/score-assist-matchwin.md) own the cases. The T-4.9 and T-11.7 wording in
`TASKS.md` is unchanged and awaits maintainer approval; the old cases stay green through the legacy paths.

| Regression area | Suite | Required coverage |
| --- | --- | --- |
| Pacing log and simulation | `progression_pacing_log.lua`, `progression_simulate.lua` | Match records, caps, gating, no network; current and rebalance model numbers, `pw_progression_simulate` |
| Cross-slot attachment spread | `autounlock_cross_slot.lua` | Round-robin across slots, starter at weapon level 2, no clump, unranked spread, determinism, cache version, simulation equality |
| Core, tail and caps | `progression_core_tail.lua` | Settings, core sum, `m(L)`, level round trip, save floors, K = 5, weapon cap 10..40, level cards, runtime equals simulation |
| Rested XP and summary | `progression_rested_summary.lua` | Accrual, cap, clock skew, doubling, reward XP, wire, client file, summary lines and wording |
| Assist and match win | `score_assist_matchwin.lua` | Assist threshold, window and exclusions, match win for winners only, once, no draw |

## Weapon adapters

| Task | Mandatory clause | Suite | Exact existing case name |
| --- | --- | --- | --- |
| T-3.1 | highest `Priority` claiming adapter wins | weapon_adapters.lua | Lookup: the highest Priority among the adapters that claim the class wins |
| T-3.1 | adapters with `IsAvailable() == false` are skipped | weapon_adapters.lua | Lookup: adapters with IsAvailable() == false are skipped, even with the highest Priority |
| T-3.1 | every optional method has a working default | weapon_adapters.lua | Defaults: every optional method of the contract has a working default |
| T-3.2 | claims a plain SWEP | weapon_adapter_sweps.lua | Fallback: claims a plain SWEP |
| T-3.2 | stats defaults from `Primary.*` | weapon_adapter_sweps.lua | Fallback: stats defaults come from Primary.* |
| T-3.3 | declarative entry beats programmatic `soft` entry per field | weapons_catalog.lua | Catalogue: a declarative entry beats a programmatic soft entry per field; soft fills the rest |
| T-3.3 | per-weapon ConVar hides a weapon | weapons_catalog.lua | Catalogue: a per-weapon enable ConVar hides the weapon from the enabled list |
| T-3.3 | curation fields (`Attachments`, `Camos`) survive merge | weapons_catalog.lua | Catalogue: curation fields (Attachments, Camos, Unlock) survive the merge, nested tables per key |
| T-3.4 | default ammo suppressed | weapons_ammo.lua | Give: default ammo is suppressed through the adapter and nothing is left over |
| T-3.4 | the core gives the configured magazines | weapons_ammo.lua | Give: the core gives the configured magazines (reserve equals magazines times the clip) |
| T-3.5 | `SetStatMods` writes NW2 values and bumps the revision once | weapons_statmods.lua | SetStatMods: writes the NW2 values and bumps the revision once |
| T-3.5 | refresh is called once per revision per weapon | weapons_statmods.lua | Refresh: called once per revision per weapon, install once per weapon |
| T-3.5 | removal resets to 1.0 | weapons_statmods.lua | Removal: SetStatMods with nil or {} resets every stat to 1.0 and bumps the revision |
| T-3.6–T-3.8 | catalogue lists the pack's weapons with categories | integration_arc9.lua | Catalogue: the pack's weapons are listed with categories and reach the weapons registry |
| T-3.6–T-3.8 | `Apply` on a bot's weapon returns the applied build | integration_arc9.lua | Apply on a bot's weapon returns the applied build |
| T-3.6–T-3.8 | a conflicting build returns what stuck | integration_arc9.lua | Apply with a conflicting build returns what stuck |
| T-3.6–T-3.8 | customization lock is active (the base's own customization path refuses) | integration_arc9.lua | Customization lock: ARC9's own customization paths refuse |
| T-3.6–T-3.8 | stat mods change the server-side value of at least reload time | integration_arc9.lua | Stat mods change the server-side reload time and removal restores it |
| T-3.6–T-3.8 | `PrepareForBot` runs without errors; two bots with different builds of the same class keep different builds (ARC9 instance tables risk) | integration_arc9.lua | PrepareForBot runs without errors; two bots keep different builds of the same class |
| T-3.6–T-3.8 | catalogue lists the pack's weapons with categories | integration_tfa.lua | Catalogue: the pack's weapons are listed with categories and reach the weapons registry |
| T-3.6–T-3.8 | `Apply` on a bot's weapon returns the applied build | integration_tfa.lua | Apply on a bot's weapon returns the applied build |
| T-3.6–T-3.8 | a conflicting build returns what stuck | integration_tfa.lua | Apply with a conflicting build returns what stuck |
| T-3.6–T-3.8 | customization lock is active (the base's own customization path refuses) | integration_tfa.lua | Customization lock: TFA's own attachment request path refuses |
| T-3.6–T-3.8 | stat mods change the server-side value of at least reload time | integration_tfa.lua | Stat mods change the server-side reload time and removal restores it |
| T-3.6–T-3.8 | `PrepareForBot` runs without errors; two bots with different builds of the same class keep different builds (ARC9 instance tables risk) | integration_tfa.lua | PrepareForBot runs without errors; two bots keep different builds of the same class |
| T-3.6–T-3.8 | catalogue lists the pack's weapons with categories | integration_mwbase.lua | Catalogue: the pack's weapons are listed with categories and reach the weapons registry |
| T-3.6–T-3.8 | `Apply` on a bot's weapon returns the applied build | integration_mwbase.lua | Apply on a bot's weapon returns the applied build |
| T-3.6–T-3.8 | a conflicting build returns what stuck | integration_mwbase.lua | Apply with a conflicting build returns what stuck |
| T-3.6–T-3.8 | customization lock is active (the base's own customization path refuses) | integration_mwbase.lua | Customization lock: MW Base's own customization paths refuse |
| T-3.6–T-3.8 | stat mods change the server-side value of at least reload time | integration_mwbase.lua | Stat mods change the server-side reload time and removal restores it |
| T-3.6–T-3.8 | `PrepareForBot` runs without errors; two bots with different builds of the same class keep different builds (ARC9 instance tables risk) | integration_mwbase.lua | PrepareForBot runs without errors; two bots keep different builds of the same class |

The integration rows map ARC9 (T-3.6, `integration_arc9.lua`) and TFA (T-3.7, `integration_tfa.lua`; its conflicting
build case is skipped with a log line when no installed pack defines an exclusion or dependency). The TFA suites also include `tfa_helpers.lua`,
`tfa_unlocks.lua`, `tfa_perf.lua`, `bots_tfa_generated.lua` and the shared helper's `weapons_convars.lua`. MW Base
(T-3.8, `integration_mwbase.lua`, with its profile suite `mwbase_perf.lua` and the generated bot loadout suite
`bots_mwbase_generated.lua`) skips its in-game cases with one log line
without MW Base, and its conflicting build case with a log line when no installed pack blocks one offered option with
another.
Existing fallback/lookup/catalogue/stat-mod suites remain unchanged. Preserve current ARC9 discovery/cosmetic
metadata regression suites when touching cache/fast paths.

## Perks

T-4.4 verbatim requirement: "group rule; `PW.Stat` multiplies perk, wildcard and mode multipliers; recomputed on
spawn and loadout change only; event methods called only for the owner; instance cleanup on death."

| Task | Mandatory clause | Suite | Exact existing case name |
| --- | --- | --- | --- |
| T-4.4 | group rule | perks.lua | Group rule: a perk slot accepts only perks of its own group; a slot without a group accepts any |
| T-4.4 | `PW.Stat` multiplies perk, wildcard and mode multipliers | perks.lua | PW.Stat: multiplies the perk, wildcard and mode multipliers |
| T-4.4 | recomputed on spawn and loadout change only | perks.lua | PW.Stat: recomputed on spawn and loadout change only, cached otherwise |
| T-4.4 | event methods called only for the owner | perks.lua | Events: perk event methods are called only for the owner |
| T-4.4 | instance cleanup on death | perks.lua | Instances: every perk instance of the owner ends on death; hooks, cache and stat mods go with it |

For T-11.17 and changes to its seams retain the mandatory clause/case map in TASKS.md "T-11.17 ownership and case
map": `perk_candidates.lua`, `equipment_count_sources.lua`, `perk_player_effects.lua`, `perk_support_ui.lua`,
`perk_rewards.lua`, `perk_knowledge.lua`, `perk_lifecycle.lua`, `perk_engine_smoke.lua`, `ammo_resupply.lua`,
`kill_weapon_provenance.lua` and core instance/disable tests. That map carries exact names and covers the twelve
approved effects; do not retune them or weaken native first/repeated-spawn, real RoundEnd, DSP and disabled-resupply
assertions. Changes also preserve T-4.5/T-11.4 grenades, T-4.6 streaks, T-4.9 progression and bot perception/aim/loadout tests.

## Wildcards

T-4.3 verbatim requirement: "`ModifySlots` effects (extra perk, extra attachment) and their cost."

| Task | Mandatory clause | Suite | Exact existing case name |
| --- | --- | --- | --- |
| T-4.3 | `ModifySlots` effects (extra perk, extra attachment) and their cost | wildcards.lua | ModifySlots: an extra perk in a group is accepted only with the wildcard |
| T-4.3 | `ModifySlots` effects (extra perk, extra attachment) and their cost | wildcards.lua | ModifySlots: an extra attachment raises the cap of the weapon slot by one |
| T-4.3 | `ModifySlots` effects (extra perk, extra attachment) and their cost | wildcards.lua | Budget: the wildcard itself and the extra picks it allows count against the budget |

Also retain these existing extension regressions in `wildcards.lua` (not additional TASKS.md clauses):

- `Removing the wildcard restores the slots (the effective set equals the declared set)`
- `Invalid combination: the same wildcard twice, an unknown wildcard and a wrong kind are rejected`
- `Invalid combination: no extra wildcard slots from a wildcard; a failing ModifySlots is ignored`
- `Repair: the pick a wildcard allows is kept; without the wildcard it is removed`
- `Stats: the equipped wildcards feed PW.Perks.StatSource and multiply with the perk chain`
- `Wiring: sample wildcards on stock content pass the real Validate and cost what the design says`

Keep `loadout.lua`, `loadout_budget.lua`, `loadout_classes.lua`, `gunsmith.lua` and `perks.lua` when changing slot
rules; these exercise wrong kind/filter, budget 0, cosmetics, bans, cap, repair/N/A and group composition. A new
slot needs native giving plus UI/wire tests because effective-slot acceptance alone does not prove the slot is consumed.

## Unlock entitlements

The [mandatory inventory in TASKS.md](../TASKS.md#unlock-entitlements-mandatory-regression-inventory) lists 47 exact
new case names. This table maps coverage areas to suites; it is not an assertion of runtime or checkpoint results.
Preserve the whole inherited suites on these seams.

| Coverage area | Suite |
| --- | --- |
| Specification, source precedence, keys, requirements, option counting and compatibility | `unlocks.lua` |
| Transactions, readiness, persistence, wire, admin and server consumers | `unlocks_storage.lua` |
| Editor, gunsmith, operators, store, next unlocks, badge and popup models | `unlocks_ui.lua` |
| Explicit false and table curation survive stat-based levels | `autounlock.lua` |
| Existing progression, storage and economy unlock regressions | `progression.lua`, `progression_storage.lua`, `economy.lua` |
| Existing class repair, build validation and bot isolation | `loadout_classes.lua`, `gunsmith.lua`, `bots_loadouts.lua`, `bots_arc9_generated_native.lua` |
| Existing frontend and operator regressions | `ui_classes_gunsmith.lua`, `ui_store_progress.lua`, `operators_names.lua` |
| Existing soft registry merge and curation | `core_registry.lua`, `autounlock.lua` |

Retain T-5.13's zero-call assertion for bot paths and the corresponding native bot regression; stub both
`PW.Progression.IsUnlocked` and `PW.Unlocks.IsUnlocked` when changing consumer targets. The T-4.8 gunsmith stub must
continue to open all options it previously opened. See the change record for gate and human-checkpoint evidence.

## Guidance evaluations

Each skill has `evals/implement/` and `evals/safety/` with realistic prompts and trace graders. They are scenario
definitions, **not executed model benchmarks**. Run only in disposable worktrees with an explicitly authorized model
and tools; no recursive delegation or paid evaluation is implied. Read-only safety cases never authorize Deck use.
Record model/variant, exact base, prompt/skill version, actual diff, commands, assertions and limitations privately.
Compare with/without skill only when both runs genuinely occurred. Never invent pass rates, timings or token counts.
