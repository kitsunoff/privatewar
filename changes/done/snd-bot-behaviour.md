# Search and Destroy bot behaviour: site choice, route variety, corner checks, empty grenade

Status: `done`

Recorded: 2026-11-22

Completion (2026-11-29): merged into `main` through PR #17 (squash `fd0d74d`), with the carrier lane and carrier
focus playtest fixes. The maintainer playtested S&D on the Steam Deck, kept the carrier's route-local reload cover and
its fighting back under fire on the site, and labelled the mode as beta in the mode list. Still open for confirmation:
the `round_noise` amplitude 0.10.

Progress (2026-11-28): all steps (1, 2, 2e, 3a to 3d, 4a to 4d) are implemented on the local integration branch
`integration/overnight-2026-11-28` (the step 1 and 2 work came from `fix/snd-bots-grenade-site`, steps 2e, 3 and 4 from
`fix/snd-bots-routes-corners`). Contracts are in `docs/api/bots-blackboard.md` ("Route variety and corner checks") and
`docs/api/modes.md` (S&D). Human checkpoint and the maintainer's in-game verification are pending; this is not a
completed verification. Open for the maintainer: the `round_noise` amplitude `PW.BotNav.NoiseAmplitude` is 0.10
instead of this record's 0.25 (pending maintainer confirmation; 0.25 measured about +48 % mean A* iterations per
found path on the Deck, above the +30 % budget of decision 4, 0.10 about +24 %; one constant, reversible).

Playtest fix (2026-11-28, branch `fix/snd-carrier-wander`): the carrier headed to plant, then veered away and could
wander between rooms without planting. The `plant` action drew its via lane once per objective visit from the bot's
current position, so each interruption (fight, cover, reload, re-rank) started a new lateral detour, also after the
via leg was done. The lane is now drawn once per bot, round and objective (`PW.BotObjectives.RememberLane`,
`LaneKey`); suite `bots_snd_carrier_lane.lua`.

Carrier focus (2026-11-28, branch `feat/snd-carrier-focus`; maintainer decision 9 below, `design/07-bots.md` d.17): a
remaining cause of the carrier walking back and forth was that ordinary combat behaviours overrode its objective
(`take_cover` for about 14 s with a peek point that may be in another room, `search` walking to the enemy's last known
position, `third_party`). While carrying the bomb in S&D the carrier no longer runs `search` or `third_party`, uses
only route-local cover (cover and peek within 350 units, at most 300 units of detour toward the site) for at most 5 s
and 1 hide and peek cycle, and does not flank back after a reload. Contract: `docs/api/bots-blackboard.md` ("Carrier
focus"); suite `bots_snd_carrier_focus.lua`. Agent smoke on the Deck (gm_construct S&D, bots only, a 1 Hz log of the
carrier's behaviour and 2D distance to the attack site over 4 rounds): no carrier ran `search` or `third_party`; carrier
`take_cover` runs lasted at most about 5 s; one plant (site B); in the other rounds the carrier was killed in fights
near or inside the site. Not a human checkpoint.

Deviations from the step text, as implemented: `CornerPreaim` returns a ground point (the glue adds the eye height);
`WatchPoints` and `PickGlance` take one input table; the "already seen" cone is a fixed 45 degrees. The defender
split (step 2e) is `PW.SND.SplitDefenders` / `AssignDefenders` with the server-only field `state.defendSites`.

## Goal and scope

Fix four bot problems the maintainer observed in Search and Destroy (S&D) playtests on 2026-11-22. Bots play
reasonably in respawn modes; in S&D:

1. Attackers always plant at the same site.
2. Bots take the identical route every round.
3. Bots do not check corners and angles.
4. A bot stands holding a grenade with zero ammo, aiming and trying to fire.

The record splits the work into four independent steps. Step 1 (grenade) and step 2 (site choice) are small fixes
and ship first; step 3 (routes) and step 4 (corner checks) are larger and need Deck measurement. Out of scope:
escort roles for non-carrier attackers, a core AI PRNG, and any change to S&D rules (`02-modes.md` d.8).
Defender distribution between sites (decision 5) is a small separate step after step 2.

Research and evidence: [notes/38](../../notes/38-snd-bot-behaviour-research.md). It reports code inspection and
external reading only: no Deck, in-game, GLuaTest or performance runs. Hypotheses are marked as such. This record is
tracking, not authorization to implement, access the Deck or publish.

Paths are relative to `addons/privatewar/lua/privatewar/` unless they start with `addons/`, `docs/` or `design/`.

## Decisions and prerequisites

- [x] Maintainer answered all open questions on 2026-11-28; the answers are in "Decisions (2026-11-28)" below and
  are approvals.
- [x] Design change approved 2026-11-28: a new per-difficulty field `corner_check` (decision 7). The
  `design/07-bots.md` d.6 / d.10 text, the `docs/api/` difficulty contract and `TASKS.md` T-5.12 are updated by the
  docs lane; the Lua files change only in the bots lane, tests first. Per-bot path cost noise inside A* (step 3
  option C) is still not approved.
- [x] Lane ownership confirmed 2026-11-28: `modules/snd/` belongs to the `modes` lane, `modules/equipment/` to the
  `loadout` lane, `objective_actions/` to the `bots` lane.
- [ ] Contract changes listed per step ("Frozen/public APIs touched") are frozen by the orchestrator before the lane
  agent starts.
- [ ] Per run: obtain explicit permission and confirmation that the Steam Deck is free before any game access or
  tests. Permission is not granted by this record.

## Step 1: never stay on an unusable weapon (problem 4, ship first)

### Step 1: Root cause

Bots can never fire the grenade SWEP: `PrimaryAttack` returns for bots
(`addons/privatewar/gamemodes/privatewar/entities/weapons/weapon_pw_grenade.lua:96-100`). Any path that leaves a bot
holding it makes the bot aim and press attack forever. Nothing in the bot stack restores a usable weapon; the only
switch back is one timer in the bot throw path.

1. **Hypothesis H4a (most likely; confirm in game).** `_BotThrow` (`modules/equipment/sv_grenades.lua:81-98`) calls
   `SelectWeapon(grenade)`, throws at once through `_Spend`, and schedules one check after `BotHold = 0.3` s
   (`modules/equipment/sh_grenades.lua:20`) that returns only if the grenade is active at that instant
   (`sv_grenades.lua:94-95`). ARC9 defers switches until its holster animation ends and re-selects from its own
   `StartCommand` hook (`notes/08-weapon-adapters.md` section 2, "Weapon switch"; the adapter reads
   `GetHolsterTime()`, `addons/privatewar-arc9/lua/privatewar/weapon_adapters/arc9/init.lua:144`). With a holster
   time above 0.3 s the check sees the ARC9 gun, does nothing, and ARC9 then completes the switch to the now-empty
   grenade. The only bot-throw test switches from `weapon_crowbar`
   (`lua/tests/privatewar/grenades_inventory.lua:229-249`),
   which never exercises a deferred switch. How to confirm: on the Deck, log the bot's active class at the
   `BotHold` timer and 1 s later after `PW.Equipment.Use(bot, "lethal")` from an ARC9 rifle.
2. **H4b (code-confirmed path).** `bot_behaviors/melee.lua:50` stores `st.previous = f.active` from the 5 Hz tactics
   facts (`modules/bots_tactics/init.lua:85-94`); inside the throw window this is the grenade class. `melee.lua:78`
   writes it into `intent.weapon`, which is sticky (only `sprint`, `drive`, `slideAt` are cleared per frame,
   `docs/api/bots-blackboard.md` "Intent" rule 1; `board.intent` resets only on round prepare / team change / match
   end, `modules/bots_brain/init.lua:95-107`). `bots_input` then re-selects the grenade
   (`modules/bots_input/shared.lua:125-136`; ARC9 `reselectEveryTick = true`,
   `addons/privatewar-arc9/lua/privatewar/weapon_adapters/arc9/shared.lua:349`).
3. **H4c (minor).** `_ReturnWeapon` returns `nil` when no non-grenade weapon is owned (`sh_grenades.lua:61-72`).

### Step 1: Steps

- [ ] 1a. Pure picker in `modules/bots_tactics/sh_weapons.lua` (new `sh_` file, keeps `init.lua` small):
  `PW.BotTactics.UsableWeapon(facts) -> class?` over plain data
  `{ active = class?, weapons = { { class, kind, grenade, clip, capacity, reserve } }, previous = class?,
  throwingUntil = number?, now = number }`. Returns `nil` when the active weapon is usable or a bot throw is still in
  its window; otherwise the class to select: `previous` if usable, else the first gun with ammo (clip or reserve),
  else melee, else `nil`. A grenade SWEP (`PWGrenade`) or `kind == "throwable"` is never usable for bots.
- [ ] 1b. Glue in `modules/bots_tactics/init.lua` (5 Hz facts tick, existing): gather the plain list from
  `bot:GetWeapons()` through the adapters already used in `weaponFacts` (`init.lua:50-60`); when `UsableWeapon`
  returns a class, write `intent.weapon = class` and remember it was a guard write (`f.guardWeapon`); once the class
  is active, clear `intent.weapon` only if it still equals the guard write. Never touch an `intent.weapon` owned by
  a running melee behaviour (`ctx.running == "melee"` check through the board, or a marker set by melee).
- [ ] 1c. `bot_behaviors/melee.lua`: never record a grenade/throwable as `previous`; in `OnEnd` resolve the weapon
  through `UsableWeapon` instead of restoring a stale class, and clear `intent.weapon` once that weapon is active
  (no sticky selection after melee).
- [ ] 1d. `modules/equipment/sv_grenades.lua` (loadout lane, separate small PR or same PR after orchestrator
  approval): replace the single `BotHold` check by a bounded poll (for example every 0.25 s up to 3 s) that returns
  as soon as a grenade is active after the throw, and expose the throw window (`PW.Equipment.BotThrowing(ply, now)`
  or a field the tactics facts read) so 1b does not fight the throw. Decision 2: bots keep switching to the
  grenade SWEP; the alternative (no switch) is rejected.
- [ ] 1e. Treat the bot as "dry" for `MeleeWanted` when the active weapon is a grenade (`sh_moves.lua:60-67`), so a
  stuck frame with a close enemy still produces a reaction until 1b switches.

### Step 1: Files owned

`modules/bots_tactics/sh_weapons.lua` (new), `modules/bots_tactics/init.lua`, `modules/bots_tactics/shared.lua`
(include line only), `bot_behaviors/melee.lua`, `modules/equipment/sv_grenades.lua`,
`modules/equipment/sh_grenades.lua`,
tests `lua/tests/privatewar/bots_usable_weapon.lua` (new), `lua/tests/privatewar/grenades_inventory.lua`.

### Step 1: Frozen/public APIs touched

- `docs/api/bots-blackboard.md`: `bots_tactics` becomes a writer of `intent.weapon` (guard only); document that
  `intent.weapon` is cleared by its writer after the selection is reached.
- `docs/api/equipment.md`: `Use` "returns to the previous weapon after `BotHold`" becomes "returns once the switch has
  happened, within a bounded wait"; any new `BotThrowing` accessor.

### Step 1: Mandatory test cases (write first)

- `UsableWeapon`: active grenade with zero ammo returns the previous gun; active grenade with ammo left also returns a
  gun (bots never fire grenade SWEPs); during the throw window returns `nil`; previous that is itself a grenade is
  skipped; a dry gun with reserve 0 and another gun with ammo returns the other gun; only melee left returns melee;
  nothing usable returns `nil`; a usable active weapon returns `nil`.
- Guard glue (fake facts): a guard write is cleared after the class becomes active; a melee-owned `intent.weapon` is
  never overwritten or cleared by the guard.
- Melee: `OnStart` with `f.active` = grenade class does not store it; `OnEnd` leaves no sticky `intent.weapon` once
  the restored weapon is active.
- Equipment bot path with a fake deferred switch (store with injectable engine calls, `_NewStore`): the switch to the
  grenade completes after `BotHold`; the bot still ends on the previous weapon; the poll stops after its bound.
- Keep the existing "Mandatory: in a LIVE match the bot gets the grenade SWEPs ..." case green.

### Step 1: Deck/in-game smoke checks

- With an ARC9 rifle: `PW.Equipment.Use(bot, "lethal")` with the last frag; within 3 s the bot holds a gun.
- Log the active class at `BotHold` and 1 s later before the fix to confirm or reject H4a (record the result here).

## Step 2: choose the attack site per round (problem 1, ship first)

### Step 2: Root cause (confirmed)

`modules/snd/sh_objectives.lua:49` returns the plant objective for `state.map.sites[1]` only. The round state has no
attack target (`modules/snd/shared.lua:72-83`); `modes/snd.lua:64-77` randomizes only the carrier. The commander and
the local pick choose only among the objectives they receive (`modules/bots_commander/shared.lua:196-211`,
`modules/bots_objectives/shared.lua:124-135`).

### Step 2: Steps

- [ ] 2a. Pure `PW.SND.PickAttackSite(sites, random) -> site id` in `modules/snd/shared.lua` (or a new
  `sh_` file if the 500-line rule needs it): uniform random over the sites (50/50 for two sites, no weighting
  against the previous round's site, decision 1), deterministic for an injected `random`.
- [ ] 2b. `modes/snd.lua` `PrepareRound`: pass the chosen id into `NewRound` (new optional argument `attackSite`,
  default `sites[1].id` so existing callers and tests keep working); store `state.attackSite`.
- [ ] 2c. `sh_objectives.lua:49`: build the plant objective from `state.attackSite`. When a different attacker picks up
  a dropped bomb, re-pick the site with `PickAttackSite` (decision 3; the same carrier picking it up again keeps
  the site); the round state therefore needs a server-side setter for `attackSite`.
- [ ] 2d. Information safety: `attackSite` stays server-only. `lib.Snapshot` (`modules/snd/sh_round.lua:121-126`)
  copies explicit fields, so it is not sent; add a test that proves it. Defender objectives keep listing both sites.

### Step 2: Files owned

`modules/snd/shared.lua`, `modules/snd/sh_objectives.lua`, `modes/snd.lua`, tests `lua/tests/privatewar/mode_snd.lua`,
`lua/tests/privatewar/bots_snd.lua`.

### Step 2: Frozen/public APIs touched

`docs/api/modes.md` S&D section: `PW.SND.NewRound` gains an optional `attackSite`; new `PW.SND.PickAttackSite`.
`changes/in-progress/snd-de-autodetect.md` item "Consider that existing bots attack the first site" is then covered
here; link both records when this one moves.

### Step 2: Mandatory test cases (write first)

- `PickAttackSite`: with a scripted random sequence both sites are chosen; over 1000 seeded draws each of two sites
  is chosen with a share inside a bounded interval around 50 % (deterministic); a single valid site always returns it.
- `Objectives(state, 1)` while carried uses `state.attackSite`, not `sites[1]`; a pickup by a different attacker
  re-picks the site (scripted random), a pickup by the same carrier keeps it; `NewRound` without `attackSite` keeps
  the old behaviour.
- `Snapshot` for both teams never contains `attackSite`; defenders' objectives are identical for either attack site.
- Keep all T-11.12 cases in `docs/agent-test-map.md` green, including "SND bots: sole attacker carries plants and
  guards through shared input rules".

### Step 2: Deck/in-game smoke checks

- Ten rounds on `gm_construct` with bots only: plants happen at both sites (count in the log).

## Step 2b: split defenders between sites (decision 5)

Separate small step after step 2. Defenders currently each hold the site nearest their spawn every round
(notes/38 section 2).

- [ ] 2e. When the defending team has two or more bots, assign at least one bot to each site; the remaining bots keep
  the nearest-site rule. Pure assignment function over plain data in `modules/snd/` (or the bots commander input
  built there), deterministic for an injected `random`; owned by the `modes` lane, tests first in
  `lua/tests/privatewar/bots_snd.lua`.
- Mandatory test cases: with 2 or more defenders both sites get at least one; with 1 defender the nearest site is
  kept; assignment is stable within a round; information safety of 2d is unchanged (defenders already list both
  sites).

## Step 3: route variety between rounds and between bots (problem 2)

### Step 3: Root cause (confirmed)

Paths are deterministic for a fixed start and goal: centre-to-centre distance cost and heuristic
(`modules/bots_nav/init.lua:41-42`), only the `danger` layer (`bots_nav/init.lua:48-51`), stable tie handling
(`modules/bots_nav/shared.lua:69-82`), and waypoints at the closest point of each next area
(`modules/bots_goal/init.lua:114-129`, `modules/bots_goal/sh_follow.lua:62-76`). S&D spawns and site approaches are
fixed, so each round repeats the same path. The decided teammate-occupancy cost term of `07-bots.md` d.6 is not
implemented. Options and trade-offs: notes/38 section 3.

### Step 3: Steps

- [ ] 3a. Seeded hash (pure, `modules/bots_nav/shared.lua`): `PW.BotNav.Hash01(seed, key) -> [0, 1)`, exact on
  LuaJIT (16-bit split multiplication; no `math.randomseed`, see notes/38). The round seed is drawn once on
  `PW_RoundPrepared` and on match start (round modes: once per round; respawn modes: once per match, decision 6) and stored in the nav store;
  tests inject it.
- [ ] 3b. Option A, portal offsets (per bot, cheap): pure `PW.BotGoal.PortalPoint(edgeFrom, edgeTo, t)` and
  `PW.BotGoal.SharedEdge(extentA, extentB)` (axis-aligned rectangles from `CNavArea:GetExtentInfo` or `GetCorner`)
  in `sh_follow.lua`; `waypoints()` picks `t = 0.2 + 0.6 x Hash01(seed + userId, areaId)` along the shared edge
  instead of the closest point, clamped at least one hull half-width (16 units) from the edge ends. Fallback to the
  current point when the edge is shorter than 48 units or on a ladder/drop link.
- [ ] 3c. Option B, per-round noise layer (between rounds): register cost layer `round_noise` =
  `amplitude x Hash01(roundSeed, areaId) x areaSpan` (non-negative, so the heuristic stays admissible); default
  amplitude 0.25 (decision 4). Global for all bots, so it changes the corridor per round, not per bot.
- [ ] 3d. Via-point lanes (route branches) for attackers in S&D, implemented together with 3b and 3c (decision 4,
  not conditional on the human checkpoint): at round start the objective action chooses one of up to three lateral
  via areas between spawn and site and routes in two legs. Owned by the `bots` lane (`objective_actions/`). Needs
  its own pure selection function and tests first (via-area choice deterministic for an injected seed; two legs
  join the final goal; falls back to the direct path when no lateral area exists).
- [ ] 3e. Do not implement A\* per-request noise or k-path search (options C, E) without a measured need and user
  approval (C changes the `RequestPath` contract; E multiplies the A\* budget).

### Step 3: Files owned

`modules/bots_nav/shared.lua`, `modules/bots_nav/sh_service.lua` (only if a seed accessor is needed),
`modules/bots_nav/init.lua`, `modules/bots_goal/sh_follow.lua`, `modules/bots_goal/init.lua`, tests
`lua/tests/privatewar/bots_nav.lua`, `lua/tests/privatewar/bots_goal.lua` (existing) or a new
`bots_route_variety.lua`.

### Step 3: Frozen/public APIs touched

`docs/api/bots-blackboard.md` "Goal API" and `bots_nav` rows: new cost layer id `round_noise`, waypoint rule change,
new pure helpers. No change to `RequestPath`.

### Step 3: Mandatory test cases (write first)

- `Hash01` is deterministic for the same seed and key, differs across seeds, stays in `[0, 1)`, and has a roughly
  uniform histogram over 10 000 keys (bounded buckets).
- Synthetic graph with two equal-length corridors: with `round_noise` and two different seeds the chosen corridor
  differs; with the same seed it is identical; the layer never returns a negative cost (existing T-5.5 "cost layers
  change the chosen path" stays green).
- `SharedEdge` of two touching rectangles returns the overlap segment; non-touching rectangles return `nil`;
  `PortalPoint` stays inside the segment minus the margin for `t` in `[0, 1]`; two bot seeds give different points.
- `Waypoints` keeps the final point and the step count unchanged with offsets enabled.

### Step 3: Deck cost

- 3b: one shared-edge computation per path step when a path arrives (2 extent reads per step, about 30-80 steps per
  path). No per-tick cost.
- 3c: one hash per nav area per bake; the bake already runs about once per second in chunks of 256 areas per tick
  (`sh_service.lua:238`, `:260-263`). Possible cost: more A* expansions because the noise loosens the heuristic.
  Measure `PW.BotNav` counters (`GetCounters`: `iterations`, `partial`) over ten S&D rounds before and after; accept
  if mean iterations per found path rise by at most 30 % and the partial rate does not rise (decision 4).

### Step 3: Deck/in-game smoke checks

- Ten bot-only rounds: the carrier's path (debug overlay `pw_bot_debug`) differs between at least some rounds; no new
  stuck reports; nav counters recorded in this record.

## Step 4: look at likely threats while moving (problem 3)

### Step 4: Root cause (confirmed)

Without an aim target the walking view always looks 160 units ahead along the path (`modules/bots_goal/init.lua:24`,
`:246-256`; `sh_follow.lua:20-30`). Travelling code clears look points on every leg
(`objective_actions/movement.lua:26`, `bot_behaviors/hunt.lua:65,70`), and sprinting drops any target by contract
(`modules/bots_tactics/sh_moves.lua:117-121`; `docs/api/bots-blackboard.md` "Intent" rule 3). Legs of 300+ units are
sprinted with chance `mobility` (`sh_moves.lua:56-58,123-128`). Perception sees a 110 degree cone
(`bot_difficulties/*.lua:34`), so side openings stay unseen until passed. The follower already moves relative to the
eye yaw (`bots_goal/init.lua:257-259`), so looking sideways while walking needs no input change.

### Step 4: Steps

- [ ] 4a. Pure module `modules/bots_goal/sh_watch.lua`:
  - `WatchPoints(pathAreas, neighbours, centres, hidingSpots, opts) -> { { pos, index } }`: centres of neighbour
    areas not on the path plus at most `opts.spotsPerArea` (default 1) hiding spots per path area, capped at
    `opts.max` (default 24), each tagged with the path index.
  - `CornerPreaim(points, index, pos, opts) -> Vector?`: when the path turns by more than `opts.turn` (45 degrees)
    within `opts.ahead` (250 units), a point `opts.beyond` (200 units) past the turn on the next segment, at eye height.
  - `PickGlance(watch, pos, forward, index, checked, now, opts) -> pos?`: unchecked points near the current index,
    side angle 30-120 degrees, distance 100-1200 units (CS "not closer than 100"), best by angle and distance, ties by
    an injected random; `checked` keyed by rounded position with a 10 s memory.
- [ ] 4b. Glue in `bots_goal/init.lua` (stay under the 500-line rule; move helpers to a new `sv_watch.lua` if
  needed): compute watch points once in `onPath` using the nav graph adjacency (expose a read-only
  `PW.BotNav.Neighbours(id)` from the cached `AreaGraph`) and `GetHidingSpots`; in `legsFor`, when the follower owns
  the view and the intent is not sprinting, use in order: corner pre-aim, an active glance (0.4-0.8 s), a new glance
  chosen at most every `glanceEvery` seconds, else the look-ahead point. Mark a watch point checked when it was the
  glance target or when it was inside the FOV cone for one follower tick (cheap stand-in for CS peripheral vision;
  no trace).
- [ ] 4c. Walk near likely contact: `PW.BotTactics.Travel` does not sprint when the travel target is inside an
  objective zone radius plus 900 units, in S&D only, for both attackers and defenders (decision 8; no rule for
  other modes). This keeps the existing sprint contract: sprinting still faces the path.
- [ ] 4d. Glance frequency by difficulty (decision 7): `glanceEvery` is derived from the new per-difficulty field
  `corner_check` (0..1, see `design/07-bots.md` d.6 and `docs/api/bots-blackboard.md`), not from existing fields.
  The field is added to every `bot_difficulties/*.lua` file with a test that reads it (`TASKS.md` T-5.12).

### Step 4: Files owned

`modules/bots_goal/sh_watch.lua` (new), `modules/bots_goal/shared.lua` (include line), `modules/bots_goal/init.lua`,
optional `modules/bots_goal/sv_watch.lua`, `modules/bots_nav/init.lua` (read-only `Neighbours`),
`modules/bots_tactics/sh_moves.lua`, tests `lua/tests/privatewar/bots_watch.lua` (new).

### Step 4: Frozen/public APIs touched

`docs/api/bots-blackboard.md`: `board.path` gains `watch` (plain vectors with indices); the `bots_goal` row's
"walking view target" description changes from "160 units ahead" to "ahead, a corner pre-aim or a glance";
`PW.BotNav.Neighbours`. "Intent" rule 3 (sprint faces the path) is kept.

### Step 4: Mandatory test cases (write first)

- `WatchPoints`: an L-shaped corridor with one side doorway yields the doorway centre and no on-path area; the cap
  and `spotsPerArea` are respected; indices match path positions.
- `CornerPreaim`: a straight path returns `nil`; a 90 degree turn 150 units ahead returns a point on the next segment
  beyond the turn; a turn farther than `ahead` returns `nil`.
- `PickGlance`: points behind the bot, closer than 100 units or checked within 10 s are rejected; the best side point
  wins; identical input and random give identical output.
- Follower view (fake board): sprinting keeps the look-ahead view; an aim target suppresses glances; with a watch
  point the walking view target turns toward it and returns to the path afterwards.
- `Travel` does not sprint inside the S&D site radius rule; sprints as before elsewhere (existing T-11.6 cases green).

### Step 4: Deck cost

- Once per path: neighbour lookup (already cached by `AreaGraph`) and `GetHidingSpots` for path areas, at most about
  80 areas; output capped at 24 points.
- Per follower tick (10 Hz per moving bot): at most 24 vector dot products and distance checks. No traces by
  default. If LOS filtering is added later: at most 1 trace per glance, at most 2 per second per bot.
- Measure with the scheduler and profiler counters (`07-bots.md` d.11) for 10 bots; accept if the bot share of the
  per-tick budget does not exceed the current measurement by more than 10 %.

### Step 4: Deck/in-game smoke checks

- `pw_bot_debug` on, one attacker bot entering a site: the view visibly turns toward side doorways and around corners
  before the bot reaches them; no view jitter (spots closer than 100 units are never targets).

## Human checkpoint (maintainer verifies in game)

1. Grenade: over several S&D rounds with ARC9 weapons, no bot ever stands holding a grenade; after throwing its last
   grenade a bot is back on a gun within about 1 s and fights normally.
2. Site choice: over about ten rounds attackers plant at both sites, without an obvious repeating pattern.
3. Routes: the carrier and escorts do not trace the exact same line every round; within a round bots do not walk in
   a single file on one line; nobody gets stuck more than before.
4. Corner checks: walking bots look into side doorways and pre-aim corners before entering sites; they walk (not
   sprint) near sites; the view turning looks human (not twitchy); bots react to an enemy around a corner more often
   than before.
5. Performance: the Deck frame rate with the usual bot count is not noticeably worse than before.
6. Carrier focus: the bomb carrier keeps heading to the site; it fights back when engaged, hides only briefly near
   its way, and does not walk off to search for an enemy or toward a heard fight.

The checkpoint items go to the local manual checklist (private) when work starts.

## Risks

- Step 1: the guard can fight a legitimate selection (melee, a future device or streak weapon). Mitigation: the
  guard only acts when the active weapon is a grenade/throwable or dry, and only clears its own write.
- Step 1: H4a is a hypothesis; if the in-game log rejects it, 1b still fixes the symptom, but 1d may be unnecessary.
- Step 2: a random site can pick an unreachable site on a bad map; `PW.SND.Validate` and the map readiness checks
  already require reachable approaches, so only authored or detected valid sites are candidates.
- Step 3: noise can produce visibly longer detours or more partial paths on large maps; amplitude is a tunable and
  measured. Portal offsets near ledges can make bots clip corners; keep the hull margin and fall back on short edges.
- Step 4: glances slow target acquisition straight ahead if overdone; skill-based frequency and the FOV "already
  seen" rule limit it. More walking makes rounds slower; the 900-unit radius (decision 8) controls this.
- Lines and functions must stay within the rules gate (500 lines per file, 60 per function); `bots_goal/init.lua`
  is already 439 lines.

## Decisions (2026-11-28)

All answers were given by the maintainer on 2026-11-28 and are approvals.

1. Site choice: uniform 50/50 (uniform over the sites); no weighting against the previous round's site.
2. Grenade bot path: keep switching to the grenade SWEP; fix the return (1d) plus the guard (1b).
3. When another attacker picks up the bomb, re-pick the site.
4. Route variety: implement via-point lanes (route branches) right away, in addition to portal offsets and the
   per-round noise layer (not "only if not enough").
5. Split defenders between sites (at least one per site when the team has 2 or more bots), as a separate small step
   after step 2.
6. Noise seed: per round in round modes, per match in respawn modes.
7. Add a new difficulty field `corner_check` (approved design change; contract text in `design/07-bots.md` and
   `docs/api/`, tests in T-5.12).
8. No sprint within the site radius plus 900 units, S&D only, both teams.
9. (Approved by the maintainer on 2026-11-28, explicit approval.) The bomb carrier stays on task: while carrying the
   bomb in S&D it does not run `search` or `third_party` and takes cover less (short, local cover near its route
   only); fighting back when engaged is unchanged. Recorded as `design/07-bots.md` d.17 with initial engineering
   values.

## Evidence

Research: [notes/38-snd-bot-behaviour-research.md](../../notes/38-snd-bot-behaviour-research.md), code inspection of
`main` at 2026-11-22 only. No implementation, test run, Deck access or human acceptance is claimed.
