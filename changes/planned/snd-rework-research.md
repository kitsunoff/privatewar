# Search & Destroy rework research and decomposition

Status: `planned`
Recorded: 2026-12-27

Start with a code audit, not a runtime rewrite. Deliver an evidence-backed defect breakdown, ownership and API
boundaries, ordered implementation slices, existing and missing tests, and the decisions that need approval.
Preserve the current [mode](../../design/02-modes.md) and [bot](../../design/07-bots.md) rules until revised.

## Investigation tracks

1. **Bot planting failure.** A bot stopped by a container and did not plant. Trace authored or auto-detected
   site geometry, the assigned approach, path validity, arrival and line of sight, simulated use input, and the
   server interaction checks. Reproduce and distinguish stalled travel from rejected or interrupted planting.
   Plan bounded recovery when the carrier is stuck, loses its route or cannot complete the current task.
2. **Third-person spectator follow.** Remove first-person follow wherever spectator follow exists; verify SnD as
   the current case, without adding a spectator feature to other modes. Preserve living-teammate eligibility and a
   fixed camera when no valid target exists. Check target changes, respawn, hands and weapon rendering across
   supported bases. Coordinate the world-model check with [Potato weapons](potato-bot-weapons.md), not their rollout.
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
