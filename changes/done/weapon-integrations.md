# Additional weapon-base integrations

Status: `done`  
Recorded: 2026-11-11  
Updated: 2026-11-28

The implementation scope moved to two records on 2026-11-21:
[TFA Base integration (T-3.7)](../in-progress/tfa-integration.md) and
[MW Base integration (T-3.8)](../in-progress/mwbase-integration.md). They own the deliverables, the Deck performance
profiles and the mandatory cases; the original entries in [TASKS.md](../../TASKS.md#phase-3--weapons) remain the
historical source of the T-3.7 and T-3.8 mandatory cases.

This record now tracks only the device blocker recorded in
[TASKS.md](../../TASKS.md#blocked-on-the-user): TFA Base, MW Base and the test weapon packs listed in the
prerequisites of the two planned records are not installed on the Deck. The user installs them; game tests then
require fresh explicit permission and confirmation that the Deck is free. When both are installed and confirmed,
move this record to `done` with that evidence. This record does not authorize installation or implementation.

## Resolution (2026-11-28)

The device blocker is resolved, so this record moves to `done` as its own text asks ("When both are installed and
confirmed, move this record to `done` with that evidence"). Evidence: TFA Base and MW Base with test weapon packs are
installed on the device, and agents ran the integrations in game on 2026-11-28 (in-game smoke of the T-3.7 and T-3.8
integrations; the numbers are in `docs/perf-report.md`). Caveats, not hidden:

- The installed TFA pack differs from the one recommended in the TFA record (an IW3-style pack; the base API matched).
- This record covered only the device blocker. It does not claim human acceptance, a passing merge gate or
  completed verification of either integration: both implementation records stay `in-progress` with their human
  checkpoints pending.
