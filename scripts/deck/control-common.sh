#!/usr/bin/env bash
# Shared state query for ready/status/doctor/map. Does not lock or access the Deck when sourced.
set -o errexit -o nounset -o pipefail
CONTROL_HERE="$(dirname "${BASH_SOURCE[0]}")"
control_worker='' control_scratch='' control_starting=0 control_signal=0

control_remove_scratch() {
    if [[ -n "$control_scratch" ]]; then
        # mktemp created this private directory; remove only our two named outputs.
        rm --force -- "$control_scratch/stdout" "$control_scratch/stderr"
        rmdir -- "$control_scratch"
        control_scratch=''
    fi
}

control_cleanup() {
    local rc=$?
    trap '' INT TERM HUP
    if [[ -n "$control_worker" ]]; then
        kill -s TERM "$control_worker" 2>/dev/null || true
        wait "$control_worker" || true
    fi
    control_remove_scratch || true
    if [[ -n "${_DECK_LOCK_OWNED:-}" ]]; then deck_lock_release; fi
    exit "$rc"
}

control_interrupt() {
    # Defer only until the async command's PID is available for cleanup.
    control_signal="$1"
    if (( ! control_starting )); then exit "$control_signal"; fi
}

control_lock() {
    # shellcheck source=scripts/deck/common.sh
    source "$CONTROL_HERE/common.sh"
    export PW_DECK_LOCK=1
    deck_lock
    # Re-entrant locks don't install signal handlers for the child. Still reap our eval before exiting.
    trap control_cleanup EXIT
    trap 'control_interrupt 130' INT
    trap 'control_interrupt 143' TERM
    trap 'control_interrupt 129' HUP
}

control_id() { [[ "$1" =~ ^[a-zA-Z0-9_][a-zA-Z0-9_-]*$ ]]; }
control_seconds() { [[ "$1" =~ ^[1-9][0-9]{0,3}$ ]] && (( $1 <= 3600 )); }

control_probe_budget() {
    probe_timeout="${PW_LUA_EVAL_TIMEOUT:-15}"
    if ! control_seconds "$probe_timeout"; then
        echo '[deck] PW_LUA_EVAL_TIMEOUT must be an integer from 1 to 3600 seconds' >&2
        exit 2
    fi
}

control_ready_budget() {
    if ! control_seconds "$1"; then
        echo '[deck] readiness timeout must be an integer from 1 to 3600 seconds' >&2
        exit 2
    fi
    control_probe_budget
}

# Outputs via variables to keep the state and last diagnostic separate from status text.
control_probe() {
    local raw rc=0 record
    control_starting=1
    if control_scratch="$(mktemp --directory)"; then
        PW_LUA_EVAL_TIMEOUT="$2" bash "$CONTROL_HERE/lua-eval.sh" "$CONTROL_HERE/control-probe.lua" "$1" \
            >"$control_scratch/stdout" 2>"$control_scratch/stderr" &
        control_worker=$!
    fi
    control_starting=0
    if (( control_signal )); then exit "$control_signal"; fi
    if [[ -z "$control_worker" ]]; then
        probe_error='cannot create a temporary directory for the Lua probe'
        return 1
    fi
    wait "$control_worker" || rc=$?
    control_worker=''
    # A successful transport may emit SSH notices on stderr; don't parse those as Lua output.
    if (( rc == 0 )); then raw="$(<"$control_scratch/stdout")"
    else raw="$(<"$control_scratch/stderr")"
    fi
    control_remove_scratch

    record='^map=([a-zA-Z0-9_][a-zA-Z0-9_-]*) gamemode=([a-zA-Z0-9_][a-zA-Z0-9_-]*) phase=[a-zA-Z0-9_]+ match_mode=[a-zA-Z0-9_]+ players=[0-9]+ bots=[0-9]+ local_player=(yes|no|na)$'
    if (( rc == 0 )); then
        if [[ "$raw" =~ $record ]]; then
            probe_record="$raw"
            probe_map="${BASH_REMATCH[1]}"
            probe_mode="${BASH_REMATCH[2]}"
            probe_local_player="${BASH_REMATCH[3]}"
            return 0
        fi
        probe_error='unexpected Lua state response'
    else
        probe_error="${raw:-lua-eval failed (exit $rc)}"
    fi
    return 1
}
