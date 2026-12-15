#!/usr/bin/env bash
# Local assertions for completed and failed run artifacts. Never contacts the Deck.
set -euo pipefail
source_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
reader="$source_dir/run-artifact.sh"
test_root="$(cd "${TMPDIR:-/tmp}" && pwd -P)"
work="$(mktemp -d "$test_root/pw-artifact-selftest.XXXXXXXX")"
cleanup() {
    [[ "$work" == "$test_root"/pw-artifact-selftest.* && ! -L "$work" && -d "$work" ]] && rm -r -- "$work"
}
trap cleanup EXIT
output="$work/match output.log"

printf 'first line\nsecond line without newline' > "$output"
bash "$reader" logs "$output" > "$work/logs"
cmp "$output" "$work/logs"
printf 'fresh console only\n' > "$output.console"
bash "$reader" console "$output" > "$work/console"
cmp "$output.console" "$work/console"

printf 'schema\t1\nrealm\tclient\nmap\tgm_construct\nmode\tsandbox\ncompletion\tmarker\noutcome\tmarker-timeout\nexit_status\t124\nstarted_utc\t2026-12-04T08:00:00Z\nfinished_utc\t2026-12-04T08:00:45Z\n' > "$output.meta"
bash "$reader" report "$output" > "$work/report"
grep -Fx 'realm: client' "$work/report"
grep -Fx 'outcome: marker-timeout' "$work/report"
grep -Fx 'exit_status: 124' "$work/report"
grep -Fx "stdout: $output" "$work/report"

if bash "$reader" report "$work/absent" > /dev/null 2>&1; then exit 1; fi
printf 'schema\t1\nrealm\tserver\nreadiness_stage\ttarget-restore-marker\noutcome\tready-timeout\nexit_status\t124\n' > "$output.meta"
bash "$reader" report "$output" > "$work/report"
grep --quiet --fixed-strings --line-regexp 'readiness_stage: target-restore-marker' "$work/report"
# Do not execute shell-looking metadata, and do not include arbitrary metadata in the report.
printf 'extra\t$(touch %s)\n' "$work/must-not-exist" >> "$output.meta"
bash "$reader" report "$output" > "$work/report"
[[ ! -e "$work/must-not-exist" ]]
if grep -F 'must-not-exist' "$work/report"; then exit 1; fi
printf 'outcome\tcompleted\n' >> "$output.meta"
if bash "$reader" report "$output" > /dev/null 2>&1; then exit 1; fi

printf '%s\n' 'Deck run-artifact checks passed.'
