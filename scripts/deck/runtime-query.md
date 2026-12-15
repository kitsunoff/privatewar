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
separate run metadata and console for timeout, truncation, overlapping tests and execution context.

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

## Scheduler observations

`scheduler` groups unique, valid frame ordinals by match, round and phase. It reports the known denominators, median and
maximum sampled last-tick time, positive deferred-work samples and first/last observed cumulative counters. Invalid or
missing scheduler fields do not become zero. The median describes these one-second snapshots, not all scheduler ticks.
The endpoints are not a rate or reset-aware delta. This data is not total engine frame time or client FPS. Check capture
coverage and use the same map, mode, bot count and observer settings before comparing runs.

## Optional anomaly observations

With the additive schema-1 sampler, an opt-in configuration enables an additional sampled-observation report:

```bash
printf '%s\n' '{}' > anomaly-config.json
nix develop --command bash scripts/deck/runtime-query.sh --anomalies anomaly-config.json run.log run.log.console
nix develop --command bash scripts/deck/runtime-anomalies-selftest.sh
```

The [sampler schema](runtime-sample.schema.json) documents the JSON row format. Older schema-1 logs are also accepted.
The configuration overrides any subset of these **illustrative, uncalibrated** defaults:

```json
{
  "jump_min_samples": 3,
  "behavior_min_changes": 3,
  "contact_min_samples": 3,
  "empty_min_samples": 3,
  "max_cache_age_seconds": 1,
  "min_pair_gap_seconds": 0.5,
  "max_pair_gap_seconds": 1.5,
  "idle_min_pairs": 3,
  "idle_max_displacement": 1,
  "min_move_intent": 1,
  "repath_min_delta": 3
}
```

Unknown keys, nonpositive or invalid numbers, noninteger counts and reversed pair gaps are rejected. `OBSERVED` is a
low-confidence sampled pattern, not a diagnosis; `BELOW_THRESHOLD` applies to known observations in this window and
never proves absence. `NOT_MEASURED` means required inputs or active samples are unavailable. Every group reports known
sample denominators, active samples and ineligible behavior pairs; missing fields, dead bots and spectators are not
zero. Gap, duplicate timestamp, entity change and observed spawn/death break consecutive comparisons for the original
four detectors. These are sampled sequences, not uninterrupted durations. Incomplete or dropped inputs carry a warning.

Jump means repeated sampled intent, not attempts. Behavior counts compare consecutive sampled labels, not all brain
transitions. Cached-visible, inactive-fire samples require fresh contact and tactics caches, a known contact source,
known attack state, zero previous-interval bullet calls and no cached reload; cache visibility is not current LOS and no
cause is inferred. Empty requires a known active weapon, nonnegative clip, positive cached capacity and fresh cached
reserve; both clip and reserve must be zero. This is not evidence of a reload failure. Spawn proximity reuses the base
32-unit/0.25-second pairs, not hull overlap; start limits are unavailable. Some bots may be skipped above the sampler
limit. None of these observations replace device tests.

When the newer sampler provides `intentMove` and `goalInstance`, idle compares adjacent active samples with a nonempty
sampled path, known positions and movement intent at least `min_move_intent` at both endpoints. It reports consecutive
pairs with displacement at most `idle_max_displacement` units; intent is not applied velocity, and no continuous idle,
collision or cause is implied. `idle_min_pairs` is an illustrative count, not a calibrated time threshold.

Repath deltas require a positive exact goal instance and nonnegative integer counters in consecutive active pairs.
They are accumulated only within one contiguous entity/goal segment; the maximum segment delta is compared with
`repath_min_delta`. Deltas count observed changes in the request counter, not completed paths; a path may be pending
or unavailable. Counter decrease quarantines the entire segment, including earlier deltas, and is counted separately.
Neither changed counters between unobserved samples nor goal identity across gaps is inferred. For these two indicators,
phase/round events, other-phase samples, duplicate timestamps, life boundaries, entity changes and configured time gaps
break pairs. Older logs without these fields remain `NOT_MEASURED`; an empty sampled path is not proof that no route
exists. All defaults are illustrative and not calibrated against a representative map set.
