#!/usr/bin/env bash
# Offline, deterministic coverage, analysis, and redaction fixtures.
set -o errexit -o nounset -o pipefail
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp --directory)"
trap 'rm --recursive --force -- "$tmp"' EXIT
query() { bash "$here/runtime-query.sh" --hardpoint "$@"; }
assert_report() { jq --exit-status "$1" "$tmp/report.json" >/dev/null; }
mutate() {
    # Reseal bytes after applying a row mutation so the target validation is independent of transport.
    jq --slurp --join-output '
        .[-1] as $end | [.[:-1][] | ('"$1"') | tojson + "\n"] | add as $data
        | $data, ($end | .bytes = ($data|utf8bytelength) | ('"${2:-.}"') | tojson + "\n")
    ' "$tmp/good.jsonl" >"$tmp/case.jsonl"
}
incomplete() {
    local rc=0
    query "$tmp/case.jsonl" >"$tmp/report.json" || rc=$?
    [[ $rc == 1 ]]
    assert_report '.status == "incomplete" and .visits == [] and .coverage.expected_bins == 300'
    assert_report "$1"
}

jq --null-input --join-output --from-file "$here/hp-query-fixture.jq" >"$tmp/good.jsonl"
query "$tmp/good.jsonl" >"$tmp/report.json"
assert_report '.status == "complete" and .coverage.valid_bins == 300 and .coverage.frame_rows == 300 and
    .coverage.sample_rows == 3000 and .coverage.missing_bins == [] and .coverage.malformed_lines == [] and
    .coverage.jitter.known == 300 and .coverage.jitter.adjacent_sample_gap.known == 299 and
    .coverage.fields.bullets.known == 2999 and .coverage.events.deaths_reported == 1 and
    [.visits[].zone] == ["Middle", "BombsiteA", "House", "Alley", "Middle"]'
assert_report '.visits[0].teams[0] as $a | .visits[0].teams[1] as $b |
    $a.occupancy.inside == 179 and $a.occupancy.known == 299 and $b.occupancy.inside == 0 and
    $a.occupancy.first_entry.i == 0 and $a.occupancy.dwell.longest_samples == 60 and
    $a.dispersion.order.pair_distance.mean == 0 and $a.dispersion.feet.pair_distance.mean > 0 and
    $a.dispersion.paired_projected_goal.assigned.known == $a.dispersion.paired_projected_goal.feet.known and
    $a.dispersion.order_matches_active_visit.yes == 299 and
    $a.gaze.eye_velocity_deg.known > 0 and $a.gaze.eye_velocity_deg.mean < 35 and
    $a.gaze.goal_repath_delta.max == 1 and ($a.gaze.goal_status | any(.value == "failed" and .samples == 3)) and
    ($a.cover[] | select(.sprint == "yes" and .threat == "visible") | .samples > 0 and
    .attack_held.yes == 0 and .aim_owns_view.unknown == 1)'
assert_report '.visits[0].teams[0] as $a | $a.proximity.thresholds[] | select(.distance == 96) |
    .episodes | map(select(.bots == ["B01","B02"])) | map([.first_i,.last_i,.samples]) == [[0,4,5],[6,59,54]]'
assert_report '.visits[0].teams[0].utility | .eval.stale_candidates > 0 and .eval.fresh_candidates > 0 and .truncated.yes == 60'
assert_report 'all(.visits[].teams[]; has("timeline") | not)'
query --timeline "$tmp/good.jsonl" >"$tmp/report.json"
assert_report '.visits[0].teams[0].timeline[] | select(.bot == "B01" and .i == 1) |
    .action == "take_cover" and .location == "on_site" and .eye_velocity_deg == 1 and
    .target_present == true and .visible_contacts == 1 and .eval[0] == {action:"take_cover",rank:30,weight:0.8,age:0.1}'
assert_report '.visits[0].teams[0].timeline[] | select(.bot == "B01" and .i == 6) |
    .life == 2 and .previous_interval_hook_calls == null and .action_changed == null and .goal_progress == null'
assert_report 'tojson | [contains("private-"), contains("5000"), contains("0123456789abcdef")] | all(. == false)'

# A roaming engine observer can be alive with SOLID_BBOX but must explicitly be non-solid.
# Rotation projection may still be one sampler tick behind at a boundary.
mutate 'if .kind == "frame" then .observer.alive=true | .observer.solid=2 |
          if .i == 60 then .visit=1 | .zone="Middle" | .zoneDeadline=160 else . end else . end'
query "$tmp/case.jsonl" >"$tmp/report.json"
assert_report '.status == "complete" and .visits[0].observed_bins == 61 and .visits[1].first.i == 61'
split --lines=1651 --numeric-suffixes=1 "$tmp/good.jsonl" "$tmp/page part="
query "$tmp/page part=01" "$tmp/page part=02" >"$tmp/report.json"
assert_report '.status == "complete" and .coverage.lines == 3302'
mutate 'if .kind == "sample" and .i == 1 and .id == 101 then .p="private-invalid" | del(.eye,.observer) else . end'
query "$tmp/case.jsonl" >"$tmp/report.json"
assert_report '.status == "complete" and .coverage.fields.pos.unknown == 1 and
    .visits[0].teams[0].occupancy.occupancy_frames.unknown == 1'

# Exact holes, duplicates, unordered bins, bad timestamps/ticks, and unpaired rows remain distinguishable.
mutate 'select(.i != 7)'
incomplete '.coverage.missing_bins == [7] and .coverage.valid_bins == 299'
mutate 'if .kind == "frame" and .i == 8 then .i=7 else . end'
incomplete '.coverage.missing_bins == [8] and .coverage.duplicate_frame_bins == [7]'
mutate 'if .kind == "sample" and .i == 9 and .id == 101 then .id=102 else . end'
incomplete '.coverage.duplicate_samples == [{i:9,bot:"B02",rows:2}] and .coverage.incomplete_roster_bins == [9]'
mutate 'if .kind == "sample" and .i == 10 and .id == 101 then .tick+=1 else . end'
incomplete '.coverage.sample_clock_bins == [10]'
mutate 'if .i == 11 then .t+=1 elif .i == 12 then .tick=1627 | .wall=0 else . end'
incomplete '.coverage.bad_clock_bins == [11] and (.coverage.nonmonotonic_clock_bins | index(12) != null)'
mutate 'if .kind == "sample" and .i == 9 and .id == 101 then .i=8 else . end'
incomplete '.coverage.sample_order_bins == [8]'
mutate 'if .kind == "frame" and .i == 17 then .kind="begin" else . end'
incomplete '.coverage.begin_rows == 2 and .coverage.missing_bins == [17]'
mutate '.' 'empty'
incomplete '.coverage.end_rows == 0'

# Admission, mode, phase, rotation, dropped samples and stop reason are integrity gates.
mutate 'if .kind == "begin" then .mode="tdm" elif .kind == "frame" and .i == 13 then .phase="POSTMATCH" elif .kind == "frame" and .i == 14 then .observer.mode=5 elif .kind == "frame" and .i == 15 then del(.observer) else . end'
incomplete '.coverage.bad_mode_or_phase_bins == [13] and .coverage.bad_observer_bins == [14,15] and (.coverage.errors | index("header_context") != null)'
mutate 'if .kind == "frame" and .i == 61 then .visit=1 | .zone="Middle" | .zoneDeadline=160 else . end'
incomplete '.coverage.bad_zone_bins == [61]'
mutate 'if .kind == "frame" and .i == 20 then .observer.solid=2 | .observer.notSolid=false else . end'
incomplete '.coverage.bad_observer_bins == [20]'
mutate 'if .kind == "begin" then .settings.difficulty="recruit" | .roster[0].difficulty="recruit" else . end'
incomplete '(.coverage.errors | index("header_context") != null and index("header_roster") != null)'
mutate 'select(.kind != "sample" or .i != 21 or .id != 110)' '.omitted=1 | .samples=2999'
incomplete '.coverage.incomplete_roster_bins == [21] and .coverage.reported.omitted == 1'
mutate 'if .kind == "sample" and .i == 22 and .id == 101 then .entity=177 else . end' '.cleanup=false | .t=299.9'
incomplete '.coverage.bad_identity_bins == [22] and (.coverage.errors | index("finish") != null)'
mutate 'if .kind == "sample" and .i == 7 and .id == 101 then .life=1 else . end'
incomplete '.coverage.bad_life_bins == [7]'
mutate '.' '.bytes-=1 | .status="aborted"'
incomplete '(.coverage.errors | index("bytes") != null and index("finish") != null)'
mutate '.' '.samples-=1'
incomplete '(.coverage.errors | index("reported_counts") != null)'
mutate 'if .kind == "sample" and .i == 16 and .id == 101 then .run="private-other-run" else . end'
incomplete '(.coverage.foreign_run_lines | length) == 1 and .coverage.incomplete_roster_bins == [16]'
cp -- "$tmp/good.jsonl" "$tmp/case.jsonl"
printf '%s' '{"private-truncated-row"' >>"$tmp/case.jsonl"
incomplete '.coverage.malformed_lines == [3303] and (.coverage.errors | index("missing_final_lf") != null)'
assert_report 'tojson | contains("private-") | not'

bash "$here/runtime-query-selftest.sh"
bash "$here/runtime-anomalies-selftest.sh"
printf '[hp-query] offline fixtures passed\n'
