#!/usr/bin/env bash
# Wait for a fresh server + listen-host client state on the same map and gamemode.
# The readiness timeout starts after acquiring the shared Deck lock.
# shellcheck source=scripts/deck/control-common.sh
source "$(dirname "${BASH_SOURCE[0]}")/control-common.sh"
usage() {
    echo 'usage: ready.sh [--map MAP] [--mode GAMEMODE] [--timeout SECONDS]' >&2
    exit 2
}
expected_map='' expected_mode='' wait_s="${PW_DECK_READY_TIMEOUT:-240}" timeout_arg=''
while (( $# > 0 )); do
    (( $# >= 2 )) || usage
    case "$1" in
        --map) [[ -z "$expected_map" ]] && control_id "$2" || usage; expected_map="$2" ;;
        --mode) [[ -z "$expected_mode" ]] && control_id "$2" || usage; expected_mode="$2" ;;
        --timeout) [[ -z "$timeout_arg" ]] || usage; timeout_arg=1; wait_s="$2" ;;
        *) usage ;;
    esac
    shift 2
done
control_ready_budget "$wait_s"
control_lock

deadline=$(( SECONDS + wait_s ))
last='no bridge replies yet'
probe_in_time() {
    local left=$(( deadline - SECONDS ))
    (( left > 0 )) || return 1
    (( left <= probe_timeout )) || left="$probe_timeout"
    if control_probe "$1" "$left"; then return 0; fi
    last="$1 bridge unavailable: $probe_error"
    return 1
}

while (( SECONDS < deadline )); do
    if probe_in_time server; then
        server_map="$probe_map" server_mode="$probe_mode"
        last="server replied: $probe_record"
        if [[ "$server_map" == "${expected_map:-$server_map}" && "$server_mode" == "${expected_mode:-$server_mode}" ]]; then
            last="server replied on $server_map ($server_mode); no host-client reply yet"
            if probe_in_time client; then
                if [[ "$probe_local_player" == yes && "$probe_map" == "$server_map" && "$probe_mode" == "$server_mode" ]]; then
                    printf '[ready] map=%s gamemode=%s; server and listen-host client responded\n' "$server_map" "$server_mode"
                    exit 0
                fi
                last="client replied: $probe_record; server map=$server_map gamemode=$server_mode"
            fi
        fi
    fi
    if (( SECONDS < deadline )); then sleep 1; fi
done
printf '[ready] timed out after %ss (expected map=%s gamemode=%s): %s\n' \
    "$wait_s" "${expected_map:-any}" "${expected_mode:-any}" "$last" >&2
exit 124
