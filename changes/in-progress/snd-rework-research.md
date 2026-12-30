# Search & Destroy rework research and decomposition

Status: `in-progress`
Recorded: 2026-12-27

Updated: 2026-12-30

## Approved bot trial

The maintainer authorized A–H on 2026-12-30, superseding the research-only gate below for bot behavior, not
spectator features or changes to the game rules. The historical study below predates the integration control.

Four rounds on the 1.6 integration (5v5 Veteran, nonplaying host, de_port) reached the fourth round across the
swap boundary. One B plant, no A plant, no defuse. No living retaker within 320 units in any of 45 planted
samples; 89/92 live guards outside that distance. Of 450 actual selection calls for the ordered defuser,
339 chose search or third-party combat while the objective was ready; only 21 chose the objective. The observer
recorded the existing selector's inputs and result without another roll. A cached weight inversion alone is not
a bug. The trial keeps global selection intact and tests local orders and holder protection instead.

In a separate four-round candidate run the bots planted at B once and at A twice. All three accepted plants
finished in five seconds via ordinary Use; no out-of-range plant sample was observed. In round four, after
the side swap, one defuse started 10.13 s after plant and finished in 7.5 s. No sampled overlapping users.
Of 370 live guard samples 50 were outside 320 units, and 324 ran objective. The assigned retaker chose
objective 760 times in 987 decisions, with survival responses still available. No retaker within 320 in
90 of 99 planted bins: improved entry is not consistent. These are independent runs, not matched site draws;
counts of actor checks and selection calls are not attempt counts. The original container case is unresolved.

An additional four-round control and two more candidate sets changed the denominators. Across eight control
rounds: four B plants, eight interrupted plant holds, zero defuses, 328/354 guard samples beyond 320 units.
Across twelve candidate rounds: four A and four B plants, no interrupted plant holds, two successful defuses,
154/910 guard samples beyond 320. One later defuse was interrupted after about 1.8 seconds. Retake participation
remains uneven. The actor sampler saw three control bins with two concurrent users and none in the trial.
One owner-local fix also preserves accepted use through unrelated deaths or disconnects; leaving the objective,
release, loss of the actual holder, role change, phase change and deadlines still apply. No hidden state is sent.

## Investigation tracks

1. **Bot planting failure.** A bot stopped by a container and did not plant. Trace authored or auto-detected
   site geometry, the assigned approach, path validity, arrival and line of sight, simulated use input, and the
   server interaction checks. Reproduce and distinguish stalled travel from rejected or interrupted planting.
   Plan bounded recovery when the carrier is stuck, loses its route or cannot complete the current task.
2. **Third-person spectator follow.** Remove first-person follow wherever spectator follow exists; verify SnD as
   the current case, without adding a spectator feature to other modes. Preserve living-teammate eligibility and a
   fixed camera when no valid target exists. Check target changes, respawn, hands and weapon rendering across
   supported bases. Coordinate the world-model check with [Potato weapons](../in-progress/potato-bot-weapons.md),
   not their rollout.
3. **Plant/Defuse prompts.** Audit the server eligibility and the existing client progress path. Show the actual
   use binding only while the action is available; show hold progress and clear it when the interaction ends or
   is interrupted. Do not reveal hidden bomb state or offer actions to ineligible players.
4. **Round transitions and match result.** Use Call of Duty Search & Destroy as a functional UX reference, with
   original visual treatment. Map the round result (win, loss or draw), current team score, switching-sides notice,
   next-round transition and final match result onto the current round and postmatch lifecycle. Plan animation and
   timing, including what happens on the final round or when no side swap is due.
5. **Team AI by phase.** Inventory existing plant, defuse, hold and bomb-recovery orders. Decompose into objective
   priorities and roles at round start, on attack/defense, during a plant, after a plant and during retake/defuse;
   viable cover, threat-driven repositioning and lane coverage; coordinated site entry and defense; cover for
   the planter or defuser; and reassignment after deaths or state changes. Preserve information boundaries and
   reuse [combat position spacing](bot-combat-position-spacing.md) where useful.

Related baselines: [existing SnD bot behaviour](../done/snd-bot-behaviour.md) and
[automatic support for `de_` maps](../in-progress/snd-de-autodetect.md). Treat any historical game result as
baseline evidence only, not as verification of this report or the rework.

## Phase study after Hardpoint

The [ranked fix hypotheses](../../notes/41-bot-fix-hypotheses.md) connect the plant, retake and defense
experiments to their shared movement controls. This record remains the S&D scope owner.

This updates tracks 1 and 5, not a second rework. The authorized 2026-12-30 Deck observation used clean `3eea3bf`,
authored `de_port`, and 5v5 Veteran bots. Two separate three-round samples ended after their third round;
neither verifies a side swap or a full match. The listen host used a restricted fixed spectator view; no guest joined.
A temporary dev-only fixture affected host admission, assignment, spawn and roster only. A wrapper around
[the actor collector](../../addons/privatewar/lua/privatewar/modules/snd/init.lua#L93-L114) recorded original use and
clear results and returned the original actor list unchanged. No injected visibility, decisions, inputs, action or
progression changes. Use observations count collector calls, not independent attempts; team positions were sampled
in one-second bins. Reuse the [Hardpoint study's capture discipline](../in-progress/objective-bot-crowding.md#active-boundary-and-next-experiments)
and [local query conventions](../../scripts/deck/runtime-query.sh), not its schema, tactics, quota or observer policy.

### Field findings

- **Plant:** four completed plants at B, none at A. The A round had 201 collector observations with carrier use
  inside A but farther than 256 units in 3D from its approach; no accepted hold was observed there. Authored A has
  a 320-unit cylinder radius, so [the action's in-zone stop/use condition](../../addons/privatewar/lua/privatewar/objective_actions/plant.lua#L55-L84)
  can differ from the server's pre-trace range check. The first sample has no per-tick run boundaries for that case:
  201 is neither continuous hold nor 201 separate attempts. This is direct evidence of a range rejection pattern,
  not proof of the reported container stall, a blocked ray, or why the carrier stopped there. Four B successes do
  not establish a map-wide site preference or reliability rate.
- **Post-plant guard positioning:** 295/339 living attacking bot samples across 144 planted bins were more than
  320 units from the bomb; only 18/339 were within 72. All 339 had `hold` orders, but `objective` was active in
  just 70, with `search` and `take_cover` common. Range is descriptive, not evidence of uncovered lanes, a failure
  to screen a retake, or the cause of the round results.
- **Retake:** one accepted defuse began with about 5.5 s left on the fuse, less than the 7.5 s required; no defuse
  completed. In 137/144 planted bins no sampled living defender was within 320 units. The late hold could not meet
  the deadline, but the observations do not show an earlier viable route or opportunity, or why the defender arrived late.

The earlier injected-visibility audit was a separate refused-use fixture, not a reproduction of the container report.
[Earlier research](../../notes/38-snd-bot-behaviour-research.md) led to shipped site choice, pins, via memory, corner
checks and carrier focus; do not schedule those again.

### Evidence to collect by phase

1. **Approach and recovery.** Log layout source, round/generation, team and any observed swap, live roster counts, public
   sites, role eligibility, order vs local choice and actual action. [Objectives](../../addons/privatewar/lua/privatewar/modules/snd/sh_objectives.lua#L64-L105)
   pin defenders when possible, request one carrier plant or one dropped-bomb recovery, but no explicit escort.
   Track entry lanes, corner look direction before exposure, viable cover/peek angles, interruptions, pickup,
   re-draw and return to route. Compare lone carrier and teams, both sites, carrier loss and a human carrier.
   Distinguish clearing likely positions using geometry from pursuing an actually recognized threat.
2. **Plant first.** Reproduce A with ordinary input near the 256-unit boundary, and compare an in-range A approach
   with a successful B control. Join order, direct/via path, projected goal and plant intent to delivered use,
   server range/clear and [accepted hold](../../addons/privatewar/lua/privatewar/modules/snd/sh_round.lua#L7-L65)
   by tick and actor epoch. Check walkability, floor offsets and obstruction only after separating the range
   early-out from any ray actually run. Record preemption, release, holder change and deadline; test a human
   carrier as a control. Identify the container case independently if reproduced.
3. **After plant.** Team 1 protects the public bomb: `hold`, demand 128, site cylinder, not the HP-only
   [distribution branch](../../addons/privatewar/lua/privatewar/objective_actions/hold.lua#L262-L270). Measure
   distances to bomb, distinct entrance bearings, cover quality, exposure, approach interception and time to
   contest a visible retaker. Compare a tight group with wider defensible angles; distance alone is not useful
   coverage. Review empty lanes, lost sight and failure to return, not just clusters. Historical close pairs near
   spawn in the crowding record are not evidence of poor post-plant positioning.
4. **Retake.** Team 2 gets `defuse`, demand 1, not a reservation against fallback. [Defuse](../../addons/privatewar/lua/privatewar/objective_actions/defuse.lua)
   inherits plant input without the plant via leg; compare the bot's 48-radius cylinder with the server's
   72-unit distance and clear ray. Measure distinct entry paths, checking likely angles, time left at entry,
   attempts, overlapping claimants, teammates screening without obstructing, hold resets, takeover latency on
   death/disconnect, lone survivor and timeout. Add an ordinary-input control that reaches the bomb with more than
   7.5 s remaining; separate late arrival from failed hold. Retain 5 s plant, 45 s fuse, strict deadlines and planted
   overtime even with no attackers.

### Boundaries, verification and decision gate

- The preliminary plan to wait for Hardpoint evidence is superseded; a reusable S&D event collector is not shipped.
  Ask for owner-approved, bounded server-private instrumentation: one actor, rolling 10 s at 10 Hz plus exact
  command/release/accept/reset edges. Record existing trace outcomes, not new traces every tick. Reset on actor,
  generation, swap, resolution or abort, and verify fixture restoration on success and failure.
  Keep hidden audit data isolated from bots, HUD and network. No defender access to attack draw, carrier/drop or
  private plant progress, no attacker access to private defuse progress. Only public planted site/fuse and legal
  perception. No follow-camera change, forged use, teleport or mode-private reads by the commander.
- Compare repeated matched runs on authored A/B, `gm_construct` control and a separately verified auto-layout.
  With fresh permission use locked Deck workflows and restore state as for HP; respect own-team observation.
  Check actual use binding/progress and cancellation against the server timeline on controller and keyboard,
  including side swaps and fixed spectator fallback. Record successes and failures by opportunity, team size,
  round and seed, action completion and scheduler cost, not only wins. Share anonymized findings, classified
  failures, counterexamples and unresolved causes before proposing fixes; keep raw captures private.
- If the maintainer approves after replication, first test shared interaction eligibility and bounded recovery,
  then role allocation and complementary cover/entry choices. Ask whether to reserve one defuser, how to replace
  unreachable actors, whether wider guards may leave the site and when they must collapse, and whether to allow a same-carrier
  site change. Mode owns team-safe demand, commander and local resolution enforce eligibility together; review
  any role fields, sanitizer, typed actions, dependencies and [API](../../docs/api/bots-blackboard.md#mode-objectives)
  first. Preserve modes d.8/10 and bots d.2/7/9/14/17; no new contract or tuning approved.
- Tests first: retain [T-11.12 and bot suites](../../docs/agent-test-map.md#implemented-objective-modes),
  `snd_input`, carrier lane/focus, autodetection, timing and spectator privacy. Add hidden-state permutation
  invariance, no duplicate local claimant if reserved, eligible human holder, blocked/released use, reassignment,
  scarce cover, round cleanup and no stale use. Require ordinary-input native reproduction and paired comparison
  without objective or budget regression before accepting a behavioral change; human judgement remains separate.
