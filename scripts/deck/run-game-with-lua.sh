#!/usr/bin/env bash
# Run one Lua file in a fresh Garry's Mod session on a confirmed-free Deck with the dev bridge already deployed.
# Usage: nix develop --command bash scripts/deck/run-game-with-lua.sh SOURCE [server|client]
# PW_MAP: target map (default gm_construct); PW_GAME_LUA_BOOT_MAP: warm-up override (default gm_construct).
# PW_GAME_LUA_READY_TIMEOUT: shared readiness budget after launch, 1..3600 seconds (default 120).
# PW_GAME_LUA_SECONDS: post-eval timer or marker deadline, integer 0..3600 seconds (default 5).
# PW_GAME_LUA_MARKER: optional nonempty literal substring of a fresh console line (not a bridge echo).
# PW_GAME_LUA_OUTPUT: optional new local file. The default is a unique, private temporary file.
# Only synchronous eval stdout appears on stdout and in that file. The separately reported, filtered
# OUTPUT.console includes post-readiness console data or, on readiness failure, a verified fresh startup slice.
# It is capped at 1 MiB; readiness capture is best-effort and never changes the original status.
# OUTPUT.meta records outcome, exit status, readiness failure stage and UTC timestamps. Paths are on stderr.
# A missing readiness/marker deadline exits 124.
set -o errexit -o nounset -o pipefail
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
notice() { printf '[game-lua] %s\n' "$*" >&2; }
usage_error() { notice "$*"; exit 2; }

(( $# == 1 || $# == 2 )) || usage_error 'usage: run-game-with-lua.sh SOURCE [server|client]'
source_file="$1"
realm="${2-server}"
[[ "$realm" == server || "$realm" == client ]] || usage_error 'realm must be server or client'
map="${PW_MAP:-gm_construct}"
# Warm up on a stock map by default so Workshop resources mount before changelevel.
boot_map="${PW_GAME_LUA_BOOT_MAP:-gm_construct}"
[[ "$boot_map" =~ ^[a-zA-Z0-9_][a-zA-Z0-9_-]*$ ]] || usage_error 'invalid PW_GAME_LUA_BOOT_MAP name'
mode="${PW_GAMEMODE:-privatewar}"
[[ "$map" =~ ^[a-zA-Z0-9_][a-zA-Z0-9_-]*$ && "$mode" =~ ^[a-zA-Z0-9_][a-zA-Z0-9_-]*$ ]] || usage_error 'invalid PW_MAP or PW_GAMEMODE name'
[[ -f "$source_file" && -r "$source_file" ]] || usage_error "not a readable Lua file: $source_file"
# Keep validation in sync with the eval helper; reject known usage errors before any device action.
[[ "$(wc --bytes <"$source_file")" -le 65536 ]] || usage_error 'Lua source exceeds 65536 bytes'
eval_seconds="${PW_LUA_EVAL_TIMEOUT:-15}"
[[ "$eval_seconds" =~ ^[1-9][0-9]{0,3}$ && "$eval_seconds" -le 3600 ]] || usage_error 'PW_LUA_EVAL_TIMEOUT must be 1..3600 seconds'
ready_seconds="${PW_GAME_LUA_READY_TIMEOUT:-120}"
post_seconds="${PW_GAME_LUA_SECONDS:-5}"
marker="${PW_GAME_LUA_MARKER:-}"
[[ "$ready_seconds" =~ ^[1-9][0-9]{0,3}$ && "$ready_seconds" -le 3600 ]] || usage_error 'PW_GAME_LUA_READY_TIMEOUT must be 1..3600 seconds'
[[ "$post_seconds" =~ ^(0|[1-9][0-9]{0,3})$ && "$post_seconds" -le 3600 ]] || usage_error 'PW_GAME_LUA_SECONDS must be 0..3600 seconds'
[[ "$marker" != *$'\n'* && "$marker" != *$'\r'* ]] || usage_error 'PW_GAME_LUA_MARKER must fit on one console line'

# shellcheck source=scripts/deck/common.sh
source "$here/common.sh"
[[ "${PW_DECK_LOCK:-1}" != 0 ]] || usage_error 'this command requires the Deck lock'
umask 077
reserve() {
    # Stage on the destination filesystem, then create the final name atomically without opening
    # an existing file, symlink or FIFO, even if it appeared after the preflight check.
    local candidate="$1" fd="$2" staged rc=0
    staged="$(mktemp -- "$(dirname -- "$candidate")/.pw-game-lua.XXXXXXXXXX")" || return
    case "$fd" in
        3) exec 3>>"$staged" || rc=$? ;;
        4) exec 4>>"$staged" || rc=$? ;;
        5) exec 5>>"$staged" || rc=$? ;;
    esac
    if ((rc == 0)); then ln --no-target-directory -- "$staged" "$candidate" || rc=$?; fi
    rm --force -- "$staged"
    return "$rc"
}
output="${PW_GAME_LUA_OUTPUT:-}"
if [[ -z "$output" ]]; then
    output="$(mktemp -- "${TMPDIR:-/tmp}/pw-game-lua.XXXXXXXXXX")"
    exec 3>>"$output"
else
    for path in "$output" "$output.meta" "$output.console"; do
        [[ ! -e "$path" && ! -L "$path" ]] || usage_error "output already exists: $path"
    done
    reserve "$output" 3 || usage_error "cannot create new output: $output"
fi
console="$output.console"
reserve "$output.meta" 4 && reserve "$console" 5 || usage_error 'cannot create new output companions'
notice "eval stdout: $output"
notice "console transcript: $console"
completion=timer
[[ -z "$marker" ]] || completion=marker
utc_now() { date --utc '+%Y-%m-%dT%H:%M:%SZ'; }
printf 'schema\t1\nrealm\t%s\nmap\t%s\nmode\t%s\ncompletion\t%s\nstarted_utc\t%s\n' \
    "$realm" "$map" "$mode" "$completion" "$(utc_now)" >&4

# The lock helper sets its cleanup trap only on success; write failed-lock metadata first.
finish_metadata() {
    printf 'outcome\t%s\nexit_status\t%s\nfinished_utc\t%s\n' "$1" "$2" "$(utc_now)" >&4
}
trap 'finish_metadata preflight-error "$?"' EXIT
# The same locked common helpers are used in all children. A local deadline prevents a stuck transport
# from blocking readiness, console polling or cleanup indefinitely.
deck_call() {
    local budget="$1" command="$2"
    timeout --kill-after=1 "$budget" bash -c 'source "$1"; deck_run "$2"' -- "$here/common.sh" "$command"
}

scratch=''
launch_attempted=0
owned=''
worker_pid=''
tee_pid=''
timer_pid=''
signal_rc=0
outcome=preflight-error
# Record first, then act at safe boundaries. In particular, wait for the Steam forwarding helper to
# settle before cleanup checks for a process that may still be starting.
on_signal() { if ((signal_rc == 0)); then signal_rc="$1"; fi; }
check_signal() { if ((signal_rc != 0)); then exit "$signal_rc"; fi; }

# The full command line of the actual game must contain our unique launch argument. Never use a broad
# pkill. Verify that /proc start time, state and the token still identify that same game before TERM.
owned_command() {
    local action="$1" expected="${2:-}" budget="$3"
    local params
    printf -v params 'action=%q\nexpected=%q\ntag=%q\npattern=%q\n' "$action" "$expected" "$launch_tag" "$GAME_PROCESS_PATTERN"
    if [[ "$action" == capture ]]; then
        printf -v params '%spath=%s\nstart=%q\nlength=%q\nfingerprint=%q\n' "$params" "$remote_log" \
            "$log_bytes" "$((log_limit - log_bytes + 1))" "$startup_inode"
    fi
    deck_call "$budget" "$params$(cat <<'REMOTE'
set -o nounset
identity() {
    local pid="$1" stat argv
    local -a fields
    IFS= read -r stat <"/proc/$pid/stat" || return 1
    read -r -a fields <<<"${stat##*) }"
    [[ ${fields[0]:-Z} != Z && ${fields[19]:-} =~ ^[0-9]+$ ]] || return 1
    while IFS= read -r -d '' argv; do
        if [[ "$argv" == "$tag" ]]; then
            printf '%s %s\n' "$pid" "${fields[19]}"
            return 0
        fi
    done <"/proc/$pid/cmdline"
    return 1
}
if [[ -n "$expected" ]]; then
    pid="${expected%% *}"
    [[ "$pid" =~ ^[0-9]+$ ]] || exit 2
    actual="$(identity "$pid" 2>/dev/null)" || exit 1
    [[ "$actual" == "$expected" ]] || exit 1
    if [[ "$action" == capture ]]; then
        [[ -f "$path" && ! -L "$path" ]] || exit 1
        exec 9<"$path"
        # GNU stat on stdin uses fstat; macOS /dev/fd can report a different device ID.
        read -r inode size < <(stat --format='%d:%i %s' - <&9) || exit 1
        [[ -z "$fingerprint" || "$inode" == "$fingerprint" ]] || exit 1
        ((size >= start)) || exit 1
        [[ "$(identity "$pid" 2>/dev/null)" == "$expected" ]] || exit 1
        dd iflag=skip_bytes,count_bytes skip="$start" count="$length" status=none <&9
        exit "$?"
    fi
    if [[ "$action" == stop ]]; then kill -s TERM -- "$pid" || exit 2; fi
    printf '%s\n' "$actual"
    exit 0
fi
rc=0
pids="$(pgrep --full -- "$pattern")" || rc=$?
((rc == 0 || rc == 1)) || exit 2
matches=()
for pid in $pids; do
    [[ "$pid" =~ ^[0-9]+$ ]] || exit 2
    if match="$(identity "$pid" 2>/dev/null)"; then matches+=("$match"); fi
done
case "${#matches[@]}" in
    0) exit 1 ;;
    1) printf '%s\n' "${matches[0]}" ;;
    *) exit 2 ;;
esac
REMOTE
)"
}

stop_owned() {
    local deadline rc=0
    if [[ -z "$owned" ]]; then
        # A cancelled/failed Steam command can still have forwarded the launch. Give it a short
        # bounded chance to appear; an unrelated game appearing here is never ours to terminate.
        deadline=$((SECONDS + 10))
        until owned="$(owned_command find '' 3)"; do
            rc=$?
            if ((rc != 1 || SECONDS >= deadline)); then
                notice 'could not confirm ownership of a launched game; no stop signal sent'
                if ((rc == 1)); then return 0; fi
                return "$rc"
            fi
            sleep 0.2
        done
    fi
    rc=0
    owned_command stop "$owned" 5 >/dev/null || rc=$?
    if ((rc == 1)); then return 0; fi # already gone or PID reused
    if ((rc != 0)); then notice 'could not stop the owned Garry’s Mod process'; return "$rc"; fi
    deadline=$((SECONDS + 10))
    while :; do
        rc=0
        owned_command find "$owned" 3 >/dev/null || rc=$?
        if ((rc == 1)); then return 0; fi
        if ((rc != 0)); then notice 'could not verify that the owned Garry’s Mod process exited'; return "$rc"; fi
        if ((SECONDS >= deadline)); then notice 'owned Garry’s Mod process did not exit after TERM'; return 1; fi
        sleep 0.2
    done
}

cleanup() {
    local rc="$?" stop_rc=0
    trap '' INT TERM HUP
    if [[ -n "$worker_pid" ]]; then kill -s TERM "$worker_pid" 2>/dev/null || true; wait "$worker_pid" || true; fi
    if [[ -n "$tee_pid" ]]; then kill -s TERM "$tee_pid" 2>/dev/null || true; wait "$tee_pid" || true; fi
    if [[ -n "$timer_pid" ]]; then kill -s TERM "$timer_pid" 2>/dev/null || true; wait "$timer_pid" 2>/dev/null || true; fi
    if ((launch_attempted)); then stop_owned || stop_rc=$?; fi
    if [[ -n "$scratch" ]]; then rm --recursive --force -- "$scratch" || notice 'could not remove local scratch directory'; fi
    if ((signal_rc != 0)); then
        rc="$signal_rc"
        outcome=interrupted
    elif ((rc == 0 && stop_rc != 0)); then
        rc="$stop_rc"
        outcome=cleanup-error
    fi
    if ! finish_metadata "$outcome" "$rc"; then
        notice 'could not finish local run metadata'
        if ((rc == 0)); then rc=1; fi
    fi
    if [[ -n "${_DECK_LOCK_OWNED:-}" ]]; then deck_lock_release; fi
    exit "$rc"
}
deck_lock
trap cleanup EXIT
trap 'on_signal 130' INT
trap 'on_signal 143' TERM
trap 'on_signal 129' HUP

status=0
deck_call 10 "pgrep --full '$GAME_PROCESS_PATTERN' >/dev/null" || status=$?
check_signal
case "$status" in
    0) outcome=already-running; notice 'Garry’s Mod is already running; leaving it untouched'; exit 1 ;;
    1) ;;
    *) notice 'could not determine whether Garry’s Mod is running'; exit "$status" ;;
esac
scratch="$(mktemp --directory -- "${TMPDIR:-/tmp}/pw-game-lua-work.XXXXXXXXXX")"
launch_tag="-pw_game_lua_${scratch##*.}"
status=0
detected="$(timeout --kill-after=1 10 bash "$here/detect.sh")" || status=$?
check_signal
if ((status != 0)); then notice 'could not detect the game installation'; exit "$status"; fi
if [[ "$detected" != native\ /* && "$detected" != proton\ /* ]] || [[ "$detected" == *$'\n'* ]]; then
    notice 'unexpected game installation detection output'; exit 1
fi
printf -v remote_log '%q' "${detected#* }/console.log"

test_cursor=0
mark_test_boundary() {
    [[ "${PW_GAME_LUA_WAIT_TESTS:-0}" == 1 ]] || return 0
    test_cursor="$(deck_call 10 "if [[ -f $remote_log ]]; then wc --bytes < $remote_log; else printf '0\\n'; fi")" || return
    [[ "$test_cursor" =~ ^[0-9]+$ ]]
}
startup_inode='' startup_bytes=0 startup_line=1
if [[ "${PW_GAME_KEEP_LOGS:-0}" == 1 ]]; then
    # A retained run starts at the known EOF of the same file, never at a previous run's beginning.
    if boundary="$(deck_call 10 "if [[ ! -e $remote_log && ! -L $remote_log ]]; then printf '%s\\n' '- 0 1';
        elif [[ -f $remote_log && ! -L $remote_log ]]; then
            stat --format='%d:%i %s' -- $remote_log && tail --bytes=1 -- $remote_log | wc --lines; else exit 1; fi")" \
        && [[ "$boundary" =~ ^(-|[0-9]+:[0-9]+)\ (0|[1-9][0-9]*)[[:space:]]([01])$ ]]; then
        startup_inode="${BASH_REMATCH[1]}" startup_bytes="${BASH_REMATCH[2]}" startup_line="${BASH_REMATCH[3]}"
        if [[ "$startup_inode" == - ]]; then startup_inode=''; fi
        if ((startup_bytes == 0)); then startup_line=1; fi
        test_cursor="$startup_bytes"
    elif [[ "${PW_GAME_LUA_WAIT_TESTS:-0}" == 1 ]]; then exit 1
    else startup_bytes=''; fi
fi
check_signal
launch_attempted=1
outcome=launch-error
PW_MAP="$boot_map" PW_GAMEMODE="$mode" PW_EXTRA_ARGS="${PW_EXTRA_ARGS:+$PW_EXTRA_ARGS }$launch_tag" \
    timeout --kill-after=2 45 bash "$here/run.sh" >&2 || status=$?
check_signal
if ((status != 0)); then notice 'Steam launch request failed'; exit "$status"; fi

wait_worker() {
    local rc=0
    worker_pid="$1"
    if ((signal_rc == 0)); then wait "$worker_pid" || rc=$?; fi
    if ((signal_rc != 0)); then
        trap '' INT TERM HUP # a second signal must not interrupt the child's cancellation/cleanup
        kill -s TERM "$worker_pid" 2>/dev/null || true
        wait "$worker_pid" || true
        rc="$signal_rc"
    fi
    worker_pid=''
    return "$rc"
}

# Read the dev gate after startup, without suppressing or interrupting its native test suite.
await_tests() {
    [[ "${PW_GAME_LUA_WAIT_TESTS:-0}" == 1 ]] || return 0
    local deadline="$1" stage="$2" budget status
    readiness_stage="$stage-restore-marker"
    while :; do
        check_signal
        budget=$((deadline - SECONDS))
        ((budget > 0)) || return 124
        ((budget > 5)) && budget=5
        status=0
        deck_call "$budget" "tail --bytes=+$((test_cursor+1)) -- $remote_log | LC_ALL=C tr --delete '\\000' | grep --extended-regexp '^\\[PW\\] testgate: run finished, restored 5 match ConVars[[:space:]]*$' >/dev/null" || status=$?
        if ((status == 0)); then break; fi
        ((status == 1)) || return "$status"
        sleep 1
    done
    readiness_stage="$stage-test-idle"
    notice 'fresh native test suite finished and restored five match ConVars'
    cat >"$scratch/test-idle.lua" <<'LUA'
local hooks = hook.GetTable()
local function gated(event) return (hooks[event] or {}).PW_TestGate ~= nil end
if PW._DevTestGate and PW._BotsManager and not PW._BotsManager.paused
    and not timer.Exists('PW_TestGate_Timeout') and not gated('PlayerInitialSpawn')
    and not gated('StartCommand') and not gated('GLuaTest_Finished')
    and not file.Exists('privatewar_dev/convars_backup.json', 'DATA') then print('PW_TEST_IDLE') end
LUA
    while ((SECONDS < deadline)); do
        check_signal
        budget=$((deadline - SECONDS))
        ((budget > 10)) && budget=10
        ((budget > 0)) || return 124
        PW_LUA_EVAL_TIMEOUT="$budget" bash "$here/lua-eval.sh" "$scratch/test-idle.lua" server >"$scratch/test-status" &
        wait_worker "$!" || return
        if grep --quiet --line-regexp PW_TEST_IDLE "$scratch/test-status"; then notice 'native test gate idle'; return 0; fi
        sleep 2
    done
    return 124
}

await_ready() {
    local deadline=$((SECONDS + ready_seconds)) budget rc
    readiness_stage=process
    while ((SECONDS < deadline)); do
        check_signal
        budget=$((deadline - SECONDS))
        if ((budget < 1)); then break; fi
        if ((budget > 5)); then budget=5; fi
        rc=0
        owned="$(owned_command find '' "$budget")" || rc=$?
        case "$rc" in
            0) break ;;
            1) sleep 0.2 ;;
            124) break ;;
            *) notice 'could not identify the freshly launched Garry’s Mod process'; return "$rc" ;;
        esac
    done
    check_signal
    budget=$((deadline - SECONDS))
    if [[ -z "$owned" ]] || ((budget < 1)); then
        notice "could not identify an owned Garry’s Mod process within ${ready_seconds}s"
        return 124
    fi
    # ready.sh owns the temporary idempotent bridge probes for both realms. It never sees the
    # caller's Lua file. Waiting on the child lets this wrapper forward cancellation on either side.
    readiness_stage=boot-ready
    bash "$here/ready.sh" --map "$boot_map" --mode "$mode" --timeout "$budget" >&2 &
    wait_worker "$!" || return
    await_tests "$deadline" boot || return
    [[ "$boot_map" != "$map" ]] || return 0

    readiness_stage=target-ready
    # Do not send a map command into a replacement session if the warm-up game exited.
    owned_command find "$owned" 5 >/dev/null || {
        notice 'the launched game exited or could not be identified after warm-up'
        return 1
    }
    check_signal
    mark_test_boundary || return 1
    check_signal
    budget=$((deadline - SECONDS))
    ((budget > 0)) || return 124
    notice "switching from $boot_map to $map"
    # Bound the entire map operation, including the initial probe and command submission.
    timeout --kill-after=8 "$budget" bash "$here/map.sh" "$map" "$mode" --timeout "$budget" >&2 &
    wait_worker "$!" || {
        rc=$?
        if ((rc == 137)); then return 124; fi
        return "$rc"
    }
    await_tests "$deadline" target
}
collect_console() {
    local line rc=0 overflow=0 LC_ALL=C count=$((log_limit - log_bytes)) startup="${2:-0}"
    if ((startup)); then
        owned_command capture "$owned" "$1" >"$scratch/log" || rc=$?
    else
        deck_call "$1" "if [[ -f $remote_log ]]; then dd if=$remote_log iflag=skip_bytes,count_bytes skip=$log_bytes count=$((count + 1)) status=none; fi" \
            >"$scratch/log" || rc=$?
    fi
    if ((rc != 0)); then notice 'could not read the fresh console transcript'; return "$rc"; fi
    if (( $(wc --bytes <"$scratch/log") > count )); then overflow=1; fi
    # Bash read discards NULs. Normalize them to a single byte so the byte cursor stays exact.
    head --bytes="$count" -- "$scratch/log" | LC_ALL=C tr '\000' '\001' >"$scratch/text" || return 1
    while IFS= read -r line; do
        log_bytes=$((log_bytes + ${#line} + 1))
        if ((startup && !startup_line)); then startup_line=1; continue; fi
        case "$line" in
            *'[PW] devbridge:'*|*'> pw_dev_lua_cl '*|*'> lua_run '*|*'> lua_run_cl '*) continue ;;
        esac
        printf '%s\n' "$line" >&5 || return 1
        if (( !startup )) && [[ -n "$marker" && "$line" == *"$marker"* ]]; then marker_seen=1; fi
    done <"$scratch/text"
    if ((overflow)); then notice 'fresh console exceeded 1 MiB; transcript truncated and marker is not conclusive'; return 1; fi
}

outcome=ready-error
status=0
await_ready || status=$?
check_signal
if ((status == 124)); then
    outcome=ready-timeout
    notice 'check the game console and whether the dev bridge is already deployed'
fi
if ((status != 0)); then
    printf 'readiness_stage\t%s\n' "$readiness_stage" >&4 || true
    if [[ -n "$owned" && -n "$startup_bytes" ]]; then
        log_bytes="$startup_bytes" log_limit=$((startup_bytes + 1048576))
        collect_console 3 1 || notice 'startup console capture unavailable or incomplete'
    else
        notice 'startup console capture skipped: no verified process or log boundary'
    fi
    check_signal
    exit "$status"
fi
# Recheck the tagged process after the probes in case the game exited during readiness.
owned_command find "$owned" 5 >/dev/null || { notice 'the launched game exited or could not be identified after readiness'; exit 1; }
check_signal

# Use the byte position before submitting user Lua, so immediate console prints are included, but
# nothing before the evaluation can satisfy the marker. Consume only complete lines in each poll.
outcome=console-error
log_bytes="$(deck_call 10 "if [[ -f $remote_log ]]; then wc --bytes < $remote_log; else printf '0\\n'; fi")"
[[ "$log_bytes" =~ ^(0|[1-9][0-9]*)$ ]] || { notice 'invalid console byte offset'; exit 1; }
check_signal
log_limit=$((log_bytes + 1048576))
marker_seen=0
# Stream exact eval stdout to both destinations without putting it through a shell variable. The eval
# child owns its usual cleanup; we wait for it (and drain the writer) before stopping the fresh game.
outcome=output-error
mkfifo -- "$scratch/stdout"
# Keep the FIFO open while the reader starts. This prevents an early cancellation (before the
# eval opens its writer) from stranding tee forever on its initial FIFO open.
exec 7<>"$scratch/stdout"
(
    exec 8<"$scratch/stdout" 7>&-
    : >"$scratch/writer-ready"
    exec tee --output-error=warn --append /dev/fd/3 <&8 8<&-
) &
tee_pid=$!
writer_deadline=$((SECONDS + 3))
until [[ -f "$scratch/writer-ready" ]]; do
    check_signal
    if ((SECONDS >= writer_deadline)); then notice 'could not start the local stdout writer'; exit 1; fi
    sleep 0.02
done
check_signal
outcome=eval-error
bash "$here/lua-eval.sh" "$source_file" "$realm" >&7 7>&- &
worker_pid=$!
exec 7>&-
status=0
wait_worker "$worker_pid" || status=$?
if ((status == 124)); then outcome=eval-timeout; fi
tee_status=0
wait "$tee_pid" || tee_status=$?
if ((signal_rc == 0)); then tee_pid=''; fi
if ((status == 0 && tee_status != 0)); then
    outcome=output-error
    status="$tee_status"
    notice 'eval stdout could not be fully copied'
fi
if ((status != 0 || signal_rc != 0)); then
    collect_console 3 || true
    check_signal
    exit "$status"
fi

# Sample once even at a zero-second deadline. Check after a full timer interval for async messages.
outcome=console-error
if ((post_seconds > 0)); then
    sleep "$post_seconds" &
    timer_pid=$!
fi
while :; do
    check_signal
    expired=0
    if [[ -z "$timer_pid" ]] || ! kill -0 "$timer_pid" 2>/dev/null; then expired=1; timer_pid=''; fi
    collect_console 3
    check_signal
    if ((marker_seen)); then break; fi
    if ((expired)); then
        if [[ -n "$marker" ]]; then
            outcome=marker-timeout
            notice "console marker not found within ${post_seconds}s"
            exit 124
        fi
        break
    fi
    sleep 0.2
done
outcome=completed
