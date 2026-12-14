# Runtime sample query

Analyze saved schema-1 runtime sample artifacts locally; this command never contacts a device. Pass both the synchronous
stdout and fresh console artifact because `begin` may be in stdout while samples and `end` are in the console:

```bash
nix develop --command bash scripts/deck/runtime-query.sh run.log run.log.console
nix develop --command bash scripts/deck/runtime-query.sh --timeline run.log run.log.console
nix develop --command bash scripts/deck/runtime-query-selftest.sh
```

Raw JSONL is also accepted. Each input must contain only one run. An invalid JSON row, unknown schema, mixed runs or
duplicate boundaries is an error. `complete` requires begin, end, 30 uniquely numbered frame rows and no drops;
`complete_with_drops` requires unique in-range frame ordinals and no more missing frames than reported dropped rows;
otherwise `incomplete` applies. A `runtime-failed` line marks the input incomplete; the boolean is conservative and
requires single-run artifacts. The consumer cannot prove that the input files contain every emitted event; check the
separate run metadata and console
for timeout, truncation, overlapping tests and execution context.

Groups are keyed by run, match ordinal, round ordinal, phase and player UserID. Ordinal zero means a boundary was
already in progress or not observed. UserIDs are scoped to a run; entity indices are reported separately. Movement
pairs require LIVE, alive non-observing bot samples with the same entity, a 0.5–1.5 second gap, valid positions and no
observed death/spawn between samples. `stationary_pairs` means exactly equal sampled positions, not proof of being stuck;
the bot may have moved between samples. Combat counts use only LIVE, alive, non-observing bot samples and expose known
field denominators. `target` is the bot debug target field, not a visibility measurement. `bulletHookCalls` counts
engine bullet-hook calls during the preceding interval, not confirmed shots or hits; `attackHeld` is sampled input, so
these do not represent the same instant. Missing measurements are not converted into negative observations.

Spawn proximity compares `PW_PlayerSpawned` positions for different players in the same match, round and phase within
0.25 seconds; fewer than 32 units is a diagnostic threshold, not hull overlap or a policy assertion. Deaths within five
seconds are temporal associations, not a causal diagnosis. `--timeline` adds the observed rows for manual incident
inspection; without it the report is compact. Report `dropped`, incomplete windows, event loss, sampling interval and
all comparison denominators alongside any interpretation. These results do not replace a controlled game test.
