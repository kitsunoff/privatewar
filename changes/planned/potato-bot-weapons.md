# Bot-only simplified weapons ("potato weapons")

Status: `planned`  
Recorded: 2026-11-29

Updated: 2026-12-27

Model and source-identity rules are recorded below. The runtime and rollout still need design and verification;
this record schedules no implementation.

Measurements (2026-11-29, `docs/perf-report.md`) show that bot-held ARC9 weapon logic is the largest remaining
frame cost on the Deck. After the playtest the maintainer kept this as a future idea to think about, not scheduled.

Weapon packs for GMod weapon bases are heavy (penetration, ballistics, effects) and cost frame time when many bots
shoot. Use lightweight replacements for bot-held weapons only; humans keep their native SWEPs. The original weapon
remains the source of balance-relevant stats, the killfeed icon and firing sound. A substitute model does not
change which weapon supplies those values.

## Third-person model policy

| Source base | Third-person model |
| --- | --- |
| MW Base | Counter-Strike: Source (CS:S) substitute |
| ARC9 | CS:S substitute |
| TFA | Original model if it is a complete single model; otherwise a CS:S substitute |

Use existing model research to prepare mappings and validate mounted content; do not redistribute third-party
models, icons or sounds. Check fit in third-person spectator follow (see the
[Search & Destroy rework research](snd-rework-research.md)), native killfeed and firing audio, damage and firing
behaviour, missing-asset handling, and Deck performance against the same scene with the original weapons.

Check the substitution and rollout against [Weapons](../../design/04-weapons.md) and
[Bots](../../design/07-bots.md) before any runtime change. See the earlier
[frame-drop investigation](../done/deck-perf-frame-drops.md) for the baseline.
