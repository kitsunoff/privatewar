# 39 - Objective layouts and spawns on Counter-Strike: Source maps

**RESEARCH / NOT DECIDED.** Proposal and measurements only. No decision in `design/` and no contract in `docs/api/`
changes through this note, and no runtime code was added. Research explains why; when this note and `design/`
disagree, `design/` wins. Change record: [css-map-objectives](../changes/in-progress/css-map-objectives.md).

Measured on the Steam Deck on 2026-11-28 with the integration build `integration/overnight-2026-11-28` at `62ce4f3`
(dev bridge loaded, no GLuaTest), on the 18 installed CS:S maps (`addons/css_content/maps`, each with its `.nav`).
All numbers come from Lua evaluated in the running listen server through `scripts/deck/cmd.sh 'lua ...'`. The
prototype lived only in server memory (section 11). No unit tests were run. The Deck became unreachable over the
network near the end of the session, so the planned screenshots and the bot match on injected data were **not done**
(section 8).

Update 2026-11-29: section 12 records the authored map files written from these measurements (no design change),
with the cover and dead-end checks and the per-map result.

Paths are relative to `addons/privatewar/lua/privatewar/` unless they start with `addons/`, `notes/` or `design/`.

Evidence labels: **[measured]** observed in the game during this session; **[code]** read in this repository;
**[inference]** follows from the above, not observed directly.

## 1. Summary

1. **Today on CS:S maps only TDM, FFA, Kill Confirmed (and the optional Infection) are offered.** Domination and
   Hardpoint are hidden on all 18 maps ("no map data"). Automatic S&D is ready on only 4 of 12 `de_` maps; the other
   8 are rejected with "S&D side N has no safe spawn". `cs_` maps never offer S&D. [measured]
2. **The S&D rejection has one cause and a small fix.** CS:S spawn entities float 29 to 47 units above the floor
   (the engine drops the player on spawn). `grounded` in `modules/snd/sv_world.lua` accepts at most 16 units. After
   snapping each spawn entity down to the floor with a hull trace, the existing `PW.SND.Derive` and
   `PW.SND.Activate` pass on **12 of 12** `de_` maps. [measured]
3. **The deterministic A/B labels disagree with Counter-Strike on 8 of 12 maps**, including all three maps whose
   bomb targets are named after their letter (`A`/`B` on de_nuke, `bombsite_A`/`bombsite_B` on de_tides,
   `Bombsite A`/`Bombsite B` on de_train). [measured]
4. **CS:S `.nav` files shipped next to the BSP load in GMod and carry place names**: 9 to 24 places per map, 85 to
   100 % of areas named; the engine prints "Applying hack for CS:GO nav mesh!". This corrects the assumption in
   `notes/27-snd-de-map-autodetect.md` section 5 that only GMod-generated meshes without places are available.
   Places such as `BombsiteA`, `TSpawn`, `CTSpawn`, `Middle` are usable labels and filters. [measured]
5. **Only point entities and `func_bomb_target` exist at runtime.** `func_buyzone`, `func_hostage_rescue` and
   `hostage_entity` have no GMod class, so the engine skips them ("Attempted to create unknown entity type
   func_buyzone!"). Reading the entity lump and the model lump of the **loaded** map's BSP gives every anchor with
   its world bounds, without registering more scripted entities. [measured]
6. **Respawn modes only use the two spawn rooms.** On CS maps the detected T/CT entities (32 to 41) are the whole
   respawn pool. Only 13 to 85 % (median 47 %) of the walkable nav area lies within 1024 units of a spawn entity. A
   farthest-point set of 24 navmesh spawns covers 100 % on all 18 maps. [measured]
7. **One navmesh "team axis" method produces Domination flags on 18 of 18 maps and Hardpoint zones on 18 of 18
   maps** (15 within the fairness criteria), and two S&D sites on 5 of 6 `cs_` maps. Full generation takes 100 to
   530 ms per map on the Deck, once per map load. [measured]

## 2. Method

1. **Graph.** The prototype (section 11) built a directed graph from `navmesh.GetAllNavAreas()` and
   `CNavArea:GetAdjacentAreas()`. Ladder links are excluded because the bot navigator does not use ladders [code:
   nothing in `modules/bots_nav` handles them]. Edge cost: centre-to-centre distance plus the climb height
   `max(0, dz)`.
2. **Team axis.** Sources are the nav areas nearest to the T and CT spawn entities. Four multi-source Dijkstra runs
   give `dT(a)` and `dCT(a)` (travel from each spawn set to area `a`) and the reverse distances (travel from `a` back
   to each spawn set). `D` is the shortest T-to-CT path. The **axis ratio** `r(a) = dT(a) / (dT(a) + dCT(a))` is 0 in
   the T spawn, 1 in the CT spawn and 0.5 on the equal-travel line.
3. **Openness** `open(a)`: total nav area (square units) whose centre lies within 320 units horizontally and 72
   vertically of `a`'s centre, using a 2D grid with 320-unit cells. It prefers rooms and yards over corridors.
4. **Spawn rooms**: areas inside any `func_buyzone` AABB expanded by 128 units, or with a nav place containing
   `spawn`. Objectives never go there.
5. **Candidates** (all objective modes): in the largest undirected component; reachable from and to both spawn sets
   (no one-way pockets); not underwater, crouch or jump; shorter side at least 24 units; not in a spawn room; at least
   a mode-specific path distance from both spawn sets. A standing-hull trace (32 x 32 x 72) and a floor trace (normal
   z at least 0.7) run lazily, only for areas about to be chosen.
6. **Metrics.** Per point: `dT`, `dCT`, `r`, openness, place. Per Domination layout: path lengths between flags and
   the mirror asymmetry `|dT(A) - dCT(C)|` (each team to its home flag) and `|dCT(A) - dT(C)|` (each team to the
   enemy home flag), as a percentage of `D`. Per Hardpoint layout: bias `mean(r) - 0.5` over the rotation and the
   rotation leg lengths. Per spawn set: minimum pair distance, mean nearest-neighbour distance and "cover1024", the
   share of nav area within 1024 units of a spawn.
7. **Anchors** came from the BSP of the loaded map: lump 0 (entity text) and lump 14 (models, 48 bytes each: mins,
   maxs, origin, head node, first face, face count). A brush entity's world AABB is its model bounds plus `origin`.

## 3. Per-map inventory [measured]

`D` is the shortest T-to-CT nav path in units. "Placed" is the number of areas with a nonempty place name.

| Map | Nav areas | Components (main) | Nav area (M u^2) | Places (placed areas) | T / CT spawns | Bomb targets | Hostages | Rescue zones | Buy zones | D |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| de_dust2 | 961 | 3 (959) | 7.40 | 9 (958) | 20 / 20 | 2 | 0 | 0 | 2 | 3878 |
| de_dust | 1059 | 1 (1059) | 9.06 | 10 (1059) | 21 / 20 | 2 | 0 | 0 | 2 | 7109 |
| de_aztec | 1135 | 4 (1132) | 9.22 | 13 (1135) | 20 / 20 | 2 | 0 | 0 | 2 | 6530 |
| de_cbble | 996 | 5 (967) | 10.53 | 11 (988) | 20 / 20 | 2 | 0 | 0 | 2 | 6498 |
| de_chateau | 806 | 3 (802) | 5.95 | 12 (806) | 20 / 20 | 2 | 0 | 0 | 2 | 4815 |
| de_inferno | 1664 | 12 (1462) | 8.77 | 19 (1413) | 20 / 20 | 2 | 0 | 0 | 2 | 5957 |
| de_nuke | 1693 | 1 (1693) | 9.59 | 15 (1693) | 20 / 20 | 2 (named A, B; stacked) | 0 | 0 | 2 | 7451 |
| de_piranesi | 1206 | 2 (1205) | 7.96 | 17 (1206) | 20 / 20 | 2 | 0 | 0 | 2 | 6181 |
| de_port | 1899 | 2 (1875) | 18.92 | 9 (1895) | 20 / 20 | 2 | 0 | 0 | 2 | 5193 |
| de_prodigy | 786 | 2 (785) | 3.54 | 10 (785) | 20 / 20 | 2 | 0 | 0 | 2 | 3888 |
| de_tides | 659 | 3 (657) | 3.50 | 9 (658) | 20 / 20 | 2 (named) | 0 | 0 | 3 | 3191 |
| de_train | 1335 | 6 (1305) | 6.09 | 12 (1327) | 20 / 20 | 2 (named) | 0 | 0 | 2 | 4723 |
| cs_assault | 1531 | 6 (1452) | 8.74 | 14 (1524) | 20 / 20 | 0 | 4 | 1 | 2 | 3006 |
| cs_compound | 1250 | 2 (1246) | 12.07 | 14 (1191) | 16 / 16 | 0 | 3 | 2 | 3 | 4133 |
| cs_havana | 736 | 1 (736) | 6.35 | 10 (736) | 20 / 20 | 0 | 4 | 4 | 2 | 4210 |
| cs_italy | 840 | 9 (832) | 4.81 | 14 (840) | 20 / 20 | 0 | 4 | 1 | 2 | 4497 |
| cs_militia | 1826 | 1 (1826) | 8.62 | 24 (1776) | 16 / 16 | 0 | 4 | 1 | 2 | 5066 |
| cs_office | 1002 | 2 (1001) | 6.05 | 14 (900) | 20 / 20 | 0 | 4 | 2 | 2 | 3390 |

Other facts:

- No map has `info_player_deathmatch`, `func_vip_safetyzone`, `info_vip_start` or `info_bomb_target`; four maps have
  `info_map_parameters`; cs_assault, cs_compound, cs_militia and de_aztec have one `info_player_start`.
- Every map has one-way or isolated pockets: 0 to 181 main-component areas cannot be reached from the spawns
  (de_nuke 181, de_train 61, de_prodigy 55, cs_militia 54). The reachability filter in section 2 removes them.
- All maps stay below the 4096-area cap of the S&D detector (largest: de_port with 1899 areas).
- Spawn entity heights (de_dust2, all 40 spawns probed): T spawns 38 to 47 units above the floor (1 of 20 passes the
  16-unit rule), CT spawns 29 to 35 units (0 of 20 pass). The hull itself is clear at every spawn.

## 4. What the gamemode does today [measured]

| Map | S&D now (`PW.Map.ModeFits`) | S&D after floor snap (Derive + Activate) | Generated "A" is the CS site | Dom / HP | TDM, FFA, KC |
| --- | --- | --- | --- | --- | --- |
| de_dust2 | rejected: side 2 has no safe spawn | pass | no (B) | hidden: no map data | offered |
| de_dust | rejected: side 2 | pass | no (B) | hidden | offered |
| de_aztec | rejected: side 1 | pass | yes | hidden | offered |
| de_cbble | rejected: side 1 | pass | yes | hidden | offered |
| de_chateau | rejected: side 1 | pass | yes | hidden | offered |
| de_inferno | ready (generated) | pass | yes | hidden | offered |
| de_nuke | ready (generated) | pass | no (B, target named B) | hidden | offered |
| de_piranesi | rejected: side 1 | pass | no (B) | hidden | offered |
| de_port | rejected: side 2 | pass | no (B) | hidden | offered |
| de_prodigy | ready (generated) | pass | no (B) | hidden | offered |
| de_tides | ready (generated) | pass | no (B, target named `bombsite_B`) | hidden | offered |
| de_train | rejected: side 2 | pass | no (B, target named `Bombsite B`) | hidden | offered |
| cs_* (6 maps) | hidden: no map data | not applicable | not applicable | hidden | offered |

- "Generated A is the CS site" compares the site the contract labels A (AABB centre order) with the nav place of the
  real target (`BombsiteA`/`BombsiteB`). On the three maps with letter targetnames the place names agree with the
  targetnames.
- The S&D readiness check already runs in the lobby on every `de_` map (`modules/snd/sv_autodetect.lua`
  `_ReadinessThink`) and the rejection reason reaches the lobby, so the failure is visible, not silent.
- Respawns in TDM/FFA/KC draw from the detected spawn entities only: `PW.Map.GetSpawns` returns the two team pools,
  and the quality supplement (`modules/mapdata/sh_spawn_quality.lua`) applies only when all detected spawns fit in
  one 256-unit cluster, which is never the case on CS maps. The 200 navmesh samples are computed (logged as "200
  spawn samples") but unused when entities exist [code: `lib._Layer`].

## 5. Engine facts used by the algorithms

| Fact | Label |
| --- | --- |
| `func_bomb_target` entities exist with correct world AABBs once the S&D module registers its inert SENT | measured |
| `func_buyzone`, `func_hostage_rescue`, `hostage_entity` are not created ("Attempted to create unknown entity type") | measured |
| The loaded map's BSP is readable with `file.Open("maps/<map>.bsp", "rb", "GAME")`; header, lump 0 and lump 14 parse as in the Source BSP v20 format on all 18 maps | measured |
| CS:S `.nav` files from an addon's `maps/` folder load and keep place names | measured |
| `CNavArea:GetPlace()` returns the place string ("" when unset) | measured |
| Spawn entities are placed above the floor; the player is dropped on spawn | measured (positions), inference (engine drop) |
| Nav areas named with `spawn` coincide with the buy zones on every map with both | measured |

## 6. Algorithms and parameters

All are deterministic for a given navmesh: ties break on the lower area index, and nothing uses randomness. Area
enumeration order follows `navmesh.GetAllNavAreas()`; a production version should sort by area id first, like the
S&D detector does.

### 6.1 S&D on `de_` maps (existing detector, two changes)

1. **Floor snap** before `safe`: trace a 32 x 32 x 72 hull from `pos + (0, 0, 8)` down to `pos - (0, 0, 128)` with
   `MASK_PLAYERSOLID_BRUSHONLY`; on a hit without start-solid use the hit position, otherwise keep the original
   position (it then fails the existing checks as before). Measured: 12 of 12 maps pass Derive and Activate, with
   19 to 21 valid spawns per side (cbble and piranesi each lose one T spawn to the hull or route checks).
2. **Labels**, in this order: (a) a targetname that matches `^%s*bomb%s*site[%s_]*([ab])%s*$` or is exactly `a`/`b`
   (case-insensitive); (b) the nav place at the site point, `BombsiteA` or `BombsiteB`; (c) the existing geometric
   order. Both sites must agree (one A, one B), otherwise fall to the next rule. Measured effect: labels match the
   map on 12 of 12 maps instead of 4 of 12.

### 6.2 S&D on `cs_` maps (hostage maps)

Hostage maps have no bomb sites. Attackers are the **CT** spawns (rescuers go to the hostages); defenders are T.

1. Cluster `hostage_entity` positions by single link at 512 units; site 1 = the nav area within 384 units of the
   largest cluster's centroid that passes the candidate checks.
2. If site 1 is in a spawn room or `dT(site1) < 0.15 D` (hostages kept inside the T spawn), use the generic rule
   (step 4) for both sites.
3. Site 2 = the second cluster when it is at least 1024 units away; otherwise the generic candidate farthest from
   site 1 with attacker ratio `dCT / (dCT + dT)` in [0.5, 0.9], separation at least `max(1024, 0.35 D)`, and
   `|dCT(site2) - dCT(site1)| <= 0.3 D`, scored by `sep / D + 0.5 * open / 300000 - 2 * |dCT difference| / D`.
4. **Generic two-site rule** (any map with two spawn sets): candidates with attacker ratio in [0.58, 0.85]; take the
   80 most open hull-clear ones; over all pairs with separation at least `0.45 D` maximise
   `sep / D + 0.5 * (open1 + open2) / (2 * maxOpen) - 2 * |dA1 - dA2| / D - |dA1 / D - 1.15| - |dA2 / D - 1.15|`.
   The depth term prefers sites near a target attacker travel distance. The target 1.15 D was taken from de_dust2
   before the full run; the real sites measured afterwards have `dA` from 0.54 D to 1.67 D, median 0.93 D (22 sites
   on 11 maps; de_train not recorded), so a production version should use about 0.95 D.
5. Radius 160, above 96, below 16, `approach = pos`, bomb at the attacker spawn nearest the attacker centroid (as in
   the existing detector); output must pass `PW.SND.Validate` and `Activate`.

### 6.3 Domination (3 flags)

- Candidates with at least 512 units of path from both spawn sets.
- **B**: `|r - 0.5| <= 0.05` and `dT + dCT <= 1.3 D` (on a main route), maximal openness. If none, relax both
  tolerances by a factor of 2, then 3.
- **A and C**: A has `r` in [0.20, 0.40], C in [0.60, 0.80]; both at least `0.25 D` of path from B and 640 units from
  B in a straight line. Take the 40 most open hull-clear candidates per band and evaluate all A-C pairs at least 1024
  units apart. Score `(open(A) + open(C)) / (2 * maxOpen) - 2 * (|dT(A) - dCT(C)| + |dCT(A) - dT(C)|) / D`.
- Output `{ flags = { A = floor point, B = ..., C = ... } }`; A is the T-side flag. The existing
  `dom:ValidateMapData` accepts it.

### 6.4 Hardpoint (rotating zones)

- Candidates with at least `clamp(0.15 D, 400, 768)` units of path from both spawn sets; pool: `|r - 0.5| <= 0.18`,
  `dT + dCT <= 1.6 D`, openness at least the median of the candidates.
- First zone: maximal `open * (1 - 4 |r - 0.5|)`. Next zones: farthest-point sampling (largest minimum straight-line
  distance to the chosen zones) with at least `clamp(0.22 D, 600, 1200)` units, up to 4 zones.
- When fewer than 3 zones result: one relaxation (tolerance 0.25, openness at least the 25th percentile).
- Rotation order: the most balanced zone first, then always the farthest remaining zone.
- Zone shape: radius 160, above 96, below 16; ids from the place name plus the index ("Middle 1"). Output passes
  `PW.Hardpoint.ValidateLayout`; `CheckActivation` (hull, floor, mutual routes, routes from every spawn) is the
  final guard.
- Acceptance used in this note: at least 3 zones, `|bias| <= 0.08`, shortest rotation leg at least 1000 units.

### 6.5 Respawn points for TDM, FFA and KC

- Pool: main component, not bad, shorter side at least 32 units, at least two outgoing links (no dead-end stubs),
  openness at least 40000 square units.
- Seed: the most open hull-clear area. Then farthest-point sampling with the distance
  `sqrt(dx^2 + dy^2 + (2 dz)^2)` (floors count double, so stacked rooms are not treated as close), up to 24 points or
  until the next point would be closer than 384 units. Hull-blocked picks are dropped and the next farthest is tried.
- Runtime rule unchanged: `PW.Spawns.Pick` already scores candidates by distance to enemies, enemy line of sight and
  recent use (`design/03-mapdata.md` d.7); the generated set only widens its candidate pool. The first spawn of a match
  stays in the team base.

## 7. Results [measured]

### 7.1 Domination

Places and axis ratio `r` per flag; asymmetry as a percentage of `D` (home flag / enemy home flag).

| Map | A | B | C | Path AB / BC / AC | Asymmetry % | ms |
| --- | --- | --- | --- | --- | --- | --- |
| de_dust2 | Tunnel 0.33 | Middle 0.46 | Side 0.69 | 2709 / 3619 / 5255 | 0.8 / 7.1 | 7 |
| de_dust | Bridge 0.32 | Middle 0.49 | Front 0.68 | 3249 / 2409 / 4552 | 0.8 / 0.0 | 8 |
| de_aztec | Water 0.31 | BombsiteB 0.52 | Courtyard 0.68 | 3918 / 3036 / 5060 | 0.4 / 6.3 | 13 |
| de_cbble | Inside 0.36 | Courtyard 0.50 | BombsiteB 0.64 | 2009 / 5152 / 2812 | 0.3 / 0.6 | 8 |
| de_chateau | BombsiteA 0.37 | BackWay 0.53 | BombsiteB 0.62 | 3228 / 2229 / 4541 | 0.4 / 3.1 | 5 |
| de_inferno | Tower 0.29 | Middle 0.55 | BombsiteB 0.73 | 2303 / 2082 / 4204 | 0.9 / 10.3 | 17 |
| de_nuke | Inside 0.39 | SideYard 0.54 | SideHall 0.61 | 1901 / 2713 / 2092 | 0.3 / 0.2 | 21 |
| de_piranesi | Side 0.38 | BombsiteA 0.52 | Ramp 0.61 | 1617 / 3582 / 2207 | 2.1 / 0.8 | 9 |
| de_port | Alley 0.36 | Middle 0.52 | BombsiteA 0.64 | 2681 / 4452 / 1987 | 1.4 / 1.9 | 13 |
| de_prodigy | Outside 0.21 | SecurityDoors 0.53 | LongHall 0.80 | 4090 / 3685 / 2299 | 1.0 / 0.2 | 5 |
| de_tides | BombsiteA 0.38 | Bridge 0.54 | BombsiteA 0.62 | 2771 / 3309 / 1630 | 0.8 / 0.9 | 6 |
| de_train | BackAlley 0.30 | BombsiteA 0.53 | BombsiteB 0.71 | 3120 / 2482 / 5229 | 0.0 / 2.4 | 9 |
| cs_assault | Entrance 0.34 | Outside 0.51 | Outside 0.66 | 2448 / 2230 / 1693 | 0.3 / 0.2 | 18 |
| cs_compound | Side 0.29 | Outside 0.52 | FarSide 0.72 | 1684 / 3169 / 4041 | 0.1 / 1.9 | 9 |
| cs_havana | BackAlley 0.33 | Dumpster 0.45 | Apartments 0.68 | 3653 / 2267 / 4313 | 1.2 / 0.2 | 8 |
| cs_italy | Middle 0.38 | Market 0.50 | FarSide 0.61 | 1755 / 4171 / 2451 | 2.7 / 1.7 | 9 |
| cs_militia | Kitchen 0.25 | FrontYard 0.52 | Bridge 0.75 | 3251 / 1416 / 4631 | 0.4 / 0.4 | 14 |
| cs_office | BackWay 0.25 | BackYard 0.49 | FrontYard 0.75 | 837 / 3435 / 2563 | 0.1 / 2.5 | 7 |

- 18 of 18 maps produce a layout. Home-flag asymmetry is at most 2.7 % of `D` everywhere. The enemy-home-flag term
  exceeds 5 % on de_dust2, de_aztec and de_inferno (7.1, 6.3, 10.3 %): one team's back flag is easier to raid.
- Weak spots: cs_office A-B is only 837 units of path (A and B nearly share a fight); on de_tides A and C both lie in
  the `BombsiteA` place. Both need the human checkpoint; a minimum A-B path of `0.3 D` would move cs_office's A.
- First pass without the spawn-room filter put de_dust2's A in `TSpawn`; the filter (section 2 step 4) fixed it.

### 7.2 Hardpoint

Rotation order, place and `r` per zone.

| Map | Zones | Bias | Rotation legs (path) | Acceptance |
| --- | --- | --- | --- | --- |
| de_dust2 | Side 0.50; Tunnel 0.45; Middle 0.34; DoubleDoors 0.63 | -0.018 | 4948, 2919, 1160, 3286 | pass |
| de_dust | BombsiteA 0.58; Back 0.34; Front 0.68; Back 0.34 | -0.015 | 5705, 4749, 3491, 3564 | pass |
| de_aztec | Water 0.51; Water 0.32; Courtyard 0.67; BombsiteB 0.52 | 0.008 | 2626, 5125, 3409, 1758 | pass |
| de_cbble | Courtyard 0.50; BombsiteB 0.62; SideHall 0.67; Inside 0.44 | 0.060 | 6129, 6227, 5183, 3162 | pass |
| de_chateau | WineCellar 0.50; BombsiteA 0.44; Inside 0.66 | 0.035 | 4529, 2889, 2354 | pass |
| de_inferno | BackAlley 0.50; BombsiteA 0.67; BombsiteB 0.67; Alley 0.58 | 0.102 | 4407, 5986, 4346, 2671 | weak (CT-leaning) |
| de_nuke | SideYard 0.50; Ramp 0.57; Underground 0.66; Inside 0.41 | 0.037 | 3722, 3684, 3908, 2633 | pass |
| de_piranesi | BombsiteA 0.52; BombsiteB 0.55; Side 0.33; Courtyard 0.65 | 0.014 | 4602, 2633, 3960, 2772 | pass |
| de_port | Middle 0.51; BombsiteA 0.60; House 0.66; Alley 0.32 | 0.022 | 5972, 6016, 5720, 2534 | pass |
| de_prodigy | Outside 0.51; SecurityDoors 0.52; Outside 0.25; Upstairs 0.72 | 0.000 | 5152, 4077, 3419, 2312 | pass (after relaxation) |
| de_tides | Bridge 0.43; Bridge 0.73; Bridge 0.73 | 0.129 | 1330, 887, 1346 | fail (small map) |
| de_train | BombsiteA 0.51; SideAlley 0.46; BombsiteB 0.65; SideAlley 0.66 | 0.068 | 2493, 5706, 4485, 1548 | pass |
| cs_assault | Outside 0.51; Entrance 0.38; Outside 0.66; Outside 0.57 | 0.029 | 2675, 2245, 1302, 1294 | pass |
| cs_compound | FarSide 0.51; Outside 0.57; FarSide 0.33; Side 0.37 | -0.055 | 5052, 4799, 3329, 4033 | pass |
| cs_havana | Dumpster 0.52; BackAlley 0.38; Apartments 0.61; Courtyard 0.33 | -0.039 | 4418, 4691, 2773, 2772 | pass |
| cs_italy | Market 0.50; WineCellar 0.33; FarSide 0.62; Middle 0.33 | -0.054 | 4731, 3159, 2401, 2160 | pass |
| cs_militia | FrontYard 0.52; FrontYard 0.32; SideYard 0.32 | -0.112 | 2138, 1960, 3256 | weak (T-leaning, 3 zones) |
| cs_office | BackYard 0.49; FrontYard 0.65; SideHall 0.38; FrontYard 0.67 | 0.046 | 4421, 2744, 1688, 3556 | pass |

- 15 of 18 pass. Fixes to try next (not measured): pick zones in mirrored pairs (`r` and `1 - r` within 0.05) instead
  of plain farthest-point sampling, which bounds the bias by construction; on maps where `D < 3500` allow 2-3 zones and
  a smaller minimum separation.
- With the first-pass parameters (fixed 900-unit separation, 768-unit spawn distance) de_tides got 1 zone and
  de_prodigy 2; the scaled parameters and the relaxation fixed de_prodigy only.

### 7.3 S&D sites from the generic and the hostage rules

Validation of the generic two-site rule on `de_` maps, where the real sites are known (`r_T` = axis ratio from T, the
attacker side; distance from each generated site to the nearest real target centre):

| Map | Generated site 1 | Generated site 2 | Real sites |
| --- | --- | --- | --- |
| de_dust2 | BombsiteB 0.60, 317 | BombsiteA 0.76, 341 | BombsiteB 0.66; BombsiteA 0.69 |
| de_dust | BombsiteA 0.58, 351 | Bridge 0.59, 2796 | BombsiteA 0.60; BombsiteB 1.00 (inside the CT spawn) |
| de_aztec | SideHall 0.69, 609 | BombsiteA 0.84, 442 | BombsiteB 0.59; BombsiteA 0.78 |
| de_cbble | BackHall 0.85, 1373 | BombsiteB 0.61, 363 | BombsiteA 0.89; BombsiteB 0.61 |
| de_chateau | BombsiteB 0.64, 232 | Inside 0.63, 967 | BombsiteB 0.65; BombsiteA 0.44 |
| de_inferno | BombsiteA 0.68, 864 | BombsiteB 0.68, 743 | BombsiteB 0.73; BombsiteA 0.68 |
| de_nuke | no pair (stacked sites) | | BombsiteA 0.47; BombsiteB 0.48 |
| de_piranesi | no pair | | BombsiteA 0.62; BombsiteB 0.55 |
| de_port | House 0.66, 2016 | BombsiteA 0.79, 1728 | BombsiteB 0.50; BombsiteA 0.63 |
| de_prodigy | LongHall 0.82, 516 | GuardHouse 0.60, 1887 | BombsiteB 0.97; BombsiteA 0.63 |
| de_tides | BombsiteA 0.58, 900 | BombsiteB 0.85, 601 | BombsiteA 0.49; BombsiteB 1.00 |
| de_train | BombsiteB 0.65, 387 | SideAlley 0.61, 583 | (not recorded) |

11 of 20 generated sites lie within 650 units of a real bomb site, and 2 of 12 maps produce no pair. Real site
placement varies widely (`r_T` from 0.44 to 1.00), so the generic rule is a fallback for maps without anchors, never a
replacement for `func_bomb_target`.

`cs_` maps (attackers CT; `r_T` small means close to the T spawn, the defenders):

| Map | Hostage clusters (`r_T`) | Sites | Separation | Result |
| --- | --- | --- | --- | --- |
| cs_assault | 1 (0.10, in the `Office`) | generic: Entrance 0.36, Inside 0.27 (hostage rule not run, section 8) | 2047 | layout |
| cs_compound | 1 (0.25) | cluster StorageRoom 0.26 + generic FarSide 0.36 | 1452 | layout |
| cs_havana | 1 (0.00, inside the T spawn) | fallback generic: BackAlley 0.36, Dumpster 0.37 | 2488 | layout |
| cs_italy | 1 (0.13) | cluster Upstairs 0.13 + generic WineCellar 0.32; attacker travel differs by 1277 (28 % of `D`) | 2199 | layout, unfair |
| cs_militia | 1 (0.21 to 0.29) | no second site satisfies the constraints | - | fail |
| cs_office | 2 (0.02, 0.04, in `TSpawn` and `ProjectorRoom`) | fallback generic: SideHall 0.40, BackYard 0.32 | 1549 | layout |

- Hostages sit deep on the T side on every map (`r_T` 0.00 to 0.29) and rescue zones at the CT spawn (`r_T` 1.00 on 5
  of 6 maps), so "rescue zone as a site" would put a site inside the attackers' spawn: rejected.
- `cs_` S&D is feasible on 4 of 6 maps with acceptable fairness (assault, compound, havana, office), unfair on
  cs_italy (the cluster is too close to the T spawn but just above the 0.15 D fallback threshold; raising it to 0.25 D
  would switch cs_italy to the generic rule) and fails on cs_militia.

### 7.4 Respawn points

| Map | Points | Min pair | Mean nearest | Cover1024 generated | Cover1024 spawn entities |
| --- | --- | --- | --- | --- | --- |
| de_dust2 | 24 | 705 | 756 | 100 % | 48 % |
| de_dust | 24 | 652 | 831 | 100 % | 34 % |
| de_aztec | 24 | 541 | 742 | 100 % | 45 % |
| de_cbble | 24 | 714 | 840 | 100 % | 41 % |
| de_chateau | 24 | 443 | 578 | 100 % | 34 % |
| de_inferno | 24 | 587 | 706 | 100 % | 38 % |
| de_nuke | 24 | 387 | 688 | 100 % | 13 % |
| de_piranesi | 24 | 441 | 712 | 100 % | 30 % |
| de_port | 24 | 887 | 1100 | 100 % | 31 % |
| de_prodigy | 24 | 374 | 508 | 100 % | 75 % |
| de_tides | 24 | 462 | 535 | 100 % | 65 % |
| de_train | 24 | 509 | 699 | 100 % | 40 % |
| cs_assault | 24 | 394 | 584 | 100 % | 72 % |
| cs_compound | 24 | 599 | 794 | 100 % | 53 % |
| cs_havana | 24 | 405 | 594 | 100 % | 85 % |
| cs_italy | 24 | 407 | 574 | 100 % | 49 % |
| cs_militia | 24 | 382 | 648 | 100 % | 66 % |
| cs_office | 24 | 580 | 641 | 100 % | 57 % |

Not measured: line-of-sight exposure of each generated point (how many other points see it). A production version
should drop points visible from more than a few others, or rely on the runtime enemy-sight penalty.

## 8. In-game visual check and bot match: not done

Planned: teleport the host above each flag/zone, take `scripts/deck/shot.sh` screenshots, then register a temporary
in-memory map entry (`PW.Maps.Register({ Name = map, Modes = { dom = ..., hardpoint = ... } }, map)` on the server
only) and start Domination and Hardpoint with `PW.Match.Start(PW.Modes.Get("dom"))` on the loaded map to watch bots
play. The Deck stopped answering on the network during the second measurement pass (cs_assault), and two later checks
failed ("No route to host", "Operation timed out"). Per `docs/agent-workflow.md` (at most two attempts for an
environment problem) this part is reported as blocked. No screenshot exists, no injected data was registered, and the
layouts above are verified only by numbers and by the place names, not visually.

## 9. Performance on the Deck [measured]

Times from `SysTime()` around each step, second pass (cs_ maps from the first pass).

| Map | Context: BSP lumps, graph, 4 Dijkstra, openness (ms) | Graph only (ms) | S&D Derive + Activate (ms) | All algorithms (ms) |
| --- | --- | --- | --- | --- |
| de_dust2 | 98 | 12 | 95 | 187 |
| de_dust | 73 | 8 | 113 | 222 |
| de_aztec | 132 | 15 | 222 | 416 |
| de_cbble | 108 | 11 | 107 | 211 |
| de_chateau | 76 | 7 | 74 | 165 |
| de_inferno | 207 | 19 | 164 | 368 |
| de_nuke | 272 | 27 | 269 | 534 |
| de_piranesi | 185 | 17 | 142 | 289 |
| de_port | 170 | 22 | 220 | 414 |
| de_prodigy | 129 | 11 | 76 | 174 |
| de_tides | 72 | 8 | 61 | 140 |
| de_train | 149 | 12 | 145 | 308 |
| cs_assault | 270 | 73 | - | 203 |
| cs_compound | 127 | 13 | - | 141 |
| cs_havana | 93 | 8 | - | 100 |
| cs_italy | 101 | 11 | - | 102 |
| cs_militia | 260 | 20 | - | 253 |
| cs_office | 86 | 8 | - | 121 |

- The "all algorithms" column rebuilds the context and runs S&D, Domination, Hardpoint, the site rules and the spawn
  set; Domination alone takes 5 to 21 ms, Hardpoint 2 to 14 ms, the spawn set 10 to 33 ms after the context.
- The single largest cost is the existing S&D activation with its per-point capped BFS (up to 269 ms on de_nuke),
  which confirms the notes/27 suggestion to compute forward and reverse reachability once.
- One synchronous run of up to about 0.5 s is a visible hitch. In the lobby after map load this is acceptable; a
  production version should time-slice the Dijkstra runs (as the bot loadout builders already do in frames) or run
  them in the existing readiness phase.

## 10. Risks and limits

1. **Fairness is travel distance, not sight lines.** Two flags with equal travel can still differ in how exposed
   they are. Bots ignore that; humans notice. Needs the human checkpoint.
2. **Openness favours big open yards** (cs_compound, de_port), which can be sniper-dominated.
3. **Small maps** (`D < 3500`: de_tides, de_dust2 near the limit, cs_assault, cs_office) leave little room: flags
   end up close together and Hardpoint fails on de_tides.
4. **One-way drops** are handled by requiring routes both ways, which also discards legitimate drop-only shortcuts
   from candidate areas (not from routes).
5. **Nav quality**: the measured `.nav` files are the CS:S originals with places. Workshop ports or GMod-generated
   meshes have no places; the place filters then fall back to buy zones only, and the place-based labels to geometry.
6. **BSP reading** depends on the v20 lump layout; CS:GO ports (v21, LZMA lumps) need a separate check. Read only the
   loaded map and fail closed on any parse error.
7. **Design scope**: generated Dom/HP and `cs_` S&D contradict `design/03-mapdata.md` d.4 ("no other objective
   generator is approved"); the label rule contradicts the approved S&D contract (rule 4, no place names). Both need
   the maintainer's approval (change record).

## 11. Prototype (not committed)

The prototype was about 540 lines of server Lua, sent through the bridge as one base64 line
(`lua RunString(util.Base64Decode("..."), "csmap")`) and kept only in a scratch directory. It wrote one JSON summary
per map to `data/privatewar_csmap/<map>.json` on the Deck (not copied into the repository). The core of the axis and
the Domination choice, condensed:

```lua
-- dT/dCT: multi-source Dijkstra over directed nav links from the T/CT spawn areas (ladders excluded)
local function ratio(i) return dT[i] / (dT[i] + dCT[i]) end
-- B: balanced, on a main route, most open
B = argmax(cands, open, function(i)
    return math.abs(ratio(i) - 0.5) <= 0.05 * k and dT[i] + dCT[i] <= D * (1 + 0.3 * k) and clear(i)
end) -- k = 1, 2, 3 until found
-- A/C: ratio bands, away from B, best mirrored pair
for _, a in ipairs(top40(band(0.20, 0.40))) do
    for _, c in ipairs(top40(band(0.60, 0.80))) do
        if dist(a, c) >= 1024 then
            local asym = (math.abs(dT[a] - dCT[c]) + math.abs(dCT[a] - dT[c])) / D
            score(a, c, (open[a] + open[c]) / (2 * maxOpen) - 2 * asym)
        end
    end
end
```

`band(lo, hi)` keeps candidates with `lo <= r <= hi`, at least `0.25 D` of path from B and 640 units from it;
`top40` takes the 40 most open hull-clear ones.

## 12. Authored map data from the measurements (2026-11-29)

The maintainer chose the route that needs no design change: an agent measures each map in the running game and writes
**static authored map files** `lua/privatewar/maps/<map>.lua`, the same kind as `maps/gm_construct.lua`, allowed by
`design/03-mapdata.md` d.2 to d.4. No generator ships; the prototype stayed in the scratch directory (section 11).
Revisions R1 to R7 of the change record are still unapproved and unaffected by this.

Measured on the Steam Deck on 2026-11-29 with branch `feat/css-map-data` (dev bridge, no GLuaTest). [measured]

### 12.1 Changes to the section 6 algorithms

1. **Cover and dead-end checks** (12.2, 12.3) filter every Domination flag, Hardpoint zone and generated `cs_` S&D
   site, and add a small bonus to the scores (`min(cover, 0.75)`, weight 0.3 for pairs; a 0.6 to 1.0 factor on
   openness for single picks).
2. **Hardpoint activation probe on every candidate**: `PW.Hardpoint.CheckActivation` on a two-zone layout at the
   candidate (floor, hull, arrival, routes from every detected spawn). Without it de_port's B flag and first zone sat
   on a floor the activation rejects. It makes generation slow (3 to 44 s per map), acceptable offline only.
3. **Domination A and C** need at least `0.3 D` of path from B (was `0.25 D`); this moved cs_office's A away from B.
4. **`de_` S&D**: `PW.SND.Derive` over floor-snapped spawn entities (6.1), with nav points ordered by distance to the
   target centres so the plant point is the most central safe area (falls back to the detector's own order when
   every central area is blocked, as on de_inferno). Labels: targetname letter, then nav place at the target, then
   geometry.
5. **`cs_` S&D**: hostage cluster fallback threshold `0.25 D` (was `0.15 D`) and generic depth target `0.95 D` (was
   `1.15 D`), as recommended in 7.3; candidates must pass `PW.SND._AutoSafe`; the two sites are fed to
   `PW.SND.Derive` as 320 x 320 boxes so the existing safety, bomb point and route checks apply; radius 160, above
   96, below 16.
6. **Acceptance for writing a mode**: Domination: `dom:ValidateMapData`. Hardpoint: 3 or 4 zones, `|bias| <= 0.08`,
   shortest rotation leg at least 1000 units, `ValidateLayout` and `CheckActivation`. S&D: `PW.SND.Validate` and
   `PW.SND.Activate`.

### 12.2 Cover

From the point (a nav area centre on the floor), 16 horizontal rays at standing eye height (64) and crouch eye height
(36), length 400, `MASK_SHOT`, players filtered. A direction is **full cover** when the standing ray hits, **low
cover** when only the crouch ray hits. `cover` = covered directions / 16.

Distribution over 5888 sampled candidate areas of the 18 maps (every k-th candidate, about 250 to 490 per map):

| cover | < 0.2 | 0.2 to 0.4 | 0.4 to 0.6 | 0.6 to 0.8 | >= 0.8 |
| --- | --- | --- | --- | --- | --- |
| share | 2.3 % | 5.0 % | 13.6 % | 28.4 % | 50.7 % |

CS maps are dense: a wall within 400 units in most directions is normal. Open areas cluster on de_port (15 % below
0.2), cs_compound (11 %), cs_militia (7 %) and cs_assault (6 %). **Threshold: cover >= 0.25** for flags, zones and
generated sites; when no candidate passes, the pick is repeated without it and the file says "Cover rule relaxed"
(this did not happen in the final run). Fully enclosed points (cover 1.0) are allowed; the 0.75 cap of the bonus only
stops preferring them. The real bomb sites of de_port have cover 0.25 (A) and 0.06 (B): the map is open there.

### 12.3 Dead ends (exits)

On the undirected nav graph (ladders excluded), a bounded Dijkstra from the point's area gives path distances. Core =
areas within `R = 350`; band = areas outside the core within `R + W` (`W = 250`) or adjacent to the core. Each
connected component of the band is one corridor out; it counts when it continues outward (reaches `R + 0.6 W` or
touches an area beyond the band). A component that wraps around the point (touches at least 5 of 8 direction
sectors) counts twice, so a point in the middle of a big yard is not a dead end. **Dead end = exits <= 1**: never used
for Domination flags, Hardpoint zones or generated S&D sites.

Exits over the same sample: 1 exit 6.8 %, 2 exits 36.8 %, 3 exits 29.6 %, 4 or more 26.7 % (no area has 0). Dead ends
are most common on cs_compound (22 %), cs_assault (18 %), de_aztec (12 %) and de_dust2 (11 %). Two real bomb sites
are dead ends by this measure and stay as the map defines them: de_aztec A and de_piranesi B.

Respawn points were not written (12.5), so "deprioritise dead ends for respawns" is not applied.

### 12.4 Result per map

Per Domination point: nav place, axis ratio `r` (0 = T spawn, 1 = CT spawn), cover, exits. Hardpoint: bias and zones
in rotation order. S&D: label source (`de_`) or site rule (`cs_`), spawns per side after the floor snap and checks.

| Map | Domination A ; B ; C | Hardpoint | S&D |
| --- | --- | --- | --- |
| de_aztec | Water 0.26/0.44/3 ; BombsiteB 0.50/0.63/3 ; SideHall 0.77/0.75/2 | bias 0.000; Water, BombsiteB, Bridge, Water | place; 20/20 |
| de_cbble | Inside 0.36/0.75/3 ; Courtyard 0.50/0.38/4 ; BombsiteB 0.64/0.38/4 | bias 0.060; Courtyard, BombsiteB, SideHall, Inside | place; 19/20 |
| de_chateau | BombsiteA 0.33/0.88/4 ; BackWay 0.53/0.81/3 ; BombsiteB 0.65/0.75/7 | bias 0.035; WineCellar, BombsiteA, Inside | place; 20/20 |
| de_dust | Bridge 0.32/0.69/3 ; Middle 0.49/0.81/3 ; Front 0.68/0.81/2 | bias -0.015; BombsiteA, Back, Front, Back | place; 21/20 |
| de_dust2 | Tunnel 0.33/0.56/4 ; Middle 0.46/0.75/3 ; Side 0.65/0.69/2 | bias -0.018; Side, Tunnel, Middle, DoubleDoors | place; 20/20 |
| de_inferno | Tower 0.29/0.81/5 ; Middle 0.55/0.75/3 ; BombsiteA 0.70/0.75/5 | **not written**: bias +0.102 (CT-leaning) | place; 20/20 |
| de_nuke | Inside 0.39/0.88/5 ; SideYard 0.51/0.81/3 ; SideHall 0.61/0.63/3 | bias 0.015; SideYard, Ramp, Underground, Roof | targetname; 20/20 |
| de_piranesi | SideHall 0.36/0.88/3 ; BombsiteA 0.52/0.69/7 ; FrontRoom 0.66/0.94/3 | bias 0.010; BombsiteA, BombsiteB, Courtyard, Side | place; 19/20 |
| de_port | Alley 0.36/0.88/3 ; Middle 0.52/0.56/5 ; BombsiteA 0.65/0.63/5 | bias 0.049; Middle, BombsiteA, House, Alley | place; 20/20 |
| de_prodigy | Outside 0.21/0.94/2 ; SecurityDoors 0.53/0.94/2 ; LongHall 0.80/0.88/4 | bias 0.000 (relaxed pool); Outside, SecurityDoors, Outside, Upstairs | place; 20/20 |
| de_tides | BombsiteA 0.38/0.69/3 ; Bridge 0.54/0.88/4 ; BombsiteA 0.62/0.75/3 | **not written**: fewer than 3 zones | targetname; 20/20 |
| de_train | BackAlley 0.25/0.81/3 ; BombsiteA 0.45/0.75/4 ; BombsiteB 0.75/0.88/8 | bias -0.010; BombsiteA, BombsiteB, SideAlley, Bathroom | targetname; 20/20 |
| cs_assault | Entrance 0.30/0.38/2 ; Outside 0.51/0.63/5 ; Outside 0.71/0.38/4 | bias 0.030; 4 zones, shortest leg 1251 | beta, generic: SideDoor, Entrance; 20/20 |
| cs_compound | Side 0.29/0.38/3 ; FarSide 0.51/0.69/2 ; FarSide 0.73/0.50/2 | bias -0.057; FarSide, Outside, Back, Side | beta, cluster + generic: FarSide, Back; 16/16 |
| cs_havana | BackAlley 0.35/0.81/3 ; Dumpster 0.45/0.44/2 ; BackAlley 0.66/0.69/3 | bias -0.017; BackAlley, Dumpster, Apartments, Courtyard | beta, generic: Dumpster, BackAlley; 20/20 |
| cs_italy | Middle 0.38/0.94/2 ; Market 0.50/0.88/2 ; FarSide 0.61/0.81/3 | bias -0.054; Market, WineCellar, FarSide, Middle | beta, generic: WineCellar, LongHall; 20/20 |
| cs_militia | Kitchen 0.25/0.75/4 ; FrontYard 0.54/0.69/2 ; Water 0.75/0.81/2 | **not written**: bias -0.117 (T-leaning, 3 zones) | **not written**: no fair second site |
| cs_office | BackWay 0.25/0.88/4 ; BackYard 0.51/0.56/2 ; FrontYard 0.75/0.31/4 | bias 0.053; BackYard, FrontYard, SideHall, FrontYard | beta, generic: MainHall, BackYard; 20/20 |

Totals: Domination 18 of 18 maps, Hardpoint 15 of 18, S&D 17 of 18 (12 real `de_` layouts, 5 beta `cs_` layouts). On
`cs_` maps the attackers are the CT spawns (side 1). Every point has a comment with its numbers in the map file.

Judgements:

1. **de_inferno Hardpoint skipped**: both bomb sites are in the rotation at `r` 0.67 and the mean `r` is 0.60, so the
   CT side reaches three of four zones first. Dropping one zone still leaves the bias above 0.08.
2. **cs_militia Hardpoint skipped**: only 3 zones fit, two of them at `r` 0.32 (T side), bias -0.117.
3. **de_inferno labels** come from the nav places (`BombsiteA` at the target near (344, 2752)); the targets are
   unnamed, so the place is the only label source. A human should confirm it matches the Counter-Strike letters.

### 12.5 Respawn points for TDM, FFA and KC: not written

The only map field for spawn points is `MAP.Spawns` (`types/map.lua`), and the spawns module has no place for a
shared pool that is excluded from the first spawn of a match:

1. `PW.Map._Layer` returns the file's `Spawns` whenever it has a point and ignores the detected entities and the
   `firstTeam` argument (`modules/mapdata/shared.lua`).
2. `PW.Spawns._Pool(spawns, team, all = false)`, used for the first spawn, returns the team's points **plus the
   any-team (0) points** (`modules/spawns/shared.lua`).

A file with `Spawns = { [1] = T, [2] = CT, [0] = generated pool }` would put first spawns into the generated pool, and
a file without team 0 adds nothing. As instructed, no schema field was invented; the maintainer has to decide (for
example a respawn-only pool in the map schema, or `_Pool` leaving out team 0 for first spawns). The measurements of
section 7.4 still apply.

### 12.6 Verification

- In game, before writing a file: `dom:ValidateMapData`, `PW.Hardpoint.ValidateLayout` and `CheckActivation`,
  `PW.SND.Validate` and `PW.SND.Activate` on the generated tables.
- After `deploy.sh`, per map after `changelevel`: `PW.Map.ModeFits` for dom, hardpoint, snd, tdm, ffa and kc (the
  authored source), `CheckActivation` and `PW.SND.Activate` on the loaded file, `PW.SND.PrepareMap("snd")`, and a
  floor trace under each flag.
- GLuaTest `maps_css_data.lua`: the written modes per map, the validators, point separation, distinct spawns, no
  `MAP.Spawns`, and the `de_` labels against the target centres measured here.
- Screenshots with temporary props at the points: de_dust2 (a flag and a zone) and cs_office (an S&D site).
- Full Deck `make test`: 2680 passed, 1 failed (known `bots.tickbudget` baseline), 1 skipped.
- Not done: a bot match in each mode on each map; human acceptance.
