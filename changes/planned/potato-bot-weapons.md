# Bot-only simplified weapons ("potato weapons")

Status: `planned`  
Recorded: 2026-11-29

Undecided idea, saved by the maintainer for the future; not scheduled and not authorized for implementation.

Measurements (2026-11-29, `docs/perf-report.md`) show that bot-held ARC9 weapon logic is the largest remaining
frame cost on the Deck. After the playtest the maintainer kept this as a future idea to think about, not scheduled.

Weapon packs for GMod weapon bases are heavy (penetration, ballistics, effects) and cost frame time when many bots
shoot. Idea: a layer that takes the existing weapon bases (ARC9, MW Base, TFA) and, for bot-held weapons, drops the
expensive machinery while keeping the weapon's identity and balance-relevant stats.

Changing how bots hold and fire weapons changes `design/04-weapons.md` and `design/07-bots.md` and needs the
maintainer's decision. Bring it up when the measurements of
[Deck performance: frame drops while shooting with bots](../in-progress/deck-perf-frame-drops.md) show that bot-held weapon-base
logic dominates the cost.
