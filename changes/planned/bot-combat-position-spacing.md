# Bot combat position spacing

Status: `planned`
Recorded: 2026-12-27

During a firefight, bots stood almost shoulder to shoulder. Allied bots should prefer distinct useful firing
positions: for example, one uses cover while another takes a usable angle nearby. Do not require every bot to
take cover or push bots into worse positions solely to reach a spacing target.

- Examine the existing combat and cover selection in [Bots](../../design/07-bots.md). Test whether ally occupancy
  or a short-lived position reservation is enough before adding wider team coordination.
- Verify that bots spread out when viable positions exist, remain able to fight when space is limited, and release
  a position when the owner dies or moves away. Keep position queries bounded.
- This is distinct from [narrow-passage yielding](bot-narrow-passage-yielding.md) and
  [objective crowding](../in-progress/objective-bot-crowding.md). Reuse findings in the
  [Search & Destroy research](../in-progress/snd-rework-research.md) without duplicating shared movement work.
