#!/usr/bin/env bash
# Offline fixtures for runtime query; no game, Deck, or persistent state.
set -o errexit -o nounset -o pipefail
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp --directory)"
trap 'rm --recursive --force -- "$tmp"' EXIT
cat >"$tmp/run.log" <<'EOF'
noise
[PW] runtime {"schema":1,"kind":"begin","run":"r1","match":0,"round":0,"phase":"LOBBY","time":0,"tick":0,"seconds":30,"map":"gm_construct"}
EOF
cat >"$tmp/run.console" <<'EOF'
unrelated
[PW] runtime {"schema":1,"kind":"PW_PlayerSpawned","run":"r1","match":1,"round":1,"phase":"LIVE","time":0.9,"tick":60,"player":7,"entity":4,"bot":true,"alive":true,"observer":0,"pos":"0 0 0"}
[PW] runtime {"schema":1,"kind":"PW_PlayerSpawned","run":"r1","match":1,"round":1,"phase":"LIVE","time":0.9,"tick":60,"player":8,"entity":5,"bot":true,"alive":true,"observer":0,"pos":"20 0 0"}
[PW] runtime {"schema":1,"kind":"sample","run":"r1","match":1,"round":1,"phase":"LIVE","time":1,"tick":66,"player":7,"entity":4,"bot":true,"alive":true,"observer":0,"pos":"0 0 0","attackHeld":true,"bulletHookCalls":0,"target":"9"}
[PW] runtime {"schema":1,"kind":"sample","run":"r1","match":1,"round":1,"phase":"LIVE","time":2,"tick":132,"player":7,"entity":4,"bot":true,"alive":true,"observer":0,"pos":"0 0 0","attackHeld":false,"bulletHookCalls":1}
[PW] runtime {"schema":1,"kind":"sample","run":"r1","match":1,"round":1,"phase":"LIVE","time":4,"tick":264,"player":7,"entity":4,"bot":true,"alive":true,"observer":0,"pos":"1 0 0"}
[PW] runtime {"schema":1,"kind":"death","run":"r1","match":1,"round":1,"phase":"LIVE","time":4.5,"tick":290,"player":7}
[PW] runtime {"schema":1,"kind":"sample","run":"r1","match":1,"round":1,"phase":"LIVE","time":5,"tick":330,"player":7,"entity":4,"bot":true,"alive":false,"observer":5,"pos":"1 0 0"}
[PW] runtime {"schema":1,"kind":"sample","run":"r1","match":2,"round":0,"phase":"LOBBY","time":6,"tick":396,"player":7,"entity":8,"bot":true,"alive":true,"observer":0,"pos":"1 0 0"}
[PW] runtime-complete {"schema":1,"kind":"end","run":"r1","match":2,"round":0,"phase":"LOBBY","time":30,"tick":1980,"frames":0,"dropped":2}
EOF
bash "$here/runtime-query.sh" --timeline "$tmp/run.log" "$tmp/run.console" >"$tmp/out.json"
jq --exit-status '
  .status == "incomplete" and .coverage.dropped == 2 and .coverage.sample_rows == 5 and
  ([.groups[] | select(.match == 1 and .player == 7) | .active_samples] == [3]) and
  ([.groups[] | select(.match == 2) | .active_samples] == [0]) and
  ([.groups[] | select(.match == 1 and .player == 7) | .timeline | length] == [6]) and
  (.groups | length) == 3 and
  .spawn_proximity.comparable_pairs == 1 and .spawn_proximity.near_pairs == 1 and
  ([.groups[] | select(.match == 1 and .player == 7) | .movement.valid_pairs] == [1]) and
  ([.groups[] | select(.match == 1 and .player == 7) | .movement.stationary_pairs] == [1]) and
  ([.groups[] | select(.match == 1 and .player == 7) | .movement.discontinuous_pairs] == [1]) and
  ([.groups[] | select(.match == 1 and .player == 7) | .combat.attack_known] == [2]) and
  ([.groups[] | select(.match == 1 and .player == 7) | .combat.bullet_hook_known] == [2]) and
  ([.groups[] | select(.match == 1 and .player == 7) | .events.deaths] == [1]) and
  ([.groups[] | select(.match == 1 and .player == 7) | .spawn_proximity.death_within_5s] == [1])
' "$tmp/out.json" >/dev/null
# Missing final is incomplete; missing signals are unavailable, not zero.
printf '%s\n' '{"schema":1,"kind":"begin","run":"r2","match":0,"round":0,"phase":"LOBBY","time":0,"tick":0}' \
    '{"schema":1,"kind":"sample","run":"r2","match":0,"round":0,"phase":"LOBBY","time":1,"tick":1,"player":3,"entity":2,"bot":true,"alive":true,"observer":0}' >"$tmp/partial.jsonl"
bash "$here/runtime-query.sh" "$tmp/partial.jsonl" >"$tmp/partial.out"
jq --exit-status '.status == "incomplete" and .coverage.dropped == null and .groups[0].combat.attack_known == 0 and .groups[0].combat.attack_held == null' "$tmp/partial.out" >/dev/null
# An event-only run cannot invent samples or movement.
printf '%s\n' '{"schema":1,"kind":"begin","run":"r3","match":0,"round":0,"phase":"LIVE","time":0,"tick":0}' \
    '{"schema":1,"kind":"death","run":"r3","match":0,"round":0,"phase":"LIVE","time":1,"tick":1,"player":4}' \
    '{"schema":1,"kind":"end","run":"r3","match":0,"round":0,"phase":"LIVE","time":2,"tick":2,"frames":0,"dropped":0}' >"$tmp/events.jsonl"
bash "$here/runtime-query.sh" "$tmp/events.jsonl" >"$tmp/events.out"
jq --exit-status '.status == "incomplete" and .coverage.sample_rows == 0 and .groups[0].events.deaths == 1 and .groups[0].movement.stationary_pairs == null and .groups[0].spawn_proximity.near_pairs == null and .groups[0].spawn_proximity.death_within_5s == null' "$tmp/events.out" >/dev/null
# Conflicting runs, malformed payloads and unsupported schema must not be silently aggregated.
printf '%s\n' '{"schema":2,"kind":"begin","run":"r4"}' >"$tmp/bad.jsonl"
if bash "$here/runtime-query.sh" "$tmp/bad.jsonl" >"$tmp/bad.out" 2>&1; then echo 'unsupported schema accepted' >&2; exit 1; fi
printf '%s\n' '[PW] runtime {broken' >"$tmp/bad.log"
if bash "$here/runtime-query.sh" "$tmp/bad.log" >"$tmp/bad.out" 2>&1; then echo 'malformed row accepted' >&2; exit 1; fi
# Death, respawn, duplicate samples and malformed time/position cannot masquerade as movement.
printf '%s\n' '{"schema":1,"kind":"begin","run":"r5","match":0,"round":0,"phase":"LIVE","time":0,"tick":0}' \
    '{"schema":1,"kind":"sample","run":"r5","match":0,"round":0,"phase":"LIVE","time":1,"tick":1,"player":2,"entity":2,"bot":true,"alive":true,"observer":0,"pos":"0 0 0"}' \
    '{"schema":1,"kind":"death","run":"r5","match":0,"round":0,"phase":"LIVE","time":1.2,"tick":2,"player":2}' \
    '{"schema":1,"kind":"PW_PlayerSpawned","run":"r5","match":0,"round":0,"phase":"LIVE","time":1.5,"tick":3,"player":2,"entity":2,"pos":"0 0 0"}' \
    '{"schema":1,"kind":"sample","run":"r5","match":0,"round":0,"phase":"LIVE","time":2,"tick":4,"player":2,"entity":2,"bot":true,"alive":true,"observer":0,"pos":"0 0 0"}' \
    '{"schema":1,"kind":"sample","run":"r5","match":0,"round":0,"phase":"LIVE","time":2,"tick":4,"player":2,"entity":2,"bot":true,"alive":true,"observer":0,"pos":"0 0 0"}' \
    '{"schema":1,"kind":"sample","run":"r5","match":0,"round":0,"phase":"LIVE","time":3,"tick":5,"player":2,"entity":2,"bot":true,"alive":true,"observer":0,"pos":"0 0 invalid 0"}' \
    '{"schema":1,"kind":"end","run":"r5","match":0,"round":0,"phase":"LIVE","time":4,"tick":6,"frames":3,"dropped":0}' >"$tmp/edges.jsonl"
bash "$here/runtime-query.sh" "$tmp/edges.jsonl" >"$tmp/edges.out"
jq --exit-status '.groups[0].movement.valid_pairs == 0 and .groups[0].movement.boundary_pairs == 1 and .groups[0].movement.discontinuous_pairs == 1 and .groups[0].movement.unknown_pairs == 1' "$tmp/edges.out" >/dev/null
# Targets are known only with a string field; death-like markers cannot act as samples.
printf '%s\n' '{"schema":1,"kind":"begin","run":"r6","match":0,"round":0,"phase":"LIVE","time":0,"tick":0}' \
    '{"schema":1,"kind":"sample","run":"r6","match":0,"round":0,"phase":"LIVE","time":1,"tick":1,"player":9,"entity":9,"bot":true,"alive":true,"observer":0,"target":"","attackHeld":false,"bulletHookCalls":1}' \
    '{"schema":1,"kind":"sample","run":"r6","match":0,"round":0,"phase":"LIVE","time":2,"tick":2,"player":9,"entity":9,"bot":true,"alive":true,"observer":0,"target":"5","attackHeld":true,"bulletHookCalls":0}' \
    '{"schema":1,"kind":"sample","run":"r6","match":0,"round":0,"phase":"LIVE","time":3,"tick":3,"player":9,"entity":9,"bot":true,"alive":true,"observer":0}' \
    '{"schema":1,"kind":"end","run":"r6","match":0,"round":0,"phase":"LIVE","time":4,"tick":4,"frames":3,"dropped":0}' >"$tmp/signals.jsonl"
bash "$here/runtime-query.sh" "$tmp/signals.jsonl" >"$tmp/signals.out"
jq --exit-status '.groups[0].combat.target_known == 2 and .groups[0].combat.target_present == 1 and .groups[0].combat.target_absent == 1 and .groups[0].combat.target_absent_attack_held == 0 and .groups[0].combat.target_present_attack_held == 1 and .groups[0].combat.bullet_hook_positive == 1 and .groups[0].combat.bullet_hook_without_attack == 1' "$tmp/signals.out" >/dev/null
# A matching closing frame with a truncated frame set or out-of-order boundary is not complete.
printf '%s\n' '{"schema":1,"kind":"begin","run":"r7","match":0,"round":0,"phase":"LIVE","time":0,"tick":0,"seconds":30}' \
    '{"schema":1,"kind":"frame","run":"r7","match":0,"round":0,"phase":"LIVE","time":1,"tick":1,"frame":1}' \
    '{"schema":1,"kind":"end","run":"r7","match":0,"round":0,"phase":"LIVE","time":30,"tick":30,"frames":30,"dropped":0}' >"$tmp/truncated.jsonl"
bash "$here/runtime-query.sh" "$tmp/truncated.jsonl" >"$tmp/truncated.out"
jq --exit-status '.status == "incomplete" and .coverage.observed_frame_rows == 1 and .coverage.frames == 30' "$tmp/truncated.out" >/dev/null
printf '%s\n' '{"schema":1,"kind":"begin","run":"r8","match":0,"round":0,"phase":"LIVE","time":2,"tick":2}' \
    '{"schema":1,"kind":"end","run":"r8","match":0,"round":0,"phase":"LIVE","time":1,"tick":1,"frames":0,"dropped":0}' >"$tmp/reversed.jsonl"
if bash "$here/runtime-query.sh" "$tmp/reversed.jsonl" >"$tmp/bad.out" 2>&1; then echo 'reversed boundary accepted' >&2; exit 1; fi
# Raw active filtering: dead, observing, unknown or lobby samples never count as active.
printf '%s\n' '{"schema":1,"kind":"begin","run":"r9","match":1,"round":1,"phase":"LIVE","time":0,"tick":0}' \
    '{"schema":1,"kind":"sample","run":"r9","match":1,"round":1,"phase":"LIVE","time":1,"tick":1,"player":4,"entity":4,"bot":true,"alive":false,"observer":0,"attackHeld":true,"bulletHookCalls":1}' \
    '{"schema":1,"kind":"sample","run":"r9","match":1,"round":1,"phase":"LIVE","time":2,"tick":2,"player":4,"entity":4,"bot":true,"alive":true,"observer":5,"attackHeld":true,"bulletHookCalls":1}' \
    '{"schema":1,"kind":"sample","run":"r9","match":1,"round":1,"phase":"LIVE","time":3,"tick":3,"player":4,"entity":4,"bot":true,"alive":true,"attackHeld":true,"bulletHookCalls":1}' \
    '{"schema":1,"kind":"end","run":"r9","match":1,"round":1,"phase":"LIVE","time":4,"tick":4,"frames":0,"dropped":0}' >"$tmp/active.jsonl"
bash "$here/runtime-query.sh" "$tmp/active.jsonl" >"$tmp/active.out"
jq --exit-status '.groups[0].samples == 3 and .groups[0].active_samples == 0 and .groups[0].combat.attack_known == 0 and .groups[0].combat.attack_held == null and (.groups[0] | has("timeline") | not)' "$tmp/active.out" >/dev/null
# Duplicate/missing frame ordinals are incomplete even if total count matches.
printf '%s\n' '{"schema":1,"kind":"begin","run":"r10","match":0,"round":0,"phase":"LIVE","time":0,"tick":0}' \
    '{"schema":1,"kind":"frame","run":"r10","match":0,"round":0,"phase":"LIVE","time":1,"tick":1,"frame":1}' \
    '{"schema":1,"kind":"frame","run":"r10","match":0,"round":0,"phase":"LIVE","time":2,"tick":2,"frame":1}' \
    '{"schema":1,"kind":"end","run":"r10","match":0,"round":0,"phase":"LIVE","time":3,"tick":3,"frames":2,"dropped":0}' >"$tmp/duplicate.jsonl"
bash "$here/runtime-query.sh" "$tmp/duplicate.jsonl" >"$tmp/duplicate.out"
jq --exit-status '.status == "incomplete"' "$tmp/duplicate.out" >/dev/null
# End with all 30 frames and no drops is complete; a missing frame is incomplete even with a drop count.
{
    printf '%s\n' '{"schema":1,"kind":"begin","run":"complete","match":0,"round":0,"phase":"LIVE","time":0,"tick":0,"seconds":30}'
    for ((i=1; i<=30; i++)); do
        printf '{"schema":1,"kind":"frame","run":"complete","match":0,"round":0,"phase":"LIVE","time":%d,"tick":%d,"frame":%d}\n' "$i" "$i" "$i"
    done
    printf '%s\n' '{"schema":1,"kind":"end","run":"complete","match":0,"round":0,"phase":"LIVE","time":30,"tick":30,"frames":30,"dropped":0}'
} >"$tmp/complete.jsonl"
bash "$here/runtime-query.sh" "$tmp/complete.jsonl" >"$tmp/complete.out"
jq --exit-status '.status == "complete" and .coverage.observed_frame_rows == 30' "$tmp/complete.out" >/dev/null
# A single reported drop cannot explain 29 missing frames; only unique in-range ordinals are accepted.
printf '%s\n' '{"schema":1,"kind":"begin","run":"dropped","match":0,"round":0,"phase":"LIVE","time":0,"tick":0}' \
    '{"schema":1,"kind":"frame","run":"dropped","match":0,"round":0,"phase":"LIVE","time":1,"tick":1,"frame":1}' \
    '{"schema":1,"kind":"end","run":"dropped","match":0,"round":0,"phase":"LIVE","time":30,"tick":30,"frames":30,"dropped":1}' >"$tmp/dropped.jsonl"
bash "$here/runtime-query.sh" "$tmp/dropped.jsonl" >"$tmp/dropped.out"
jq --exit-status '.status == "incomplete" and .coverage.missing_frame_rows == 29' "$tmp/dropped.out" >/dev/null
# Exactly one missing frame may be explained by one dropped row; duplicate or out-of-range frames never can.
{
    printf '%s\n' '{"schema":1,"kind":"begin","run":"validdrop","match":0,"round":0,"phase":"LIVE","time":0,"tick":0}'
    for ((i=1; i<=29; i++)); do
        printf '{"schema":1,"kind":"frame","run":"validdrop","match":0,"round":0,"phase":"LIVE","time":%d,"tick":%d,"frame":%d}\n' "$i" "$i" "$i"
    done
    printf '%s\n' '{"schema":1,"kind":"end","run":"validdrop","match":0,"round":0,"phase":"LIVE","time":30,"tick":30,"frames":30,"dropped":1}'
} >"$tmp/validdrop.jsonl"
bash "$here/runtime-query.sh" "$tmp/validdrop.jsonl" >"$tmp/validdrop.out"
jq --exit-status '.status == "complete_with_drops" and .coverage.missing_frame_rows == 1' "$tmp/validdrop.out" >/dev/null
jq --compact-output 'if .kind == "frame" and .frame == 29 then .frame = 28 else . end' "$tmp/validdrop.jsonl" >"$tmp/dupdrop.jsonl"
bash "$here/runtime-query.sh" "$tmp/dupdrop.jsonl" >"$tmp/dupdrop.out"
jq --exit-status '.status == "incomplete"' "$tmp/dupdrop.out" >/dev/null
jq --compact-output 'if .kind == "frame" and .frame == 29 then .frame = 31 else . end' "$tmp/validdrop.jsonl" >"$tmp/rangedrop.jsonl"
bash "$here/runtime-query.sh" "$tmp/rangedrop.jsonl" >"$tmp/rangedrop.out"
jq --exit-status '.status == "incomplete"' "$tmp/rangedrop.out" >/dev/null
# Failure diagnostics are not valid terminal markers and remain explicitly incomplete.
printf '%s\n' '[PW] runtime {"schema":1,"kind":"begin","run":"failed","match":0,"round":0,"phase":"LIVE","time":0,"tick":0}' \
    '[PW] runtime-failed failed simulated failure' >"$tmp/failed.log"
bash "$here/runtime-query.sh" "$tmp/failed.log" >"$tmp/failed.out"
jq --exit-status '.status == "incomplete" and .coverage.observer_failed == true' "$tmp/failed.out" >/dev/null
# Literal filename with equals sign must not be interpreted as an awk variable assignment.
cp -- "$tmp/complete.jsonl" "$tmp/with=equals.jsonl"
(cd -- "$tmp" && bash "$here/runtime-query.sh" 'with=equals.jsonl') >"$tmp/equals.out"
jq --exit-status '.status == "complete"' "$tmp/equals.out" >/dev/null
# Scheduler rollups are per phase/round with known denominators; malformed and duplicate frames cannot inflate them.
cat >"$tmp/scheduler.jsonl" <<'EOF'
{"schema":1,"kind":"frame","run":"sched","match":1,"round":1,"phase":"LIVE","time":3,"tick":3,"frame":3,"scheduler":{"lastTickMs":3,"deferred":1,"overBudgetTicks":7,"errors":0}}
{"schema":1,"kind":"frame","run":"sched","match":1,"round":1,"phase":"LIVE","time":1,"tick":1,"frame":1,"scheduler":{"lastTickMs":1,"deferred":0,"overBudgetTicks":4,"errors":0}}
{"schema":1,"kind":"frame","run":"sched","match":1,"round":1,"phase":"LIVE","time":2,"tick":2,"frame":2,"scheduler":{"lastTickMs":-1,"deferred":"0"}}
{"schema":1,"kind":"frame","run":"sched","match":1,"round":1,"phase":"LIVE","time":4,"tick":4,"frame":4,"scheduler":{"lastTickMs":100}}
{"schema":1,"kind":"frame","run":"sched","match":1,"round":1,"phase":"LIVE","time":4,"tick":4,"frame":4,"scheduler":{"lastTickMs":100}}
{"schema":1,"kind":"frame","run":"sched","match":1,"round":1,"phase":"POSTMATCH","time":5,"tick":5,"frame":5,"scheduler":false}
EOF
bash "$here/runtime-query.sh" "$tmp/scheduler.jsonl" >"$tmp/scheduler.out"
jq --exit-status '
    .status == "incomplete" and
    ([.scheduler[] | select(.phase == "LIVE")] | length == 1 and .[0] == {
      match:1, round:1, phase:"LIVE", frames:3, last_tick_ms:{known:2,median:2,max:3},
      deferred:{known:2,positive:1}, over_budget_ticks:{known:2,first:4,last:7}, errors:{known:2,first:0,last:0}
    }) and
    ([.scheduler[] | select(.phase == "POSTMATCH") | .last_tick_ms] == [{known:0,median:null,max:null}])
' "$tmp/scheduler.out" >/dev/null
jq --exit-status '.scheduler == []' "$tmp/events.out" >/dev/null
printf '[runtime-query] offline fixtures passed\n'
