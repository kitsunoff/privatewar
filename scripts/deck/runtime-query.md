# Runtime sample query

Analyze saved runtime sample artifacts locally; the query never contacts a device. The default profile reads schema 1.
For the explicit schema-2 profile, see [Hardpoint study](#hardpoint-study-opt-in-schema-2). For schema 1, pass both
the synchronous stdout and fresh console artifact because `begin` may be in stdout while samples and `end` are in the console:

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

## Hardpoint study (opt-in schema 2)

`--hardpoint` selects a separate, fixed study profile. It accepts only bare JSONL from a single bounded capture, not
schema-1 console lines, fresh-run logs or `--anomalies` configurations. See the
[completed `de_port` observation](../../changes/in-progress/objective-bot-crowding.md) for the field findings and next
experiments. This is dev-only observation, not production telemetry or a general match recorder.

### Prepare and arm

Live steps require explicit authorization, a confirmed-free Deck, and the [locked Nix workflow][deck]. Use an isolated
multiplayer `de_port` listen server with `pw_dev` on and capacity for ten bots plus the host. Set Custom Hardpoint (no
playlist), 300-second match, 60-second visits, score limit 1000, and a stable 5v5 roster of managed Veteran bots. Record
whether Potato weapons are enabled and keep it unchanged. Disable guest joins for the isolated run. Do not overlap with
game tests or another sampler.

There is **no host parking or roster setup built in**. Before arming, the only human must be the listen host, already
parked as a non-solid, no-target roaming spectator outside the intro participant roster. The capture does not admit,
park, move, spawn or restore anyone and does not start the match or change gameplay settings. Use a separately
authorized fixture or workflow to establish those conditions, and restore separately. If you cannot establish them, do
not attempt to arm by bypassing the capture checks.

From the repository root, assemble a single server Lua file in a private temporary directory. `build` is a lowercase
hexadecimal revision label (7–40 characters) for the code actually deployed. The example assumes that revision is
the current `HEAD`; verify this before using the label. The payload is passed as a function to the sampler, not deployed
as an addon or loaded from a remote path.

```bash
umask 077
scratch=$(mktemp --directory)
build=$(git rev-parse --short HEAD)
{
    printf '%s\n' 'local function hardpoint(...)'
    cat scripts/deck/hp-capture.lua
    printf '\n%s\n' 'end' 'local function sample(...)'
    cat scripts/deck/runtime-sample.lua
    printf '\nend\nsample({profile = "hp", build = "%s"}, hardpoint)\n' "$build"
} >"$scratch/arm.lua"
```

After the setup is ready, evaluate the bundle from `LOBBY` or early Hardpoint `PREMATCH`, before LIVE:

```bash
nix develop --command make lua-eval LUA="$scratch/arm.lua" REALM=server
```

Record the returned run token. The sampler must see the start and the authoritative time-limit result; a started
match or an armed status alone does not count. It samples the first observed tick in each one-second LIVE bin,
never backfills missing bins, and has wall-clock
limits of 120 seconds while armed and 420 seconds after start. The host and roster are checked throughout the
collection; configuration drift, early finish, missing bins or absent result cannot yield a complete capture.

### Export and validate

Before reloading or leaving the map, use small Lua files with the same locked server evaluator. To read status, use
`print(util.TableToJSON(assert(PWDevHPCapture).Status(), false))`. Wait for terminal `ok` or `aborted`; verify the run
token and record the declared page, byte, row, frame and sample counts. Pages reside in server memory, not in the
console. Capture hooks are removed on termination; the export handle remains until discarded or lost on map change.

For each index from 1 through `pages`, evaluate the following Lua, substituting the recorded token and index.
The `print` wrapper appends a newline, so remove exactly the final LF from the page first. Use Make's
`--no-print-directory` and redirect inside the Nix shell (not outside `nix develop`, whose startup may print).
Save only successful synchronous stdout to a separate file per page. Never include stderr, status, the console or
other runs. Check every transfer's exit status.

```lua
local capture = assert(PWDevHPCapture)
assert(capture.Status().run == "RECORDED_RUN_TOKEN", "unexpected capture")
local page = capture.Page(1)
assert(page:sub(-1) == "\n", "page lacks its closing LF")
print(page:sub(1, -2))
```

For example, save that probe as `page.lua` and transfer its output to `page-001.jsonl`:

```bash
nix develop --command bash -c '
    make --no-print-directory lua-eval LUA="$1/page.lua" REALM=server >"$1/page-001.jsonl"
' bash "$scratch"
```

Each page is at most 48 KiB minus two bytes, within the 65,536-byte evaluator stdout limit. Preserve byte order and line
endings; concatenate numerically ordered pages without a separator or pass them in order to the query. Compare their
total bytes and line count with `Status().bytes` and `Status().rows`; the end row's `bytes` counts the body *before*
that end row. Run the validator locally, for example:

```bash
nix develop --command bash scripts/deck/runtime-query.sh --hardpoint "$scratch/capture.jsonl"
nix develop --command bash scripts/deck/runtime-query.sh --hardpoint --timeline "$scratch/capture.jsonl"
nix develop --command bash scripts/deck/hp-query-selftest.sh
```

A complete report requires ordered begin/end boundaries and clocks, one frame for each of 300 LIVE bins, ten unique
roster-matched rows per frame (3,000 total), consistent life, observer, zone, visit, and score evidence, no omissions,
and a valid time-limit result plus cleanup declaration. The capture is capped at 8,000 rows and 8 MiB; the reader
also bounds total input size. An incomplete capture emits coverage diagnostics, no visit analysis, and exits nonzero.
Do not combine attempts, sort rows to make a broken stream pass, or interpret malformed or missing data as zero.
The validator checks structural evidence, not provenance; compare the archived run setup and status before using it.

After export, release retained pages with `assert(PWDevHPCapture).Discard("RECORDED_RUN_TOKEN")`. For an active run
that must stop, call `Abort` with the exact run token first (then export diagnostics if needed, or discard). Check
terminal status, hook removal and separate fixture restoration on success and failure. Never reload a live match to
recover an export while someone else is using it.

### Interpret and keep private

- Report coverage and known/unknown denominators per visit and team. Keep cylinder occupancy, order positions,
  goals, projected goals and bot feet separate. Quantized coordinates near boundaries can disagree with engine
  occupancy; dwell counts observed bins, not uninterrupted seconds.
- Aligned movement uses planar distance and yaw, speed and a vertical-gap proxy. Proximity does not prove collision,
  common floor, blocked routes or poor coverage. A single map/run cannot establish a bot policy change.
- Utility rows, target/contact visibility, aim state and reload are cached or sampled. They do not give the ready set,
  selection roll, complete transitions or current muzzle LOS. Attack intent, held input and prior-interval bullet
  hooks are different observations; none counts confirmed shots or hits. At 1 Hz short events can be missed.
- Scheduler and collection timings are sampled instrumentation, not client FPS or an observer-off comparison.
  This workflow does not replace device, performance or human acceptance tests.
- Keep raw pages, run/status records, Lua setup fixtures, console artifacts and screenshots out of Git and publication.
  Raw data contains run-local IDs, coordinates and internal game state. The report uses capture-local bot labels and
  omits raw IDs, coordinates and free-form reasons, but review any derived output before sharing, especially timelines.

[deck]: ../../TASKS.md#make-targets-for-deck-development
