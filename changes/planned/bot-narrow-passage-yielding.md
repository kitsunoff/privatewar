# Bot yielding in narrow passages

Status: `planned`
Recorded: 2026-12-27

During play, bots ran into each other in a narrow passage and neither could get through. Investigate the movement
and stuck-recovery layers in [Bots](../../design/07-bots.md) before choosing a fix. This is transit deadlock, not
the same as [crowding at objectives](../in-progress/objective-bot-crowding.md) or
[sharing a combat position](bot-combat-position-spacing.md).

- When both bots cannot fit, choose a stable right of way. One bot should yield, back out or take an available
  side space; both should resume their original movement once clear. Avoid both agents repeatedly changing their minds.
- Keep a bounded way out when there is no room to yield or the other bot stops, leaves or changes destination.
  Do not depend on disabling ordinary player collision.
- Verify repeatable progress in a one-bot-wide passage, no unnecessary yielding in a wide passage, and recovery
  when the blocker changes. Check the cost with multiple bots under the existing navigation budget.
