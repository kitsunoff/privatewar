#!/usr/bin/env bash
# Explicit map switch under the same shared lock as the follow-up readiness check.
# shellcheck source=scripts/deck/control-common.sh
source "$(dirname "${BASH_SOURCE[0]}")/control-common.sh"
usage() {
    echo 'usage: map.sh MAP [GAMEMODE] [--timeout SECONDS]' >&2
    exit 2
}
(( $# >= 1 )) && control_id "$1" || usage
target_map="$1" target_mode='' wait_s="${PW_DECK_READY_TIMEOUT:-240}"
shift
if (( $# > 0 )) && [[ "$1" != --timeout ]]; then
    control_id "$1" || usage
    target_mode="$1"
    shift
fi
if (( $# > 0 )); then
    [[ $# == 2 && "$1" == --timeout ]] || usage
    wait_s="$2"
fi
control_ready_budget "$wait_s"
control_lock
if ! control_probe server "$probe_timeout"; then
    printf '[map] no command queued: server state unavailable: %s\n' "$probe_error" >&2
    exit 1
fi

# Preserve the current gamemode unless the caller explicitly requested a different one.
target_mode="${target_mode:-$probe_mode}"
if [[ "$target_mode" != "$probe_mode" ]]; then
    command=("gamemode $target_mode" "map $target_map")
elif [[ "$target_map" != "$probe_map" ]]; then
    command=("changelevel $target_map")
else
    printf '[map] already on %s (%s); not reloading\n' "$target_map" "$target_mode"
    command=()
fi
if (( ${#command[@]} )); then
    timeout --kill-after=2 "$probe_timeout" bash "$CONTROL_HERE/cmd.sh" "${command[@]}" || {
        rc=$?
        printf '[map] command queue failed (exit %s); inspect state before retrying\n' "$rc" >&2
        exit "$rc"
    }
fi
bash "$CONTROL_HERE/ready.sh" --map "$target_map" --mode "$target_mode" --timeout "$wait_s"
