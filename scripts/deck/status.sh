#!/usr/bin/env bash
# Read current gameplay state; report partial results when only one realm answers.
# shellcheck source=scripts/deck/control-common.sh
source "$(dirname "${BASH_SOURCE[0]}")/control-common.sh"
if (( $# != 0 )); then echo 'usage: status.sh' >&2; exit 2; fi
control_probe_budget
control_lock
answered=0
for realm in server client; do
    if control_probe "$realm" "$probe_timeout"; then
        printf '[status] %s %s\n' "$realm" "$probe_record"
        answered=1
    else
        printf '[status] %s unavailable: %s\n' "$realm" "$probe_error" >&2
    fi
done
(( answered ))
