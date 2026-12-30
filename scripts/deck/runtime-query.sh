#!/usr/bin/env bash
# Read local runtime-sample artifacts. The default v1 mode accepts prefixed logs or JSONL.
set -o errexit -o nounset -o pipefail
timeline=false
config=
hardpoint=false
while (( $# > 0 )); do
    case $1 in
        --hardpoint) hardpoint=true; shift ;;
        --timeline) timeline=true; shift ;;
        --anomalies) if (( $# < 2 )); then printf 'missing anomaly config\n' >&2; exit 2; fi; config=$2; shift 2 ;;
        --) shift; break ;;
        *) break ;;
    esac
done
if (( $# < 1 )); then
    printf 'usage: %s [--timeline] [--anomalies CONFIG.json] LOG [LOG ...]\n' "${0##*/}" >&2
    printf '       %s --hardpoint [--timeline] CAPTURE.jsonl [ORDERED_PART.jsonl ...]\n' "${0##*/}" >&2
    exit 2
fi
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
if $hardpoint; then
    if [[ -n $config ]]; then printf 'hardpoint mode does not accept anomaly configs\n' >&2; exit 2; fi
    bytes=0
    for input in "$@"; do
        if [[ ! -f $input || ! -r $input ]]; then printf 'unreadable hardpoint input\n' >&2; exit 2; fi
        size="$(wc --bytes < "$input")"
        bytes=$((bytes + size))
        if (( bytes > 8 * 1024 * 1024 + 65536 )); then printf 'hardpoint input exceeds size limit\n' >&2; exit 2; fi
    done
    # Concatenate ordered export pages byte-for-byte. jq's raw slurp preserves the closing LF.
    for input in "$@"; do cat < "$input"; done | jq --raw-input --slurp --argjson timeline "$timeline" --from-file <(
        awk '1' "$here"/hp-query-{common,validate,geometry,signals}.jq "$here/hp-query.jq"
    )
    exit
fi
if [[ -n $config && ( ! -f $config || ! -r $config ) ]]; then printf 'unreadable config: %s\n' "$config" >&2; exit 2; fi
for input in "$@"; do
    if [[ ! -f "$input" || ! -r "$input" ]]; then printf 'unreadable input: %s\n' "$input" >&2; exit 2; fi
done
# Parse only explicitly prefixed rows or JSON-looking lines. Never source/evaluate log contents.
for input in "$@"; do
    awk '
        /^\[PW\] runtime-failed / {print "{\"_runtime_failed\":true}"; next}
        /^\[PW\] runtime-complete / {sub(/^\[PW\] runtime-complete /, ""); print; next}
        /^\[PW\] runtime / {sub(/^\[PW\] runtime /, ""); print; next}
        /^[[:space:]]*\{/ {print}
    ' < "$input"
done | if [[ -n $config ]]; then
    # Compile the unchanged base expression and supplemental jq together; neither is evaluated as shell input.
    jq --slurp --argjson timeline "$timeline" --slurpfile config "$config" \
        --from-file <(printf 'def base:\n'; awk '1; END {print ";"}' "$here/runtime-query.jq"; \
            awk '1; END {print ";"}' "$here/runtime-anomalies.jq"; printf '\nanomaly_report($config; base)\n')
else
    jq --slurp --argjson timeline "$timeline" --from-file "$here/runtime-query.jq"
fi
