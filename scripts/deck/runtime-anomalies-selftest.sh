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
for invalid in '{"max_pair_gap_seconds":0}' '{"jump_min_samples":1.5}' '{"extra":3}' '{"min_pair_gap_seconds":2,"max_pair_gap_seconds":1}' '{"jump_min_samples":"3"}' '[]' '{} {}'; do
    printf '%s\n' "$invalid" >"$tmp/bad.json"
    if bash "$here/runtime-query.sh" --anomalies "$tmp/bad.json" "$tmp/rich.jsonl" >"$tmp/bad.out" 2>&1; then echo "invalid config accepted: $invalid" >&2; exit 1; fi
done
printf '[runtime-anomalies] offline fixtures passed\n'
