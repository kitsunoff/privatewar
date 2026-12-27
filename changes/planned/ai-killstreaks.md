# AI killstreaks and a tier-three counter perk

Status: `planned`
Recorded: 2026-12-27

Add two in-game streaks and a perk to counter AI-controlled streaks. [Loadout](../../design/05-loadout.md) d.10
defers AI streaks until after MVP; keep this work separate from the existing strike and radar effects.

- **Sentry turret:** deploy a turret using the Half-Life 2 turret model. In team modes it targets and fires only
  at eligible opponents of its owner, never the owner or allies.
- **Attack helicopter:** the call uses the point the player's crosshair was aimed at. A Half-Life 2 helicopter
  visibly flies in from the edge of the map to that point, then engages enemies near its assigned area. Verify the
  full approach rather than spawning it already on station. Account for maps without a usable flight path or
  target point before committing a streak use.
- **Counter perk:** add a perk to the third tier/slot that counters AI-driven killstreaks, including both above.
  Define and approve the exact protection (target acquisition, damage or another effect), affected streaks,
  thresholds and non-team-mode behavior before implementing the shared contract. Do not imply protection from
  player-controlled attacks or non-AI streaks.

Separate the turret, helicopter and perk into reviewable slices under one targeting/lifecycle contract. Test
eligible targets, invalid placement, perk interaction, score attribution, cleanup on match end/abort and bounded
AI cost. Verify killstreak/perk presentation and in-game feel separately. Use mounted assets; do not vendor them.
