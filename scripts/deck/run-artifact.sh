#!/usr/bin/env bash
# Read local run artifacts without connecting to the Deck or sourcing metadata.
set -euo pipefail
if [[ $# != 2 || ( "$1" != logs && "$1" != console && "$1" != report ) || -z "$2" ]]; then
    printf 'usage: %s {logs|console|report} OUTPUT_PATH\n' "${0##*/}" >&2
    exit 2
fi
output="$2"
if [[ ! -f "$output" || ! -r "$output" ]]; then
    printf 'Deck run stdout file not found or unreadable: %s\n' "$output" >&2
    exit 2
fi
if [[ "$1" == logs || "$1" == console ]]; then
    stream="$output"
    if [[ "$1" == console ]]; then stream="$output.console"; fi
    if [[ ! -f "$stream" || ! -r "$stream" ]]; then
        printf 'Deck run log not found or unreadable: %s\n' "$stream" >&2
        exit 2
    fi
    cat < "$stream"
    exit
fi

meta="$output.meta"
if [[ ! -f "$meta" || ! -r "$meta" ]]; then
    printf 'Deck run metadata not found or unreadable: %s\n' "$meta" >&2
    exit 2
fi
# Keep the output order equal to the manifest order and expose only named fields.
if ! LC_ALL=C awk -F '\t' '
    $1 ~ /^(schema|realm|map|mode|completion|readiness_stage|outcome|exit_status|started_utc|finished_utc)$/ {
        if (NF != 2 || seen[$1]++ || $2 !~ /^[ -~]+$/) bad=1
        field[$1]=$2
        if ($1 != "schema") ordered[++n]=$1
    }
    END {
        if (bad || field["schema"] != "1" || field["outcome"] == "" ||
            field["exit_status"] !~ /^[0-9]+$/ || field["exit_status"] > 255) exit 1
        for (i=1; i<=n; i++) printf "%s: %s\n", ordered[i], field[ordered[i]]
    }
' < "$meta"; then
    printf 'Deck run metadata is incomplete, unsupported, or malformed: %s\n' "$meta" >&2
    exit 2
fi
printf 'stdout: %s\n' "$output"
if [[ -f "$output.console" ]]; then printf 'console: %s\n' "$output.console"; fi
