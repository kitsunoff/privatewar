# 41 — Bot fixes: hypotheses and experiment order

Private War 1.6 · 2026-12-30 · Proposal, not authorization to change gameplay or design.

Start with **plant eligibility** and **the route to Alley**, not global Utility AI tuning. A bot can hold the
right order and still fail to arrive, stop too early, or lose time to combat. Measure those failures separately.
This is a cross-mode experiment guide, not a second backlog. The [Hardpoint record](../changes/in-progress/objective-bot-crowding.md#16-field-evidence-hardpoint-on-de_port)
and [S&D rework](../changes/in-progress/snd-rework-research.md#phase-study-after-hardpoint) own scope and status.

## How to read the evidence

The baseline was `3eea3bf`, not the 1.6 candidate: one 300-second Hardpoint match and two sets of three S&D
rounds on `de_port`, 5v5 Veteran, nonplaying host. **Confidence concerns the explanation, not the severity.**
P0 means investigate first, not that a particular fix is proven. All numbers for future trials are proposals.

| Order | Evidence level | First change to test | What would rule it out? |
| --- | --- | --- | --- |
| P0 · A | Confirmed mismatch | Keep moving until a plant can actually start | Rejection happens after eligibility, not before it |
| P0 · B | Strong symptom, unknown cause | Trace the last successful leg to Alley | Bots reach the intended approach and die in combat |
| P1 · C | Strong timing signal | Protect a feasible defuse attempt and reassign promptly | No earlier reachable attempt existed |
| P1 · D | Plausible coordination gap | Give guards and entry support distinct useful angles | Distant guards already intercept the relevant approaches |
| P1 · E | Measured concentration, policy experiment | Compare two or three occupants with today's all-in policy | Less crowding costs control or slows recapture |
| P1 · F | Repeated transit pattern | Spread equivalent route choices at forks | Most episodes have only one viable passage |
| P1 · G | Sparse combat evidence | Compare aimed walking with survival sprint; verify wall-facing separately | Aim is already correct or there is no legal shot |
| P2 · H | Unproven systemic explanation | Inspect actual selection and interruptions before changing ranks | Navigation or interaction explains the missed objective |

## P0 — Fix the first failed step

### A. S&D: distinguish arrival from permission to plant

**Observed.** At A, 201 server observations had use held inside the site but outside the 256-unit approach
range. These were not 201 attempts. The [action](../addons/privatewar/lua/privatewar/objective_actions/plant.lua#L68-L84)
can stop inside a 320-unit cylinder; the [server](../addons/privatewar/lua/privatewar/modules/snd/init.lua#L93-L112)
also checks 3D distance and a clear ray. This does not identify the original container incident.

1. Reproduce at 255, 256 and 257 units, at different heights, then with an obstruction. Use a clear B plant as
   control. Record requested use, delivered input, actual server eligibility, hold start, first reset and completion.
2. Let the mode expose an **actor-local** interaction check independent of pressing Use. Reuse server geometry
   and existing trace results. A carrier inside but too far should continue to the approach. If blocked, try a
   bounded alternative, not the same stop point. Stop repositioning once the server accepts the hold.
3. Test inherited [defuse](../addons/privatewar/lua/privatewar/objective_actions/defuse.lua) separately: its navigation
   cylinder is not the 72-unit interaction sphere. Do not widen either server rule, grant progress or force input.

**Keep if:** ordinary input completes the valid controls, invalid positions no longer loop on Use, and retries
terminate when unreachable. Preserve interruption, strict deadlines, carrier focus, handoff and round cleanup.

### B. Hardpoint: explain the missing Alley entry

**Observed.** Team 1: 0/279 living samples inside, closest horizontal distance 498 units, `objective` active in
275/279. All 271 known orders pointed at the current visit. Team 2 controlled 54/60 sampled frames.

Compare one bot each way without contact, then matched 5v5 runs. Trace spawn → route → last advancing waypoint →
projected goal → arrival. Group failures by death, stalled leg, rejected projection, repeated replan and rotation.

- If a valid goal repeatedly fails on the same edge, test one bounded retry via a different reachable approach.
- If the projected goal is invalid, fix candidate validation or map data **only at the proven seam**.
- If travel works without contact, inspect spawn travel time, choke exposure and deaths before touching pathfinding.

**Keep if:** the failing side enters more reliably across repeats, with no loss on the reverse route or other visits.
Compare time to first entry, deaths before entry, repaths, stuck escalation and scheduler cost. A single win is not a pass.

## P1 — Test one tactical policy at a time

### C. S&D retake: make time to use visible to the decision

In 137/144 planted snapshots no living retaker was within 320 units. One accepted defuse started with about
5.5 seconds left; it required 7.5. A `defuse` order existed in all 144 snapshots but its holder ran `objective`
in only 41. This does not prove a safe earlier route existed.

- Log remaining fuse minus estimated travel, interaction time and a small uncertainty margin. Use a cached route
  estimate where available; mark missing estimates unknown. Do not spend a new path search per bot per tick.
- If feasible windows are lost to optional detours, test one reachable primary defuser, with an alternate taking
  over on death, disconnect or sustained route failure. Prefer resuming the objective after a fight over chasing
  a stale contact. Do not evict a valid human or bot holder, or suppress a lone survivor's legal attempt.
- Compare feasible starts, time to first use, interrupted holds, duplicate claimants and takeover delay. Reject if
  bots abandon accepted holds, blindly ignore immediate threats or grant themselves private defuse information.

### D. S&D entry and post-plant defense: measure coverage, not distance alone

All four observed plants were at B. Of 339 living guard samples, 295 were beyond 320 units and only 70 ran
`objective` despite `hold` orders. **Do not push guards farther out by default.** A distant crossfire can be useful;
an unrelated search in another lane may not be.

1. Before plant, compare a lone carrier with a team. Test one entry partner checking a likely angle and another
   covering an alternative approach. Leave the carrier's route and use ray clear. Reuse existing corner checks.
2. After plant, score reachable cover by which public entrance or bomb approach it protects. Prefer complementary
   angles; keep a nearby responder when possible. Reconsider a chase if it leaves an approach uncovered. On retake,
   let spare defenders clear an entry or protect the defuser instead of competing for Use.
3. Measure watched entrances, time to respond to a **perceived** threat, support near a valid hold and exposed
   approaches. Reject oscillating role swaps, unattended objectives or waits for a nonexistent teammate.

Keep [phase-specific objectives](../addons/privatewar/lua/privatewar/modules/snd/sh_objectives.lua#L79-L105)
in the mode. Test A and B, small teams, human holders, dropped bomb, reassignment and side swaps. The original
three-round windows did not test a swap. No enemy carrier, private progress or hidden position may drive a decision.

### E. Hardpoint: compare an inner group with outer support

Four or five allies occupied the zone in 95/300 frames, but just 38/692 on-point samples were within the inner
quarter of the radius. The [current hold action](../addons/privatewar/lua/privatewar/objective_actions/hold.lua#L163-L270)
already distributes destinations **inside** the zone. Test allocation, not another random offset.

- Control: existing demand for all eligible bots. Variant 1: two inside while safely controlling; variant 2: three.
  Count actual living allied occupants, including humans, before assigning bots. These are targets, not hard caps.
- With uncontested control, let spare bots cover distinct reachable approaches. If empty, lost or contested,
  prioritize entry again. Replace lost occupants promptly; keep assignments stable until invalidated. Clear them on
  rotation. No early rotation or knowledge of the next hill. Fall back to ordinary hold if support positions fail.
- Compare empty time, exclusive score, time to recover control, occupied sectors, deaths and travel. Reject a
  prettier spread that leaves the hill empty. **Requires explicit approval** to revise the
  [all-eligible Hardpoint contract](../docs/api/hardpoint.md#shared-bot-integration-and-map-ownership) and review
  [modes d.8](../design/02-modes.md#L131-L135).

### F. Shared movement: separate following from actual blocking

All 20 close aligned episodes were off-site. Of 176 aligned pair samples, 138 looked more like following than
side-by-side movement. Compare forks, single-file corridors and spawn exits. Only at a real fork, test a short-lived
preference against an already crowded **equally viable** next leg. Do not force detours, hard reservations or
repulsion at doorways. Expire preferences on route change, death and round end.

Count episodes per comparable moving pair, travel time, reversals and failed arrivals. Keep the baseline cutoffs
(under 96 units, at most 20° apart, at least three consecutive samples) and repeat with looser/tighter cutoffs.
Do not reimplement [oncoming yielding](../changes/planned/bot-narrow-passage-yielding.md) or
[combat spacing](../changes/planned/bot-combat-position-spacing.md): both already shipped in #45 and #46.

### G. Shared view and cover: split two reports

- **Looking into walls:** yaw differences are not proof. Inspect one suspect actor with synchronized video or
  a bounded world-only forward trace. Compare aim owner, intent, commanded view, actual eyes, waypoint and
  displacement. Exclude ladder, recoil, deliberate corner checks and recovery. Only if the follower repeatedly
  selects an obstructed look point, test a nearer clear point on the same path. Never override active aim.
- **Running to cover:** only two moving sprint samples in `take_cover` had a fresh visible contact, versus eight
  without sprint. Reproduce a short exposed crossing and a long high-pressure escape. If a legal shot is repeatedly
  lost, test ending sprint before an aimed lateral move. Retain emergency sprint and all settle, line-of-fire,
  reload and sprint-to-fire gates. Compare survival, arrival, aim retention and legal fire opportunities, not shots alone.

Preserve [bots d.6 and d.13](../design/07-bots.md#L125-L135): no firing while sprinting. The candidate changes
**when to walk**, not the weapon rules. Compare [cover selection](../addons/privatewar/lua/privatewar/bot_behaviors/take_cover.lua#L145-L176)
with [input filtering](../addons/privatewar/lua/privatewar/modules/bots_input/shared.lua#L184-L212).

## P2 — Utility AI only if the earlier tests implicate it

`objective` accounted for 2,539/2,811 living samples. That is not a count of missed fights. In 998 samples a
lower-rank candidate had a higher cached weight than the active top-rank action. That is consistent with the
[rank-first selector](../addons/privatewar/lua/privatewar/modules/bots_brain/shared.lua#L116-L128), not evidence of a bug.

For a reproduced failure capture the ready set, cooldowns, minimum run, commitment, selection result and stack
transition at the actual decision. Never rescore or consume RNG for diagnostics. If the same optional behavior
repeatedly interrupts a feasible objective, trial a **phase-local** eligibility or commitment change first. Keep
the global rank table intact unless matched evidence shows the same defect across modes and a revision is approved.

## Verification and stop conditions

1. Freeze the candidate build and repeat the baseline before comparing. Keep the map, roster, difficulty, content,
   Potato setting, scheduler budget, spectator setup and seeds where available comparable. Alternate control and
   candidate order; start with three matched pairs per policy. Report each run, including failures and incomplete logs.
2. Reuse the [1 Hz capture and analyzer](../scripts/deck/runtime-query.md). Add only bounded, actor-specific
   10 Hz windows and exact input/hold edges for unresolved cases. Check capture cost against observer-off runs;
   keep raw traces private. Do not infer continuous action or muzzle visibility from two sampled frames.
3. Before each change write a failing GLuaTest with a successful control. Retain [mandatory cases](../TASKS.md#mandatory-test-cases)
   and [objective regressions](../docs/agent-test-map.md#implemented-objective-modes). Check hidden-state invariance,
   cleanup, scheduler deferrals, path requests and trace count. Stop on information leaks or a repeatable budget regression.
4. Run `nix develop --command make check` and the authorized full `make test` through Nix. Obtain fresh Deck
   permission and availability before live work. Present matched results and clips for review; do not combine
   unverified fixes or treat an automated pass as human approval.
