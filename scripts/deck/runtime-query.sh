#!/usr/bin/env bash
# Read local runtime-sample v1 artifacts. Inputs may be prefixed logs or direct JSONL.
set -o errexit -o nounset -o pipefail
timeline=false
if [[ ${1:-} == --timeline ]]; then timeline=true; shift; fi
if (( $# < 1 )); then printf 'usage: %s [--timeline] LOG [LOG ...]\n' "${0##*/}" >&2; exit 2; fi
for input in "$@"; do
    if [[ ! -f "$input" || ! -r "$input" ]]; then printf 'unreadable input: %s\n' "$input" >&2; exit 2; fi
done
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# Parse only explicitly prefixed rows or JSON-looking lines. Never source/evaluate log contents.
for input in "$@"; do
    awk '
        /^\[PW\] runtime-failed / {print "{\"_runtime_failed\":true}"; next}
        /^\[PW\] runtime-complete / {sub(/^\[PW\] runtime-complete /, ""); print; next}
        /^\[PW\] runtime / {sub(/^\[PW\] runtime /, ""); print; next}
        /^[[:space:]]*\{/ {print}
    ' < "$input"
done | jq --slurp --argjson timeline "$timeline" --from-file "$here/runtime-query.jq"
