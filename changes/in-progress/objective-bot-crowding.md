# Bot crowding around objectives

Status: `in-progress`

Owner: `orchestrator`

Recorded: 2026-12-02

Updated: 2026-12-02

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

## Candidate verification and review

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

- [Hardpoint objectives](../../addons/privatewar/lua/privatewar/modules/hardpoint/init.lua#L106-L129) produce one
  `hold` objective per side at the active zone centre, with `want` equal to the number of eligible living bots on
  that side and objective radius `min(48, zone.radius / 4)`. This is a code fact, not proof of physical crowding or
  its cause.
- [Shared objective movement](../../addons/privatewar/lua/privatewar/objective_actions/movement.lua#L12-L30) uses that
  objective radius for its approach and, on arrival, chooses zone movement points within 0.6 times that radius of
  the zone centre. At a scoring-zone radius of 160, the objective radius and arrival tolerance are 40, and drift
  targets are at most 24 units from the centre. These approach and drift areas overlap; they do not prove the cause
  of the observed frames. Projected `ArrivalFits` checks the centre's height, not the entire vertical arrival volume.
  Actual navigation projection, goal validation, geometry and paths require verification; actual player collisions
  and the cause of the observed frames have not been established.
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

- Reproduce the reported behaviour with the maintainer's help; confirm the map and record the active zone, team and bot
  counts, setup and time, and distinguish approach paths from positions while defending. Compare against a baseline
  and measure occupancy, spacing and capture or scoring outcomes; do not infer a cause from a still image alone.
- Trace mode objectives, eligible bots and commander assignments through behaviour selection, goal radius, movement,
  projection, pathing, stuck recovery and collision. Investigate the relationship between authored zone dimensions,
  valid walkable space and actual stopping or drift positions, as well as alternative causes. Compare Hardpoint on
  `gm_construct` and an authored CS:S map such as `de_dust2` when available; inspect individual zones, narrow rooms,
  obstacles, vertically stacked floors and constrained approaches rather than treating a map as uniform.
- Inspect Domination and other applicable objective modes and their own capture or interaction rules separately.
  Check whether they exhibit similar symptoms before expanding the reported scope; do not assume their behaviour or
  fixes are identical to Hardpoint. S&D-specific work remains in its related record.
- The current candidate distributes Hardpoint holders within the scoring objective; surrounding permanent defenders
  were not authorized and are not introduced. Continue evaluating capture and scoring reliability, contested zones,
  reassignment and rotation, fairness, bot count, gameplay feel and bounded navigation cost. Remaining inside the
  scoring volume when needed matters more than spacing for its own sake.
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
- Required merge gates remain `nix develop --command make check` and `nix develop --command make test`; the latter
  needs explicit Deck permission and availability. Both commands passed for the current candidate as recorded above,
  with one game test skipped. Two short performance profiles are recorded above; no conclusive performance or
  human-acceptance pass is claimed.

## Questions for the maintainer

1. Which map, zone, mode and match setup produced the report, and which other modes or maps should be investigated?
2. After evidence is available, which balance between on-point occupants and distributed nearby defence is desired,
   including response when a point is empty, contested or rotates?
3. If a candidate requires changing an approved gameplay, bot or map-data decision, approve or reject the specific
   design revision before implementation. No new design decision or numerical spacing target is approved here.
