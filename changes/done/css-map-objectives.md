# Objective modes and spawns on Counter-Strike: Source maps

Status: `done`

Recorded: 2026-11-28
Updated: 2026-11-29 (closed after the maintainer's playtest)

## Closure (2026-11-29)

The authored map data for the 18 CS:S maps is in `main` (PR #17). After the 2026-11-29 playtest the maintainer
reported that spawns on the CS:S maps are fine and TDM works well, and accepted the record:

- Respawn pool: the maintainer accepts the current behaviour; no separate respawn pool is written for TDM, FFA or
  KC on these maps (the open decision in "Authored map data" below).
- The generated-layout proposal (R1 to R7) and "Questions for the maintainer" below were **not** approved; they are
  not part of the closed scope and stay a historical proposal. Picking them up needs a new record and approval.
- Human checkpoint: accepted as a whole from the playtest; the representative-map items were not signed off one by one.

## Authored map data (2026-11-29)

The maintainer chose the route without a design change: authored, static map files measured in game by an agent
(`design/03-mapdata.md` d.2 to d.4, the same kind as `maps/gm_construct.lua`). Branch `feat/css-map-data` adds
`lua/privatewar/maps/<map>.lua` for the 18 CS:S maps and the GLuaTest suite `maps_css_data.lua`; no runtime code,
`design/` or `docs/api/` change. Method, cover and dead-end thresholds and the per-map table:
[notes/39 section 12](../../notes/39-css-map-objectives.md#12-authored-map-data-from-the-measurements-2026-11-29).

- Domination on 18 of 18 maps; Hardpoint on 15 (not on de_inferno, de_tides, cs_militia); S&D on all 12 `de_` maps
  with the real bomb sites and Counter-Strike labels, and as beta on 5 `cs_` maps (not on cs_militia).
- Respawn points for TDM/FFA/KC are **not** written: the map schema has no respawn pool that stays out of the first
  spawn (notes/39 section 12.5). Needs a maintainer decision.
- Evidence (2026-11-29): in-game validators, `PW.Map.ModeFits` and the world checks per map on the Deck after
  deployment; `make check` green; full Deck `make test`: 2680 passed, 1 failed (the known `bots.tickbudget`
  baseline case), 1 skipped, including all `maps_css_data.lua` cases. Human checkpoint pending.
- The generated-layout proposal below (R1 to R7) is unchanged and still awaits approval.

## Original proposal (2026-11-28)

Draft for the maintainer's review. Nothing here is approved or authorized: it proposes design revisions that need
explicit approval before any implementation, and it does not grant device or publication permissions.
Research and measurements: [notes/39](../../notes/39-css-map-objectives.md).

## Goal and scope

The maintainer asked (2026-11-28) that CS:S maps support not only TDM but also S&D, Domination, Hardpoint and the
other objective modes, and that respawn modes get sensible spawn points there. Today on the 18 installed CS:S maps
only TDM, FFA, Kill Confirmed and Infection are offered; automatic S&D is ready on 4 of 12 `de_` maps; respawns use
only the two spawn rooms (notes/39 sections 1, 4).

In scope:

1. Fix automatic S&D on `de_` maps (spawn entities float above the floor) and choose A/B labels that match the map.
2. Generated layouts for Domination (3 flags) and Hardpoint (rotating zones) on maps with two team spawn sets and a
   navmesh, starting with CS:S `de_` and `cs_` maps.
3. S&D on `cs_` (hostage) maps through generated sites.
4. Generated navmesh spawn points for respawn modes when the detected spawns are only two team bases.

Out of scope: maps without two team spawn sets (pure DM maps, `gm_` maps), automatic nav generation, authored map
packs, the S&D gameplay rules (`02-modes.md` d.8), bot behaviour changes, Infection (no map data).

## Proposed design revisions (need approval)

| # | Decision now | Proposed change |
| --- | --- | --- |
| R1 | `03-mapdata.md` d.4: objective modes are hidden without data; "no other objective generator is approved" | Allow generated Domination and Hardpoint layouts on loaded maps that have a navmesh and two team spawn sets (T/CT or equivalent), lower priority than authored data, validated before a playable start |
| R2 | `03-mapdata.md` d.10 and the S&D contract rule 4: labels by AABB centre order; "No dependency on nav place names" | Label A/B from, in order: targetname letter (`A`, `bombsite_a`, `Bombsite A`), nav place `BombsiteA`/`BombsiteB` at the site, then the existing geometric order |
| R3 | `03-mapdata.md` d.10: S&D spawns must be grounded within 16 units | Snap spawn entities down to the floor (bounded downward hull trace) before the safety checks; keep every other check |
| R4 | `03-mapdata.md` d.10 and `02-modes.md` d.10: automatic S&D only for `de_` maps with bomb targets | Also offer S&D provisionally on `cs_` maps with hostages: sites from the hostage cluster or the generic two-site rule, attackers = CT spawns |
| R5 | `03-mapdata.md` d.3 and d.7: respawn candidates are the detected entities; the navmesh fallback only without entities (and the quality supplement only for one tight cluster) | When the detected spawns form exactly two team clusters (CS maps), add a generated farthest-point navmesh set for respawns in respawn modes; the first spawn of a match stays in the team base |
| R6 | `02-modes.md` d.6/d.8 and the S&D contract: mode-specific; nothing for generated Dom/HP | Provisional eligibility for Dom/HP on unloaded maps (like S&D on `de_`), or only after the map is loaded (see question 2) |
| R7 | Map anchors only from live entities | Read anchors (buy zones, hostages, rescue zones, bomb targets) from the loaded map's BSP entity and model lumps; no new SENT registrations |

## API contract sketch (for review, not frozen)

Pure, shared, plain data in and out; engine reads stay in thin server glue (`AGENTS.md` thin-glue rule).

```lua
-- Input built once per map load by server glue.
---@class PW.MapAxisInput
---@field areas { id: integer, center: Vector, sizeX: number, sizeY: number, place: string, bad: boolean,
---  adj: integer[], cost: number[] }[]        -- directed edges, ladders excluded
---@field spawns { [1]: Vector[], [2]: Vector[] } -- floor-snapped team spawn positions
---@field rooms { mins: Vector, maxs: Vector }[]  -- buy zones (spawn rooms)
---@field anchors table<string, { pos: Vector, mins?: Vector, maxs?: Vector, name: string }[]>
---@field clear fun(pos: Vector): boolean         -- injected hull + floor probe

PW.MapAxis.Build(input) -> axis | nil, reason       -- distances, ratio, openness, candidates
PW.MapAxis.Domination(axis, params) -> { flags = { A = Vector, B = Vector, C = Vector } } | nil, reason
PW.MapAxis.Hardpoint(axis, params) -> { zones = { { id, pos, radius, above, below }, ... } } | nil, reason
PW.MapAxis.SndSites(axis, params) -> sites (existing S&D shape) | nil, reason      -- cs_ maps
PW.MapAxis.Spawns(axis, params) -> { { pos = Vector, yaw = number }, ... }         -- respawn set
```

Outputs use the existing authored schemas, pass the existing validators (`dom:ValidateMapData`,
`PW.Hardpoint.ValidateLayout` and `CheckActivation`, `PW.SND.Validate` and `Activate`) and are stored through the
existing generated layer `PW.Map.SetGeneratedModeData` (today S&D-only through readiness). Parameters and their
measured defaults are in notes/39 section 6. Every search is bounded (candidate caps, 4096-area cap as today).

## TDD plan

Tests first in `addons/privatewar/lua/tests/privatewar/`, GLuaTest. All existing T-11.12, S&D automatic-map,
T-2.4, T-2.7 to T-2.13 and Hardpoint cases stay as they are.

Mandatory new cases (proposal):

1. Pure axis: a hand-built directed graph with two spawn sets gives the expected `dT`, `dCT`, `r`; one-way pockets
   (reachable but no way back) are never candidates; disconnected components are ignored.
2. Pure openness and spawn rooms: areas inside an expanded room AABB or with a `*spawn*` place are excluded.
3. Domination: B has `|r - 0.5| <= 0.05` (with the bounded relaxation) and is the most open candidate; A and C lie in
   their ratio bands, at least 640 units from B and 1024 from each other; the mirror asymmetry is minimal among the
   evaluated pairs; output passes `dom:ValidateMapData`; identical input in any enumeration order gives identical
   flags.
4. Hardpoint: 3 to 4 zones, pairwise separation at least the scaled minimum, ordered by the rotation rule; relaxation
   happens only when fewer than 3 zones result; output passes `ValidateLayout`; determinism.
5. S&D floor snap: a spawn 40 units above the floor is accepted after snapping; one above a pit deeper than the
   trace limit is rejected; snapping never moves a spawn upward or into a wall.
6. S&D labels: targetname letter wins; place name wins over geometry; geometry as before when neither exists;
   conflicting targetname and place rejects or follows a fixed documented priority.
7. Hostage sites: two distant hostage clusters give two sites; one cluster gives cluster plus generic site; a cluster
   inside the T spawn falls back to the generic rule; attackers are the CT pool.
8. Respawn set: farthest-point sampling gives at most N points, each at least the minimum separation apart, all
   hull-clear; applied only when detected spawns are two team clusters; first spawn stays in the team pool.
9. Glue (in-game, smoke-level): on one `de_` and one `cs_` map the generated layouts are ready within the measured
   budget, authored data still wins, map cleanup and reload rebuild the generated data, a rejected layout returns the
   lobby with a visible reason.

## Verification plan

`nix develop --command make check`, then `make test` with the maintainer's permission on a free Deck. Human
checkpoint on representative maps: de_dust2, de_nuke (stacked sites), de_train, cs_office, cs_militia, de_tides
(small map): flag and zone placement feel, bot play in Domination and Hardpoint, S&D labels and spawns, respawn feel
in TDM and FFA.

## Evidence

[notes/39](../../notes/39-css-map-objectives.md): in-game measurements on the Steam Deck (2026-11-28) on 18 CS:S maps
through the dev bridge, with an in-memory prototype only. Not done: screenshots and a bot match on injected
Domination/Hardpoint data (the Deck went offline; notes/39 section 8). No GLuaTest run, no human acceptance.

## Questions for the maintainer

1. **Approve generated Domination and Hardpoint layouts (R1)?** Recommended: yes, for loaded maps with a navmesh and
   two team spawn sets, authored data first, failure hides the mode with a reason.
2. **When are generated Dom/HP offered (R6)?** Options: (a) provisionally on unloaded `de_`/`cs_` maps like S&D,
   with validation after load; (b) only for the currently loaded map. Recommended: (a), the same lifecycle as S&D,
   because players pick modes before the map loads; failure returns to the lobby with a reason.
3. **S&D labels (R2)?** Recommended: targetname letter, then nav place, then geometry. It fixes 8 of 12 measured maps.
4. **S&D on `cs_` maps (R4)?** Options: (a) yes, hostage-cluster site plus generic site, attackers CT; (b) not
   supported. Recommended: (a) as beta: 5 of 6 maps produce a layout and 4 of them are fair (cs_italy is unfair,
   cs_militia fails), site quality is lower than on `de_` maps and needs the human checkpoint.
5. **Respawns on CS maps (R5)?** Recommended: yes, generated farthest-point set (24 points) for respawns in respawn
   modes, team bases for the first spawn of a match, existing runtime scoring (enemy distance, line of sight) unchanged.
6. **Hardpoint zone count and size?** Recommended: up to 4 zones, radius 160 (the gm_construct authored zones use 192;
   CS rooms are smaller), rotation starting at the most balanced zone, then the farthest remaining zone.
7. **Ladders?** Recommended: keep excluding ladder links from fairness and reachability until bots can climb them.
