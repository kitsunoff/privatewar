#!/usr/bin/env bash
# Layered read-only checks; do not deploy, restart or correct remote settings.
# shellcheck source=scripts/deck/control-common.sh
source "$(dirname "${BASH_SOURCE[0]}")/control-common.sh"
if (( $# != 0 )); then echo 'usage: doctor.sh' >&2; exit 2; fi
control_probe_budget
control_lock
printf '[doctor] configuration: OK (Deck target set)\n'

if ! deck_run ':'; then
    echo '[doctor] connectivity: failed (check DECK_HOST, DECK_USER and the SSH key)' >&2
    exit 1
fi
printf '[doctor] connectivity: OK\n'
if deck_run "pgrep --full '$GAME_PROCESS_PATTERN' >/dev/null"; then
    printf '[doctor] game process: OK\n'
else
    rc=$?
    if (( rc == 1 )); then
        echo '[doctor] game process: not running' >&2
    else
        printf '[doctor] game process: check failed (exit %s)\n' "$rc" >&2
    fi
    exit 1
fi
failed=0
for realm in server client; do
    if control_probe "$realm" "$probe_timeout"; then
        printf '[doctor] %s bridge: OK (%s)\n' "$realm" "$probe_record"
    else
        printf '[doctor] %s bridge: failed: %s\n' "$realm" "$probe_error" >&2
        failed=1
    fi
done
exit "$failed"
