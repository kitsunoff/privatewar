#!/usr/bin/env bash
# Offline synthetic regression cases; no game or device access.
set -o errexit -o nounset -o pipefail
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp --directory)"
trap 'rm --recursive --force -- "$tmp"' EXIT
{
    printf '%s\n' '{"schema":1,"kind":"begin","run":"a","match":1,"round":1,"phase":"LIVE","time":0,"tick":0}'
    for ((i=1; i<=4; i++)); do
        printf '{"schema":1,"kind":"sample","run":"a","match":1,"round":1,"phase":"LIVE","time":%d,"tick":%d,"player":7,"entity":7,"bot":true,"alive":true,"observer":0,"intentJump":true,"behavior":"%s","target":"8","targetVisible":true,"contactAge":0.1,"contactSource":"sight","attackHeld":false,"bulletHookCalls":0,"cachedReloading":false,"weapon":"rifle","clip":0,"cachedCapacity":30,"cachedReserve":0,"tacticsAge":0.1}\n' "$i" "$i" "$([[ $((i % 2)) == 0 ]] && printf b || printf a)"
    done
    printf '%s\n' '{"schema":1,"kind":"end","run":"a","match":1,"round":1,"phase":"LIVE","time":30,"tick":30,"frames":30,"dropped":30}'
} >"$tmp/rich.jsonl"
printf '%s\n' '{"jump_min_samples":3,"behavior_min_changes":3,"contact_min_samples":3,"empty_min_samples":3,"max_cache_age_seconds":1,"min_pair_gap_seconds":0.5,"max_pair_gap_seconds":1.5}' >"$tmp/config.json"
bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/rich.jsonl" >"$tmp/rich.out"
jq --exit-status '.anomalies.groups[0] as $g | .status == "complete_with_drops" and $g.jump.status == "OBSERVED" and $g.jump.max_consecutive == 4 and $g.behavior.status == "OBSERVED" and $g.behavior.changes == 3 and $g.visible_inactive.status == "OBSERVED" and $g.empty.status == "OBSERVED" and $g.empty.known == 4 and $g.repaths.status == "NOT_MEASURED" and $g.idle.status == "NOT_MEASURED"' "$tmp/rich.out" >/dev/null
jq --exit-status '.anomalies.spawn_proximity.status == "NOT_MEASURED" and .anomalies.start_limits.status == "NOT_MEASURED" and .anomalies.coverage_warning != null' "$tmp/rich.out" >/dev/null
# Independent hit counters may not cross threshold by combining distinct lives or a long gap.
jq --compact-output 'if .kind == "sample" and .time == 2 then .kind="death" | .time=1.5 else . end' "$tmp/rich.jsonl" >"$tmp/aggregate-life.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/aggregate-life.jsonl" >"$tmp/aggregate-life.out"
jq --exit-status '.anomalies.groups[0].visible_inactive.status == "BELOW_THRESHOLD" and .anomalies.groups[0].empty.status == "BELOW_THRESHOLD"' "$tmp/aggregate-life.out" >/dev/null
jq --compact-output 'if .kind == "sample" and .time >= 3 then .time += 3 else . end' "$tmp/rich.jsonl" >"$tmp/aggregate-gap.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/aggregate-gap.jsonl" >"$tmp/aggregate-gap.out"
jq --exit-status '.anomalies.groups[0].visible_inactive.status == "BELOW_THRESHOLD" and .anomalies.groups[0].empty.status == "BELOW_THRESHOLD" and .anomalies.groups[0].ineligible_behavior_pairs == 1' "$tmp/aggregate-gap.out" >/dev/null
# The timeline flag remains composable with anomalies and the baseline completion fields stay unchanged.
bash "$here/runtime-query.sh" --timeline --anomalies "$tmp/config.json" "$tmp/rich.jsonl" >"$tmp/timeline.out"
jq --exit-status '.status == "complete_with_drops" and (.groups[0].timeline | length) == 4 and .anomalies.groups[0].jump.status == "OBSERVED"' "$tmp/timeline.out" >/dev/null
# Only comparable same-boundary starts may count as proximity, with no collision inference.
{
    printf '%s\n' '{"schema":1,"kind":"begin","run":"spawn","match":0,"round":0,"phase":"LIVE","time":0,"tick":0}'
    printf '%s\n' '{"schema":1,"kind":"PW_PlayerSpawned","run":"spawn","match":0,"round":0,"phase":"LIVE","time":1,"tick":1,"player":1,"pos":"0 0 0"}'
    printf '%s\n' '{"schema":1,"kind":"PW_PlayerSpawned","run":"spawn","match":0,"round":0,"phase":"LIVE","time":1,"tick":1,"player":2,"pos":"20 0 0"}'
} >"$tmp/spawn.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/spawn.jsonl" >"$tmp/spawn.out"
jq --exit-status '.anomalies.spawn_proximity.status == "OBSERVED" and .anomalies.spawn_proximity.comparable_pairs == 1 and .anomalies.spawn_proximity.near_pairs == 1' "$tmp/spawn.out" >/dev/null
# The bot roster cap is reported only when the additive frame field exists.
printf '%s\n' '{"schema":1,"kind":"begin","run":"skip","match":0,"round":0,"phase":"LIVE","time":0,"tick":0}' \
    '{"schema":1,"kind":"frame","run":"skip","match":0,"round":0,"phase":"LIVE","time":1,"tick":1,"frame":1,"botsSkipped":2}' >"$tmp/skip.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/skip.jsonl" >"$tmp/skip.out"
jq --exit-status '.anomalies.sampler_coverage.frames_with_bot_limit == 1 and .anomalies.sampler_coverage.frames_with_known_limit == 1' "$tmp/skip.out" >/dev/null
# Missing fields and inactive entities never become negative evidence.
printf '%s\n' '{"schema":1,"kind":"begin","run":"b","match":1,"round":1,"phase":"LIVE","time":0,"tick":0}' \
    '{"schema":1,"kind":"sample","run":"b","match":1,"round":1,"phase":"LIVE","time":1,"tick":1,"player":8,"entity":8,"bot":true,"alive":true,"observer":0}' \
    '{"schema":1,"kind":"sample","run":"b","match":1,"round":1,"phase":"LIVE","time":2,"tick":2,"player":9,"entity":9,"bot":true,"alive":false,"observer":5,"intentJump":true,"clip":0,"cachedCapacity":30,"cachedReserve":0,"tacticsAge":0}' >"$tmp/missing.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/missing.jsonl" >"$tmp/missing.out"
jq --exit-status 'all(.anomalies.groups[]; .jump.status == "NOT_MEASURED" and .empty.status == "NOT_MEASURED" and .visible_inactive.status == "NOT_MEASURED")' "$tmp/missing.out" >/dev/null
# Active samples without a stable entity identity cannot carry an anomaly across lives.
jq --compact-output 'if .kind == "sample" then del(.entity) else . end' "$tmp/rich.jsonl" >"$tmp/no-entity.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/no-entity.jsonl" >"$tmp/no-entity.out"
jq --exit-status '.anomalies.groups[0].active_samples == 0 and .anomalies.groups[0].jump.status == "NOT_MEASURED" and .anomalies.groups[0].empty.status == "NOT_MEASURED"' "$tmp/no-entity.out" >/dev/null
# Death/spawn, large gaps, duplicate timestamps and entity changes break streaks and comparisons.
jq --compact-output 'if .kind == "sample" and .time == 2 then .time=4 elif .kind == "sample" and .time == 3 then .time=4 elif .kind == "sample" and .time == 4 then .time=5 | .entity=10 else . end' "$tmp/rich.jsonl" >"$tmp/gaps.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/gaps.jsonl" >"$tmp/gaps.out"
jq --exit-status '.anomalies.groups[0].jump.status != "OBSERVED" and .anomalies.groups[0].behavior.status == "NOT_MEASURED"' "$tmp/gaps.out" >/dev/null
jq --compact-output 'if .kind == "sample" and .time == 2 then .kind="death" else . end' "$tmp/rich.jsonl" >"$tmp/life.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/life.jsonl" >"$tmp/life.out"
jq --exit-status '.anomalies.groups[0].jump.status != "OBSERVED" and .anomalies.groups[0].behavior.status != "OBSERVED"' "$tmp/life.out" >/dev/null
# Repeated counts must not combine separate lives, gaps or changing behavior streaks.
jq --compact-output 'if .kind == "sample" and .time == 2 then .time=1.2 | .kind="death" elif .kind == "sample" and .time == 3 then .time=2 elif .kind == "sample" and .time == 4 then .time=3 else . end' "$tmp/rich.jsonl" >"$tmp/split.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/split.jsonl" >"$tmp/split.out"
jq --exit-status '.anomalies.groups[0].jump.status == "BELOW_THRESHOLD" and .anomalies.groups[0].behavior.status == "BELOW_THRESHOLD"' "$tmp/split.out" >/dev/null
# Freshness, reloading, active fire, missing clip, negative ammo and changed config must not falsely flag.
jq --compact-output 'if .kind == "sample" then .contactAge=5 | .cachedReloading=true | .clip=-1 | .cachedReserve=-1 else . end' "$tmp/rich.jsonl" >"$tmp/guard.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/guard.jsonl" >"$tmp/guard.out"
jq --exit-status '.anomalies.groups[0].visible_inactive.status == "NOT_MEASURED" and .anomalies.groups[0].empty.status == "NOT_MEASURED"' "$tmp/guard.out" >/dev/null
for mutation in 'del(.weapon)' 'del(.clip)' '.cachedCapacity=0' '.clip=40' '.clip=0.5' '.cachedReserve=0.5' '.tacticsAge=20' '.attackHeld=true' '.bulletHookCalls=1' '.bulletHookCalls=0.5' 'del(.contactSource)'; do
    jq --compact-output "if .kind == \"sample\" then $mutation else . end" "$tmp/rich.jsonl" >"$tmp/mutation.jsonl"
    bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/mutation.jsonl" >"$tmp/mutation.out"
    case $mutation in
        *attackHeld*|*bulletHookCalls*|*contactSource*) jq --exit-status '.anomalies.groups[0].visible_inactive.status != "OBSERVED"' "$tmp/mutation.out" >/dev/null ;;
        *) jq --exit-status '.anomalies.groups[0].empty.status == "NOT_MEASURED"' "$tmp/mutation.out" >/dev/null ;;
    esac
done
printf '%s\n' '{"jump_min_samples":5}' >"$tmp/custom.json"
bash "$here/runtime-query.sh" --anomalies "$tmp/custom.json" "$tmp/rich.jsonl" >"$tmp/custom.out"
jq --exit-status '.anomalies.groups[0].jump.status == "BELOW_THRESHOLD" and .anomalies.config.jump_min_samples == 5' "$tmp/custom.out" >/dev/null
for invalid in '{"max_pair_gap_seconds":0}' '{"idle_min_pairs":1.5}' '{"repath_min_delta":0}' '{"min_move_intent":0}' '{"idle_max_displacement":-1}' '{"jump_min_samples":1.5}' '{"extra":3}' '{"min_pair_gap_seconds":2,"max_pair_gap_seconds":1}' '{"jump_min_samples":"3"}' '[]' '{} {}'; do
    printf '%s\n' "$invalid" >"$tmp/bad.json"
    if bash "$here/runtime-query.sh" --anomalies "$tmp/bad.json" "$tmp/rich.jsonl" >"$tmp/bad.out" 2>&1; then echo "invalid config accepted: $invalid" >&2; exit 1; fi
done
# New additive intent and exact goal identity: three stationary adjacent pairs and three observed repath increments.
jq --compact-output 'if .kind == "sample" then .intentMove=10 | .pos="0 0 0" | .path=[10,20,30] | .goalInstance=41 | .repaths=(.time - 1) else . end' "$tmp/rich.jsonl" >"$tmp/goal.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/goal.jsonl" >"$tmp/goal.out"
jq --exit-status '.anomalies.groups[0] as $g | $g.idle.status == "OBSERVED" and $g.idle.known == 3 and $g.idle.max_consecutive == 3 and $g.repaths.status == "OBSERVED" and $g.repaths.known == 3 and $g.repaths.goals[0].goal_instance == 41 and $g.repaths.goals[0].observed_delta == 3' "$tmp/goal.out" >/dev/null
# Repaths are separated per entity + exact goal, never carried across gaps, observed deaths or counter decreases.
jq --compact-output 'if .kind == "sample" then .repaths=0 else . end' "$tmp/goal.jsonl" >"$tmp/no-repaths.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/no-repaths.jsonl" >"$tmp/no-repaths.out"
jq --exit-status '.anomalies.groups[0].repaths.status == "BELOW_THRESHOLD" and .anomalies.groups[0].repaths.known == 3 and .anomalies.groups[0].repaths.goals[0].observed_delta == 0' "$tmp/no-repaths.out" >/dev/null
jq --compact-output 'if .kind == "sample" and .time == 3 then .goalInstance=42 | .repaths=0 elif .kind == "sample" and .time == 4 then .goalInstance=42 | .repaths=1 else . end' "$tmp/goal.jsonl" >"$tmp/goals.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/goals.jsonl" >"$tmp/goals.out"
jq --exit-status '.anomalies.groups[0].repaths.known == 2 and ([.anomalies.groups[0].repaths.goals[].observed_delta] == [1,1])' "$tmp/goals.out" >/dev/null
jq --compact-output 'if .kind == "sample" and .time == 3 then .repaths=0 else . end' "$tmp/goal.jsonl" >"$tmp/reset.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/reset.jsonl" >"$tmp/reset.out"
jq --exit-status '.anomalies.groups[0].repaths.status == "NOT_MEASURED" and .anomalies.groups[0].repaths.known == 0 and (.anomalies.groups[0].repaths.goals | length) == 0 and .anomalies.groups[0].repaths.counter_resets == 1 and .anomalies.groups[0].repaths.quarantined_segments == 1' "$tmp/reset.out" >/dev/null
# Repath request deltas remain measurable while a sampled path is empty or unavailable.
jq --compact-output 'if .kind == "sample" then .path=[] else . end' "$tmp/goal.jsonl" >"$tmp/pending-path.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/pending-path.jsonl" >"$tmp/pending-path.out"
jq --exit-status '.anomalies.groups[0].idle.status == "NOT_MEASURED" and .anomalies.groups[0].repaths.goals[0].observed_delta == 3' "$tmp/pending-path.out" >/dev/null
# The same numeric goal ID after an entity change is a separate segment, not one accumulated threshold.
jq --compact-output 'if .kind == "sample" and .time >= 3 then .entity=70 | .repaths=(.time - 3) else . end' "$tmp/goal.jsonl" >"$tmp/entity-goal.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/entity-goal.jsonl" >"$tmp/entity-goal.out"
jq --exit-status '.anomalies.groups[0].repaths.status == "BELOW_THRESHOLD" and .anomalies.groups[0].repaths.known == 2 and ([.anomalies.groups[0].repaths.goals[].observed_delta] == [1,1]) and ([.anomalies.groups[0].repaths.goals[].entity] == [7,70])' "$tmp/entity-goal.out" >/dev/null
# Missing or invalid fields, an empty path and absent intent must not turn into zero measurements.
for mutation in 'del(.intentMove)' '.intentMove=-1' 'del(.pos)' '.pos="bad"' '.path=[]' '.path=[1,2]' 'del(.path)' 'del(.goalInstance)' '.goalInstance=0' '.goalInstance=1.5' 'del(.repaths)' '.repaths=-1' '.repaths=1.5'; do
    jq --compact-output "if .kind == \"sample\" then $mutation else . end" "$tmp/goal.jsonl" >"$tmp/goal-mutation.jsonl"
    bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/goal-mutation.jsonl" >"$tmp/goal-mutation.out"
    case $mutation in
        *goalInstance*|*repaths*) jq --exit-status '.anomalies.groups[0].repaths.status == "NOT_MEASURED"' "$tmp/goal-mutation.out" >/dev/null ;;
        *) jq --exit-status '.anomalies.groups[0].idle.status == "NOT_MEASURED"' "$tmp/goal-mutation.out" >/dev/null ;;
    esac
done
# A LIVE -> non-LIVE -> LIVE excursion or duplicate frame never bridges adjacent retained samples.
for mutation in 'if .time == 2 then .phase="LOBBY" else . end' 'if .time == 2 then .time=1 | .tick=1 else . end'; do
    jq --compact-output "if .kind == \"sample\" then $mutation else . end" "$tmp/goal.jsonl" >"$tmp/interrupted.jsonl"
    bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/interrupted.jsonl" >"$tmp/interrupted.out"
    jq --exit-status 'all(.anomalies.groups[]; .idle.status != "OBSERVED" and .repaths.known <= 1)' "$tmp/interrupted.out" >/dev/null
done
# A death event must break a pair even when it has no match or round ordinal in the grouped stream.
jq --compact-output 'if .kind == "sample" and .time == 2 then .kind="death" | .time=1.5 | .round=2 else . end' "$tmp/goal.jsonl" >"$tmp/foreign-death.jsonl"
printf '%s\n' '{"max_pair_gap_seconds":3,"idle_min_pairs":1,"repath_min_delta":1}' >"$tmp/wide.json"
bash "$here/runtime-query.sh" --anomalies "$tmp/wide.json" "$tmp/foreign-death.jsonl" >"$tmp/foreign-death.out"
jq --exit-status '[.anomalies.groups[] | select(.round == 1) | .idle.known] == [1] and [.anomalies.groups[] | select(.round == 1) | .repaths.known] == [1]' "$tmp/foreign-death.out" >/dev/null
# Configurable large gaps must not bridge an intervening phase, and duplicate frame peers are ambiguous.
printf '%s\n' '{"max_pair_gap_seconds":3,"idle_min_pairs":1,"repath_min_delta":1}' >"$tmp/wide.json"
jq --compact-output 'if .kind == "sample" and .time == 2 then .phase="LOBBY" else . end' "$tmp/goal.jsonl" >"$tmp/intervening.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/wide.json" "$tmp/intervening.jsonl" >"$tmp/intervening.out"
jq --exit-status '[.anomalies.groups[] | select(.phase == "LIVE") | .idle.known] == [1] and [.anomalies.groups[] | select(.phase == "LIVE") | .repaths.known] == [1]' "$tmp/intervening.out" >/dev/null
jq --compact-output 'if .kind == "sample" and .time == 2 then ., . else . end' "$tmp/goal.jsonl" >"$tmp/duplicate-peer.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/wide.json" "$tmp/duplicate-peer.jsonl" >"$tmp/duplicate-peer.out"
jq --exit-status '.anomalies.groups[0].idle.known == 1 and .anomalies.groups[0].repaths.known == 1' "$tmp/duplicate-peer.out" >/dev/null
# All timestamps involved in a repeated duplicate are ambiguous, even when the config lowers the threshold.
jq --compact-output 'if .kind == "sample" and .time == 2 then ., . elif .kind == "sample" and .time >= 3 then empty else . end' "$tmp/goal.jsonl" >"$tmp/end-duplicate.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/wide.json" "$tmp/end-duplicate.jsonl" >"$tmp/end-duplicate.out"
jq --exit-status '.anomalies.groups[0].idle.status == "NOT_MEASURED" and .anomalies.groups[0].repaths.status == "NOT_MEASURED"' "$tmp/end-duplicate.out" >/dev/null
# Non-sample phase/round events also delimit identity even if ordinal values repeat.
jq --compact-output 'if .kind == "sample" and .time == 2 then .kind="phase" | .time=1.5 else . end' "$tmp/goal.jsonl" >"$tmp/phase-event.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/wide.json" "$tmp/phase-event.jsonl" >"$tmp/phase-event.out"
jq --exit-status '.anomalies.groups[0].idle.known == 1 and .anomalies.groups[0].repaths.known == 1' "$tmp/phase-event.out" >/dev/null
# Custom thresholds are applied; visible displacement above tolerance stays below the idle threshold.
printf '%s\n' '{"idle_min_pairs":2,"idle_max_displacement":2,"min_move_intent":5,"repath_min_delta":2}' >"$tmp/move-config.json"
bash "$here/runtime-query.sh" --anomalies "$tmp/move-config.json" "$tmp/goal.jsonl" >"$tmp/move-config.out"
jq --exit-status '.anomalies.config.idle_min_pairs == 2 and .anomalies.groups[0].idle.status == "OBSERVED" and .anomalies.groups[0].repaths.status == "OBSERVED"' "$tmp/move-config.out" >/dev/null
jq --compact-output 'if .kind == "sample" then .pos=((.time * 10 | tostring) + " 0 0") else . end' "$tmp/goal.jsonl" >"$tmp/moved.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/move-config.json" "$tmp/moved.jsonl" >"$tmp/moved.out"
jq --exit-status '.anomalies.groups[0].idle.status == "BELOW_THRESHOLD" and .anomalies.groups[0].idle.known == 3' "$tmp/moved.out" >/dev/null
# No movement intent is a measured negative, not idle while trying to move.
jq --compact-output 'if .kind == "sample" then .intentMove=0 else . end' "$tmp/goal.jsonl" >"$tmp/no-intent.jsonl"
bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/no-intent.jsonl" >"$tmp/no-intent.out"
jq --exit-status '.anomalies.groups[0].idle.status == "BELOW_THRESHOLD"' "$tmp/no-intent.out" >/dev/null
# Nonconsecutive samples, timestamps, death, phase or entity boundaries cannot form eligible pairs.
for mutation in 'if .time >= 3 then .time += 3 else . end' 'if .time == 3 then .time=2 else . end' 'if .time == 3 then .entity=70 else . end' 'if .time == 3 then .alive=false else . end' 'if .time == 3 then .phase="LOBBY" else . end' 'if .time == 3 then .kind="death" else . end'; do
    jq --compact-output "if .kind == \"sample\" then $mutation else . end" "$tmp/goal.jsonl" >"$tmp/boundary.jsonl"
    bash "$here/runtime-query.sh" --anomalies "$tmp/config.json" "$tmp/boundary.jsonl" >"$tmp/boundary.out"
    jq --exit-status 'all(.anomalies.groups[]; .idle.status != "OBSERVED" and .repaths.known < 3)' "$tmp/boundary.out" >/dev/null
done
printf '[runtime-anomalies] offline fixtures passed\n'
