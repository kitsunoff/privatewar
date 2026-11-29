#!/usr/bin/env bash
# Argument validation must fail before any connection or publication.
set -o errexit -o nounset -o pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
reject() {
    if DECK_HOST=unused bash "$here/publish.sh" "$@" >/dev/null 2>&1; then
        echo "unexpected success: $*" >&2
        exit 1
    fi
}
# accept EXPECTED ARGS...: --check must succeed offline and print exactly the resolved change note.
accept() {
    local expected="$1" actual
    shift
    actual="$(DECK_HOST=unused bash "$here/publish.sh" "$@")" || { echo "unexpected failure: $*" >&2; exit 1; }
    [[ "$actual" == "$expected" ]] || { echo "unexpected change note for: $*" >&2; exit 1; }
}
printf 'Update: line one\n\n[list]\n[*]Item\n[/list]\n' >"$tmp/multi.txt"
printf 'Caf\xc3\xa9\n' >"$tmp/unicode.txt"
printf 'one\r\ntwo\n' >"$tmp/crlf.txt"
: >"$tmp/empty.txt"
printf '\n\n' >"$tmp/blank.txt"

reject
reject update --id invalid --changes test
reject update --id 123
reject create
reject update --id 123 --changes test --unknown
reject update --id 123 --changes test --changes-file "$tmp/multi.txt"
reject update --id 123 --changes-file "$tmp/missing.txt"
reject update --id 123 --changes-file "$tmp/unicode.txt"
reject update --id 123 --changes-file "$tmp/crlf.txt"
reject update --id 123 --changes-file "$tmp/empty.txt"
reject update --id 123 --changes-file "$tmp/blank.txt"
reject create --icon "$tmp/multi.txt" --changes-file "$tmp/multi.txt"
reject create --icon "$tmp/multi.txt" --check
accept 'Fix bots' update --id 123 --changes 'Fix bots' --check
accept "$(cat "$tmp/multi.txt")" update --id 123 --changes-file "$tmp/multi.txt" --check
echo '[publish-selftest] argument validation ok'
