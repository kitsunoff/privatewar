# Bot crowding around objectives

Status: `in-progress`

Owner: `orchestrator`

Recorded: 2026-12-02

Updated: 2026-12-30

## 1.6 field evidence: Hardpoint on de_port

In the authorized Deck run on clean `3eea3bf`, ten Veteran bots played 5v5 in Custom Hardpoint with Potato weapons
enabled, a 300 s match, 60 s visits and score limit 1000. Guest joins were disabled. A scoped dev-only pregame fixture
held the listen host as a nonplaying spectator after countdown began and filtered initial team assignment and spawn
order; the assignment/spawn filters detached at LIVE. The observer and bot roster were checked in every sampled frame.
No bot decision, input, or scoring rule was changed. Two preceding preflights stopped in PREMATCH with zero frames;
the earlier connectivity-only **0/300** record is historical. No samples were combined across attempts.

The [opt-in capture](../../scripts/deck/hp-capture.lua) and [local schema-2 query](../../scripts/deck/runtime-query.sh)
(`--hardpoint`) confirmed **300/300 LIVE bins, 3,000 bot rows, no omissions**, a finished time-limit result of **86:133**
(team 2 wins), and capture-hook cleanup. Bins were at most 15 ms late. This validates one bounded capture, not observer
overhead: the longest frame collection and serialization took 21.4 ms, without an observer-off control. The ordinary
[schema-1 workflow](../../scripts/deck/runtime-query.md) is separate.

### Observations and limits

- **On-point concentration is real, but not necessarily a pile-up.** Four or five living allies were inside the
  active cylinder in **95/300** frames, including all five in 31. There were 74 empty frames and no sampled contest.
  Only 38/692 on-point bot samples were in the inner quarter of the radius; 441/692 were at 50–75% of radius.
  The [authored cylinders](../../addons/privatewar/lua/privatewar/maps/de_port.lua#L20-L32) have radius 160 and
  vertical bounds +96/−16. Four-or-five counts by visit were Middle 9/61, BombsiteA 23/59, House 10/61, Alley 25/60,
  then Middle 28/59. Co-occupancy is not hull overlap, immobility or proof of poor coverage.
- **Close aligned movement was off-site.** The [geometry query](../../scripts/deck/hp-query-geometry.jq) found
  **20 pair episodes**, all outside the active cylinder, with at least three consecutive same-life samples:
  planar gap <96 units, heading gap ≤20°, both horizontal speeds ≥25 units/s and vertical gap ≤32 units. At this
  cutoff, 138/176 aligned pair samples had more along-track than cross-track separation; <72 units/≤15° found 16
  episodes and <120 units/≤30° found 29. The height filter is not a floor test; routes, walls, spawn funnels and
  collisions were not measured.
- **Team 1 at Alley is the clearest follow-up.** Team 1 had no sampled entry (0/279 living bot samples), was never
  sampled closer than 498 horizontal units from centre, and accounted for six aligned episodes there. All 271 of its
  samples with known orders matched the visit, `objective` was active in 275/279, and 180/249 comparable
  same-goal steps made progress toward their goal. Team 2 controlled 54/60 sampled frames. This shows an
  approach/arrival asymmetry, not that the path was blocked or the objective ignored.
- **Rank matters more than raw weight.** In 2,765/2,797 living samples with a unique cached row for the active
  behavior, it was in the highest cached rank; in 998 of those a heavier candidate existed in a lower rank.
  The [selection code](../../addons/privatewar/lua/privatewar/modules/bots_brain/shared.lua#L60-L127) applies rank
  before near-best weighting, with minimum run and commitment. Cached scores, stack and entry/resume reasons are
  not the ready set, final roll or transition history; do not rerun scoring, RNG, perception or navigation to infer them.
- **Sprint and aiming differed, but the threat mix did too.** In 710 moving samples with sprint intent, none had
  aim ownership or attack held; eye yaw was within 20° of travel in 562/710 versus 656/1,143 when not sprinting.
  Only 2 sprinting samples had a fresh cached visible contact, versus 79 nonsprinting; aim owned the view in
  78/79 of the latter and attack was held in 31/79. Cover-only moving samples with a fresh visible contact numbered
  just 2 sprinting and 8 nonsprinting. [Cover entry](../../addons/privatewar/lua/privatewar/bot_behaviors/take_cover.lua#L145-L176)
  can sprint for survival; [input rules](../../addons/privatewar/lua/privatewar/modules/bots_input/shared.lua#L184-L212)
  can strip attack. Neither cached visibility nor yaw proves muzzle LOS, looking at a wall, or a missed shot.
  Attack intent, held input, and previous-interval bullet hooks are different observations; 1 Hz misses short events.

### Integration control and route isolation

The approved 1.6 control repeated the same 300-second profile (106:89, 96 empty frames, 33 with four or five
allies, 14 aligned episodes). Team 1 again had no Alley entry (0/286 living samples). Combat explains some
failed approaches, but not the isolated failure. One actor landed 37 units higher during recovery, backed off,
fell and then skipped a landing 89 units above it because the exit was now closer. A world-only forward ray
hit within 40 units on 31 non-recovery samples on that subsequent leg. The wall-facing observation is real;
it is not evidence for overriding aim. A lone bot on the same climb lost the route after 46.3 seconds.
After accounting for grounded progress and keeping a missed climb, a solo run reached Alley in 14.2 seconds,
returned to Middle in 10.1 and reached Alley again in 16.5. A preceding trial ended during staging when the
fixture missed arrival; check actual distance as well as the transient goal status. No map coordinates in AI.

The first navigation-only repeat finished 99:99. Team 1 recorded 79/276 living samples inside Alley and
team 2 recorded 31/291. Both entered, but the reverse side took 50 seconds. Spawn paths and combat vary;
this does not show a universal speedup. Total empty frames remained at 96.

### Allocation comparison

Nine more complete 300-bin captures, same settings; trial order 2/3/all, all/3/2, 3/all/2. The middle
block omitted the request-local ally cost in all three policies. No fixed combat or spawn seed. Scores below
are team 1:team 2. Empty and crowded are observed frames across 900 bins per policy. Pairs use the standard
96-unit, 20-degree, three-sample threshold. Over-budget counts are differences of cumulative scheduler counters.

| Inner target | Scores | Empty | Four or five | All five | Episodes / comparable pairs | Over budget |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| All | 83:119, 91:114, 118:98 | 244 | 210 | 51 | 46 / 4698 | 563 |
| Two | 87:95, 119:78, 66:102 | 318 | 39 | 6 | 45 / 4394 | 637 |
| Three | 50:152, 48:170, 105:144 | 207 | 96 | 15 | 19 / 4097 | 1042 |

Reject two: fewer crowded frames but more empty time. Three retained occupancy, but its initial implementation
had more scheduler overruns. Of 144 observed outer goals 70 started beyond 480 units and only 22 ended with
a sampled arrival. The follow-up keeps the inner route until nearby and ignores renumbering of active slots.
All configurations still had failures to enter Alley. The initial allocation comparison is not a performance pass.

### Transit trial

The next three runs with local reassignment (65:132, 106:95, 65:106) had 302 empty bins, 64 crowded,
five with all allies inside, 682 over-budget ticks and 33 close episodes in 4,658 comparable pair samples.
Three unmodified 1.6 controls (106:89, 29:136, 103:110) had 297 empty, 110 crowded, 40 with all five,
707 over-budget ticks and 27 episodes in 4,730 comparable pairs. The middle reassignment trial again had
the experimental path penalty disabled. Do not infer a convoy improvement from the first allocation trials.

Rejected the request-local A* penalty. On the real de_port graph, replaying 24 paired objective trips
from the control episodes without historical combat costs changed only two choices, reducing shared next
areas from 91 to 88 but increasing expansions from 4,008 to 4,132. Of 96 examined upcoming portals, 30
were at least 160 units wide. The replacement trial adjusts the crossing on those openings only.

The three play-build runs (115:127, 49:137, 118:59) had 274 empty frames, 74 with four or five allies,
seven with all five, 605 combined points and 768 over-budget ticks. Team 1 entered Alley on two visits out
of three, team 2 on three. Side-by-side samples fell from 91 to 83, but following rose from 211 to 237;
34 episodes in 4,589 comparable pairs versus 27 in 4,730 controls. The wide-portal experiment is not a
demonstrated convoy fix. The changed profile is a playtest candidate, not human acceptance or a speed claim.

With collection off, two 50-second windows per team size compared the integration control with the prior
local-reassignment build (before the portal replacement). At the same 5.64 ms budget the 10-bot totals were
100 versus 103 over-budget ticks out of 6,666, and the 20-bot totals were 354 versus 390. Zero scheduler
errors. These windows did not measure client FPS or certify the final portal change at 20 bots.

### Original boundary and next experiments

See the [ranked fix hypotheses](../../notes/41-bot-fix-hypotheses.md) for the Alley control, inner/outer
allocation trial, shared transit and view checks, and criteria for rejecting each change.

The Hardpoint distribution shipped in `a421373` (#26); narrow-passage yielding (#45) and combat spacing (#46) are
already present. [Mode demand](../../addons/privatewar/lua/privatewar/modules/hardpoint/init.lua#L106-L130) is still
all eligible living bots, with an order at the centre and objective radius `min(48, zone.radius / 4)`. The
[Hardpoint-specific hold handler](../../addons/privatewar/lua/privatewar/objective_actions/hold.lua#L163-L270)
seeks contained projected goals with arrival radius 16 and checks competing goals and occupancy. It promises no permanent
slot; the historical generic drift calculation below is not the current Hardpoint destination. Keep centre, order,
goal, projected goal and feet separate.

1. Repeat `de_port` under matched settings and a second authored layout plus an open `gm_construct` control. Match
   bot count, content and seeds where available; alternate run order. Track each visit, team and life separately.
   Compare first entry, dwell, sectors, exclusive scoring and transit episodes; use observer-off runs to measure
   scheduler deferrals and frame costs before expanding collection.
2. Prioritize team 1's Alley approach, plus a counterexample from team 2. Trace route length, goal progress, spawn
   funnels and choke capacity. Check actual wall/floor proximity using synchronized private views or a separately
   budgeted world-only probe. For unresolved combat windows, collect existing aim/line-of-fire decisions and input
   edges at a higher rate, stratified by visible threat, reload and ladder. Do not infer policy faults from yaw.
3. Only with maintainer approval, test a specific policy alternative (for example, 2–3 on point with reachable outer
   angles and collapse inward for small teams, loss or contest), or a separate survival-sprint change. Preserve scoring,
   active-zone urgency, fairness and no pre-rotation; review [modes d.8](../../design/02-modes.md#L131-L135) and the
   [all-eligible HP contract](../../docs/api/hardpoint.md#shared-bot-integration-and-map-ownership) first.

The completed profile replaces the provisional long-capture plan, not the acceptance criteria. Use only the
[locked Nix workflow](../../TASKS.md#make-targets-for-deck-development) with fresh permission and a free device.
Require a single complete capture and result, and verify eligibility, bounds and restoration on success and failure.
Keep raw captures private, with no production telemetry, HUD, or bot input changes. See the separate
[S&D phase study](snd-rework-research.md#phase-study-after-hardpoint) for its own fixture and evidence.

## Historical report (2026-12-02)

The maintainer reports bots crowding together around a Hardpoint. In a separate review, the orchestrator inspected two
existing private before screenshots and observed several characters close to the objective: at WineCellar, three
characters close to the player with the `DEFEND` marker 2 m away; at BombsiteA, three characters close to the objective.
The screenshots support proximity in those two frames but do not establish bot identity, bot count, duration, or whether
anyone is stuck; bot identity is the maintainer's observation. The map may be `de_chateau`, but is unconfirmed. The cause
remains unverified, and whether similar crowding occurs in other
objective modes is open. Hardpoint-only implementation is authorized within the existing design; the reviewed candidate
is locally integrated and test-checked in the feature branch but unpublished and not accepted. Further local review followed
the authorized Deck attempt. Capture and scoring rules and the design have not been changed. This record does not
authorize a design change, device access or publication; private media and recordings are not included.

Two research efforts were completed without Deck access. A controlled two-bot fixture, the full game suite, illustrative
before/after live captures and short comparative profiles have since run. Short live observations in three other modes
revealed repeated close S&D pairs as a lead, without establishing objective-related crowding. Broader map coverage,
controlled multi-bot comparisons and human acceptance remain pending.

## Historical candidate verification and review

- The candidate was improved after independent review, with new tests written before code. It is locally integrated
  and has passed static checks and the full game test suite with one skip; design and capture/scoring rules are unchanged.
  Independent review had identified same-goal ownership,
  double-projection hull/mate correctness, a wrong-floor test mismatch and potentially high costs. Corrective changes
  and two short noisy profiles are recorded below; broader performance remains to be assessed. Review also identified a
  deterministic wait of up to five brain
  updates before the first goal in a fully occupied tiny zone, versus the old logic's centre goal on the first tick.
  Its effects and in-game behaviour are unmeasured and require game evaluation; no universal fix is claimed.
- The implementation-worktree `make check` passed lint, types, Markdown, rules and guides, but exited 2 overall:
  a selftest wrapper could not find `bash` with the clean base flake and Linux `/bin` without Bash. The pre-existing
  root flake differs. After local integration, `nix develop --command make check` passed (exit 0) in the root feature
  worktree, including its existing uncommitted toolchain and media changes. This is a static pass, not a game pass.
- Deck access was explicitly authorized and confirmed free before the first attempt. A baseline-plus-tests RED snapshot
  test exited 124 without a summary; no valid RED was observed before implementation.
- A later authorized, retrospective full-suite comparison ran the baseline implementation with the final candidate's
  tests: **2710 passed, 26 failed, 1 skipped** (2737 cases). All failures were in the two new Hardpoint crowding test
  files: 25 subsystem cases and the two-bot native smoke. For example, baseline assigned overlapping arrival discs and
  retried an unreachable goal 20 times where the new test allows at most six. The native smoke did not establish a
  two-second observation satisfying both occupancy and separation; it is not standalone proof of the crowding cause.
  Before deployment, 1034 addon/config files matched the candidate tree byte-for-byte except `hold.lua`, including the
  new tests and isolated scheduler fixture. The earlier candidate suite passed 2736/0/1, although its archived log did
  not record file hashes. This is useful differential RED/GREEN evidence, not a retroactively observed TDD RED. The
  expected failing `make test` exited 2; private log collection and locked baseline restore both exited 0.
- At the maintainer's request the candidate was deployed for human playtesting after the comparison. The locked
  deployment and map reload returned exit 0, including host-client readiness; the candidate was intentionally left
  deployed. Human acceptance is not yet reported.
- Restore snapshot exited 1. Its deploy reached reload and exited 0 after syncing baseline files, but runtime and
  client reload were not verified. GMod launch was requested; `console.log` was absent.
- After renewed permission and confirmation that the Deck was free, the integrated candidate was run with
  `nix develop --command env PW_TEST_TIMEOUT=900 make test`. The test script timed out with exit 124 after 900 seconds;
  `make` exited 2, no GLuaTest summary was received, and `console.log` was absent. Baseline deployment succeeded in
  the locked cleanup, but `snap.sh` exited 1 without confirming client reload; the supervisor exited 90. The Deck
  runtime was then unverified. The maintainer found and accepted a Steam licence prompt that had blocked launch.
- A second authorized full run with the same 900-second timeout completed: 2727 passed, 6 failed and 1 skipped out of
  2734 cases. The two-bot Hardpoint subsystem smoke passed on `gm_construct`: during the two-second observed window both
  occupied the zone, separation ranged from 116.6 to 125.5 units and four points were awarded. One new wrong-floor
  crowding case failed. Four subsequent input/combat failures are consistent with a test-stub cleanup leak identified in
  this change; a separate scheduler test expected the default while the persisted value was 2.48. The skipped TFA case
  requires an absent conflicting pack. These diagnoses require fixes and a full rerun, not a green claim. Baseline
  cleanup then completed with exit 0, including client load confirmation.
- The test fixture was corrected to avoid nested stubs and restore state on setup failure; the wrong-floor fixture now
  covers all eight slot angles. The scheduler test now checks the actual default and uses an isolated backend without
  changing the persisted preference. After these changes, `nix develop --command make check` passed and the full
  authorized game suite completed with **2736 passed, 0 failed, 1 skipped** (2737 cases, 248.444 seconds). The skipped
  TFA case still requires the conflicting pack. The new two-bot smoke passed: both bots stayed in the open Courtyard
  zone during a two-second sample, separated by 96.8–104.7 units over 22 samples, with nine points awarded. The same
  run passed existing Domination objective selection and real-bot approach smoke, S&D inherited-hold and scoring cases,
  and Kill Confirmed pickup/collection cases; those checks do not establish or exclude multi-bot crowding. Locked baseline
  cleanup and client load completed with exit 0. General full-match behaviour remains to be checked across maps.
- Authorized baseline and candidate live matches on `gm_construct` reached Hardpoint Courtyard, visit 1, using the same
  bot-fill target of 10 total players and a 120-second zone. Actual live team counts varied because of combat and
  respawns; periodic probes confirmed bots in the scoring volume. Screenshots were captured privately through the locked
  workflow, but the host view was 44–64 m from the marker and did not frame the scoring area closely. The attempted
  observer-only camera move was skipped because the host was not a roaming spectator. These frames do not support a
  reliable spacing comparison or prove a fix. After each capture sequence baseline reload and host readiness returned
  exit 0. A later maintainer-approved spectator capture used the same overhead camera, map, mode, zone, fill target and
  zone duration for both versions. In sampled live play the baseline frame showed characters clustered at the centre;
  a candidate frame showed characters more spread out. The bot counts and combat situations varied, dead bodies may be
  visible, and stills are illustrative rather than a controlled causal or performance measurement. Baseline reload and
  host readiness again returned exit 0. The photographs and raw logs remain outside the repository.
- Two authorized 62-second LIVE profiler samples compared baseline and candidate on `gm_construct`, Hardpoint
  Courtyard, with `bots.fill=10`, a 180-second zone and the existing 2.48 ms scheduler budget. Both ended with nine
  bots and one human. Baseline versus candidate scheduler tick average/p99 was 1.341/2.894 ms versus 1.217/2.850 ms;
  ticks over the active budget were 255/4134 versus 218/4134. The `hold` `PW.Call` averages were 36.4 µs at 45.9 calls/s
  versus 19.5 µs at 36.7 calls/s. These are inclusive, noisy whole-match observations with different combat and
  occupancy, not isolated microbenchmarks or proof of a speedup; the profiler adds overhead. Server interval maximum
  was 174.653 ms versus 339.773 ms, requiring investigation if reproducible. Baseline reload and host load succeeded.
- Separate authorized `gm_construct` live observations sampled 12 times at roughly five-second intervals with
  `bots.fill=10`. DOM orders targeted all three flags; captures and scores advanced, with two sampled same-team pairs
  within 64 units and no same pair observed in consecutive samples. S&D round 2 repeatedly sampled several same-team
  pairs within 64 units, with multiple `hold` orders and a carried bomb; seven pairs appeared in consecutive
  samples at that threshold. This is a concrete proximity observation worth investigation, not proof of being stuck or of an identical
  cause, since those probes did not record the bots' distance to objectives or intervening movement. KC sampled
  repeated nearby same-team pairs while `collect` and `deny` orders and confirmed scores were present; a confirm-count
  increase alone does not establish which player collected a tag. Five-second sampling, combat, and one map limit all
  three conclusions. No other-mode behaviour was changed. Locked baseline restore and host readiness exited 0.
- A follow-up authorized S&D diagnostic sampled only living managed defenders once per second for 75 ticks; 70 samples
  fell within an active round. In that separate match there were 53 same-team pair-samples within 64 units; 44 had
  `hold` orders for both bots, but 43 were both at least 1000 units from their assigned hold point and none had both
  bots inside their objective zones. Only five pair-samples had `objective` as both bots' active behaviour; the most
  frequent behaviour among nearby pair members was `take_cover`. Forty-one pair-samples had both bots within 256 units
  of an authored defender spawn. One close episode spanned ten samples over nine seconds, though sampled speeds do not
  prove continuous immobility or a route between them. These observations point to proximity during combat/approach near
  spawns, not demonstrated crowding at a hold site, and do not justify changing S&D. The first attempted
  diagnostic failed to compile due to shell/Lua quoting; it produced no usable samples. The corrected sampler ran to
  completion, was removed automatically, and locked baseline restore and host readiness exited 0.

## Existing facts and boundaries

- The original candidate motivation was [shared objective movement](../../addons/privatewar/lua/privatewar/objective_actions/movement.lua#L12-L30):
  with a 160-unit scoring radius, a generic 40-unit objective/arrival radius gave drift targets at most 24 units
  from centre. This is not the shipped Hardpoint goal rule. Projected `ArrivalFits` checks the centre's height,
  not the entire vertical arrival volume. Actual paths and collision still need direct evidence.
- Domination and S&D share hold/capture movement routes; short live proximity observations are recorded above. The
  follow-up S&D trace found most nearby pairs far from their assigned hold points and near defender spawns, with combat
  behaviours active. Causation, routes between samples, and other maps remain unverified. Broader checks of Domination's
  weighted presence and scoring, S&D plant/defuse, and Kill Confirmed touch remain useful. Kill Confirmed wants one bot
  per tag and is not a target for this distribution change.
- Authored Hardpoint zones include radius 192 on [gm_construct](../../addons/privatewar/lua/privatewar/maps/gm_construct.lua#L17-L21)
  and radius 160 on [de_dust2](../../addons/privatewar/lua/privatewar/maps/de_dust2.lua#L22-L30). These are map-data
  examples, not evidence that either map reproduces the report. A small objective radius is a hypothesis to test,
  not a proven explanation; zone size and movement-goal radius are distinct.
- [de_chateau](../../addons/privatewar/lua/privatewar/maps/de_chateau.lua#L20-L26) has Hardpoint zones named
  WineCellar and BombsiteA, each with a scoring-zone radius of 160. The screenshots suggest this map, but zone names
  alone do not establish it. If the map is confirmed as `de_chateau`, the current objective radius for these zones
  is `min(48, 160 / 4) = 40`, distinct from the 160-unit scoring-zone radius. This arithmetic does not establish why
  characters appear close together.
- [Modes](../../design/02-modes.md#additional-modes-user-approved-revision-2026-11-08) d.8 requires Hardpoint bots to
  pursue the active zone and awards points only for exclusive living occupancy. Empty or contested zones score zero.
  [Bots](../../design/07-bots.md#decisions) d.2, d.6, d.9 and d.14 define fairness, navigation, commander assignment
  and objective behaviour; preserve them unless the maintainer approves a change. The frozen [Hardpoint API](../../docs/api/hardpoint.md#shared-bot-integration-and-map-ownership)
  sends every eligible bot to the active zone; its approved preset has no early rotation or anchor complexity. A
  change to that policy or its contract requires the appropriate maintainer decision and contract review.
- The [historical team smoke](../../docs/api/hardpoint.md#playtest-guidance-and-pressure-extension) exercised three
  teammates across two visits through ordinary input. It did not assert spacing and is not evidence for or against
  this report; it does not constitute the candidate's current game test or human acceptance.
- Related but distinct: [CS:S objective map data](../done/css-map-objectives.md) covers authored layouts; its
  generated-layout proposal was not approved. [S&D bot behaviour](../done/snd-bot-behaviour.md) covers site choice,
  routes and carrier behaviour. Neither is a record of this reported Hardpoint crowding.

## Investigation plan and remaining scope

- Reproduce the original report with the maintainer's help; `de_port` does not identify the map or circumstances of
  the December 2 screenshots. Use the field methodology above to distinguish transit from on-point spacing.
- Inspect Domination and other applicable objective modes and their own capture or interaction rules separately.
  Check whether they exhibit similar symptoms before expanding the reported scope; do not assume their behaviour or
  fixes are identical to Hardpoint. S&D-specific work remains in its related record.
- For narrow, obstructed, partly inaccessible or unreachable zones, investigate safe and reachable fallback behaviour
  and avoid stuck or invalid goals; do not silently change map availability or generate layouts. Respect the authored
  map-data rules in [map data](../../design/03-mapdata.md#decisions) d.4 and d.6.

## Remaining tests and acceptance

- Follow TDD with functional GLuaTest cases for any agreed change: exercise real assignment and objective movement
  through relevant mode states, not only point-generation math. Cover distribution where space permits, arrival in
  a valid scoring volume, insufficient space, blocked or unreachable candidates and safe fallback; include small
  teams, deaths and reassignment, contention, rotation and stale goals. Verify unchanged Hardpoint scoring for empty,
  exclusively occupied and contested zones, including unequal counts, and no loss of objective urgency; preserve
  each other mode's own capture and scoring rules if it comes into scope.
- Keep all existing [T-11.13 Hardpoint mandatory cases](../../TASKS.md#mandatory-test-cases), Domination, spawn and
  join-in-progress regressions unchanged; add mode-specific functional cases only if investigation brings another
  mode into scope. Use bounded smoke scenarios and appropriate timeouts; measure any extra navigation cost.
- Initial in-game comparisons are recorded above; broader manual comparison remains pending. With explicit permission
  and confirmation that the Deck is free, use only the locked Deck workflow to check representative supported maps,
  objective zones and modes, including constrained and unreachable cases, with varied team sizes. The maintainer's
  gameplay acceptance is separate from automated results. No Deck access or game test is authorized by this record.
- Any future runtime change requires `nix develop --command make check` and `nix develop --command make test`; the
  latter needs explicit Deck permission and availability. The December 2 candidate's passing gates and two short
  profiles are historical. The new field capture is not a game-suite, performance or human-acceptance pass.

## Questions for the maintainer

1. Which map, zone, mode and match setup produced the report, and which other modes or maps should be investigated?
2. After evidence is available, which balance between on-point occupants and distributed nearby defence is desired,
   including response when a point is empty, contested or rotates?
3. If a candidate requires changing an approved gameplay, bot or map-data decision, approve or reject the specific
   design revision before implementation. No new design decision or numerical spacing target is approved here.
