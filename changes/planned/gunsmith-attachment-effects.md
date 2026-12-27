# Gunsmith attachment effects on the current weapon

Status: `planned`
Recorded: 2026-12-27

An attachment is part of its weapon, not a separate weapon entry. In Gunsmith, show one short line explaining
how a candidate attachment changes the current build, for example `−12% vertical recoil · +8% ADS time`.
Do not add a weapon-base prefix, raw attachment ID or extra weapon-style label to that line.

- Prefer reliable deltas from the adapter. Where supported, derive them by comparing the current build with the
  same build after the candidate change, including the existing choice being replaced. Check the
  [adapter contract](../../docs/api/adapter.md) first; a base-only preview is not evidence of an attachment delta.
- Use a signed percentage when the magnitude is known and the baseline makes that percentage meaningful.
  If only the direction is supported, show `+` or `−` with the stat name and no number. Omit unknown or unchanged
  effects rather than showing invented values, zero impact or asset identifiers.
- Verify mixed positive/negative effects, changes to an already modified build, adapters with direction-only or
  absent data, and percentages with a zero baseline. Confirm the line remains readable and previewing it does not
  mutate the build. This is separate from [Pick 10 budget research](pick-10-budget-research.md).
