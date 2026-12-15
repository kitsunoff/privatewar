#!/usr/bin/env bash
# Local lifecycle/streaming fixture: the real lock, but a simulated remote Linux process table and no SSH.
set -o errexit -o nounset -o pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
scratch="$(mktemp --directory)"
export MOCK_DIR="$scratch" GAME_PROCESS_PATTERN='^fake hl2_linux '
export PW_DECK_LOCK=1 PW_DECK_LOCK_PATH="$scratch/lock" PW_DECK_LOCK_TIMEOUT=0
unset PW_DECK_LOCK_TOKEN PW_MAP PW_GAMEMODE PW_LUA_EVAL_TIMEOUT
export TMPDIR="$scratch"
trap 'rm --recursive --force -- "$scratch"' EXIT

# Exercise the real launcher's opt-in preservation of both pre-existing console logs.
mkdir --parents "$scratch/launcher"
cp -- "$here/run.sh" "$scratch/launcher/"
cat >"$scratch/launcher/common.sh" <<'SH'
set -o errexit -o nounset -o pipefail
deck_lock() { :; }
deck_gmod_dir() { printf '%s\n' "$MOCK_DIR/launcher"; }
deck_run() {
    case "$1" in
        pgrep*) return 1 ;;
        DISPLAY=*) return 0 ;;
        *) bash -s <<<"$1" ;;
    esac
}
SH
printf 'current' >"$scratch/launcher/console.log"
printf 'previous' >"$scratch/launcher/console.log.prev"
PW_GAME_KEEP_LOGS=1 bash "$scratch/launcher/run.sh"
[[ -e "$scratch/launcher/console.log" && "$(<"$scratch/launcher/console.log")" == current && "$(<"$scratch/launcher/console.log.prev")" == previous ]] || { echo 'launcher rotated protected logs' >&2; exit 1; }

cp -- "$here/lock.sh" "$scratch/"
cat >"$scratch/common.sh" <<'SH'
set -o errexit -o nounset -o pipefail
source "$MOCK_DIR/lock.sh"
deck_run() (
    [[ -L "$PW_DECK_LOCK_PATH" && "$(readlink "$PW_DECK_LOCK_PATH")" == *"|$PW_DECK_LOCK_TOKEN|"* ]]
    [[ "${MOCK_CASE:-}" != ssh-failure ]] || return 255
    pgrep() {
        [[ "$1" == --full && "${*: -1}" == "$GAME_PROCESS_PATTERN" ]] || return 2
        [[ -r "$MOCK_DIR/proc/4242/stat" ]] || return 1
        printf '4242\n'
    }
    kill() {
        [[ "$*" == '-s TERM -- 4242' ]] || return 2
        if [[ "$MOCK_CASE" == stop-failure ]]; then return 2; fi
        tr '\000' '\012' <"$MOCK_DIR/proc/4242/cmdline" | tail --lines=1 >>"$MOCK_DIR/stopped"
        rm --force -- "$MOCK_DIR/proc/4242/stat" "$MOCK_DIR/proc/4242/cmdline"
    }
    export -f pgrep kill
    snippet="$*"
    bash -s <<<"${snippet//\/proc\//"$MOCK_DIR/proc/"}"
)
SH
cat >"$scratch/detect.sh" <<'SH'
source "$MOCK_DIR/common.sh"
deck_run "printf '%s\\n' 'native ${MOCK_DIR}/game dir'"
SH
cat >"$scratch/run.sh" <<'SH'
source "$MOCK_DIR/common.sh"
deck_lock
[[ "$#" == 0 ]]
[[ "$PW_MAP" == gm_construct && "$PW_GAMEMODE" == privatewar ]]
[[ "${PW_EXTRA_ARGS:-}" == '-existing '"-pw_game_lua_"* ]]
printf '%s\n' launch >>"$MOCK_DIR/calls"
log="$MOCK_DIR/game dir/console.log"
if [[ "${PW_GAME_KEEP_LOGS:-0}" != 1 && -f "$log" ]]; then mv -- "$log" "$log.prev"; fi
if [[ "$MOCK_CASE" == late-launch ]]; then
    touch -- "$MOCK_DIR/launch-in-progress"
    sleep 1
fi
bash "$MOCK_DIR/game.sh" "${PW_EXTRA_ARGS##* }" 1000
if [[ "$MOCK_CASE" == late-launch ]]; then exit 17; fi
printf '%s\n' '[PW] testgate: host Mock loaded' >>"$log"
SH
cat >"$scratch/game.sh" <<'SH'
set -o errexit -o nounset
printf 'fake hl2_linux\000%s\000' "$1" >"$MOCK_DIR/proc/4242/cmdline"
# Linux /proc stat: state, 18 intervening fields, field 22 (process start time), etc.
printf '4242 (fake game) S 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 %s 0\n' "$2" >"$MOCK_DIR/proc/4242/stat"
SH
cat >"$scratch/ready.sh" <<'SH'
source "$MOCK_DIR/common.sh"
deck_lock
[[ "$1 $2 $3 $4 $5" == '--map gm_construct --mode privatewar --timeout' && "$6" -gt 0 ]]
printf '%s\n' ready >>"$MOCK_DIR/calls"
if [[ "${PW_GAME_LUA_WAIT_TESTS:-0}" == 1 ]]; then printf '%s\n' '[PW] testgate: run finished, restored 5 match ConVars' >>"$MOCK_DIR/game dir/console.log"; fi
case "$MOCK_CASE" in
    probe-failure|probe-replaced-log|probe-overflow)
        log="$MOCK_DIR/game dir/console.log"
        if [[ "$MOCK_CASE" == probe-replaced-log ]]; then
            mv -- "$log" "$log.replaced"
            printf '%0200d\n' 0 >"$log"
        fi
        printf '%s\n' 'fresh readiness row' >>"$log"
        if [[ "$MOCK_CASE" == probe-overflow ]]; then
            head --bytes=1048577 /dev/zero | tr '\000' x >>"$log"
        fi
        printf 'bridge unready\n' >&2
        exit 124 ;;
esac
SH
cat >"$scratch/map.sh" <<'SH'
source "$MOCK_DIR/common.sh"
deck_lock
[[ "$#" == 4 && "$1 $2 $3" == 'gm_workshop_test privatewar --timeout' && "$4" -gt 0 ]]
[[ "$(<"$MOCK_DIR/calls")" == $'launch\nready' ]]
printf '%s\n' 'map:gm_workshop_test' >>"$MOCK_DIR/calls"
if [[ "$MOCK_CASE" == target-timeout ]]; then exit 124; fi
printf '%s\n' 'ready:gm_workshop_test' >>"$MOCK_DIR/calls"
SH
cat >"$scratch/lua-eval.sh" <<'SH'
source "$MOCK_DIR/common.sh"
deck_lock
if [[ "$1" == */test-idle.lua ]]; then
    [[ "$2" == server ]]
    printf 'idle\n' >>"$MOCK_DIR/calls"
    printf 'PW_TEST_IDLE\n'
    exit 0
fi
[[ "$1" == "$MOCK_DIR/input.lua" ]]
printf '%s\n' "eval:$2" >>"$MOCK_DIR/calls"
log="$MOCK_DIR/game dir/console.log"
printf '[PW] devbridge: lua print("%s")\n' "${PW_GAME_LUA_MARKER:-done}" >>"$log"
printf '> pw_dev_lua_cl print("%s")\n' "${PW_GAME_LUA_MARKER:-done}" >>"$log"
printf 'H]X\n' >>"$log"
if [[ "$MOCK_CASE" == overflow ]]; then
    head --bytes=1048577 /dev/zero | tr '\000' x >>"$log"
    printf '\nlate marker\n' >>"$log"
fi
printf 'exact\000stdout\n'
if [[ "$MOCK_CASE" == signal-eval ]]; then
    trap 'exit 143' TERM
    touch -- "$MOCK_DIR/eval-in-progress"
    while :; do sleep 0.1; done
fi
if [[ "$MOCK_CASE" == eval-failure ]]; then printf 'runtime error\n' >&2; exit 1; fi
if [[ "$MOCK_CASE" == replacement ]]; then bash "$MOCK_DIR/game.sh" unrelated 1001; fi
if [[ "$MOCK_CASE" == async || "$MOCK_CASE" == timer ]]; then
    ( sleep 0.3; printf 'async row: -[X]*\\n\n' >>"$log" ) >/dev/null 2>&1 &
fi
SH
mkdir --parents -- "$scratch/game dir" "$scratch/proc/4242"
: >"$scratch/input.lua"
export PW_EXTRA_ARGS='-existing' PW_GAME_LUA_READY_TIMEOUT=4 PW_GAME_LUA_SECONDS=0
export PW_GAME_LUA_OUTPUT="$scratch/saved output"
wrapper="$scratch/run-game-with-lua.sh"
cp -- "$here/run-game-with-lua.sh" "$wrapper"

fail() { printf '[run-game-with-lua selftest] %s\n' "$*" >&2; exit 1; }
assert_clean() { [[ ! -L "$PW_DECK_LOCK_PATH" ]] || fail 'lock was not released'; }
assert_stopped() {
    assert_clean
    [[ "$(<"$scratch/stopped")" == -pw_game_lua_* ]] || fail 'tagged game was not stopped'
    [[ "$(wc --lines <"$scratch/stopped")" == 1 ]] || fail 'expected exactly one stop signal'
}
reset_case() {
    export MOCK_CASE="$1"
    rm --force -- "$PW_GAME_LUA_OUTPUT" "$PW_GAME_LUA_OUTPUT.meta" "$PW_GAME_LUA_OUTPUT.console" \
        "$scratch/stopped" "$scratch/launch-in-progress" "$scratch/eval-in-progress" \
        "$scratch/proc/4242/stat" "$scratch/proc/4242/cmdline"
    : >"$scratch/calls"
    unset PW_GAME_LUA_MARKER
}
run() {
    local rc=0
    bash "$wrapper" "$scratch/input.lua" "$1" >"$scratch/out" 2>"$scratch/err" || rc=$?
    [[ "$rc" == "$2" ]] || fail "$MOCK_CASE: expected $2, got $rc: $(<"$scratch/err")"
}
transcript() { printf '%s\n' "$PW_GAME_LUA_OUTPUT.console"; }
assert_outcome() {
    grep --quiet --line-regexp $'schema\t1' "$PW_GAME_LUA_OUTPUT.meta" || fail 'missing metadata schema'
    grep --quiet --line-regexp "outcome"$'\t'"$1" "$PW_GAME_LUA_OUTPUT.meta" || fail "missing outcome: $1"
    grep --quiet --line-regexp "exit_status"$'\t'"$2" "$PW_GAME_LUA_OUTPUT.meta" || fail "missing exit status: $2"
}
assert_stdout() {
    printf 'exact\000stdout\n' >"$scratch/want"
    cmp "$scratch/want" "$scratch/out" && cmp "$scratch/want" "$PW_GAME_LUA_OUTPUT" || fail 'wrong eval stdout'
}
await_file() {
    local tries
    for ((tries=0; tries<50; ++tries)); do
        [[ ! -f "$1" ]] || return 0
        sleep 0.1
    done
    fail "did not observe $1"
}

reset_case async
export PW_GAME_LUA_SECONDS=3 PW_GAME_LUA_MARKER='-[X]*\n'
run client 0
assert_stdout
assert_stopped
console="$(transcript)"
[[ -r "$console" && "$(<"$console")" == *'async row: -[X]*\n'* ]] || fail 'missing asynchronous console row'
! grep --quiet --fixed-strings 'devbridge:' "$console" || fail 'bridge echo escaped into transcript'
[[ "$(<"$scratch/calls")" == $'launch\nready\neval:client' ]] || fail 'wrong call sequence'
assert_outcome completed 0

reset_case workshop-map
PW_MAP=gm_workshop_test PW_GAME_LUA_SECONDS=0 run server 0
assert_stdout
assert_stopped
[[ "$(<"$scratch/calls")" == $'launch\nready\nmap:gm_workshop_test\nready:gm_workshop_test\neval:server' ]] \
    || fail 'evaluated Lua without warming up and confirming the requested map'
grep --quiet --line-regexp $'map\tgm_workshop_test' "$PW_GAME_LUA_OUTPUT.meta" || fail 'reported the warm-up map'

reset_case target-timeout
PW_MAP=gm_workshop_test PW_GAME_LUA_SECONDS=0 run client 124
assert_stopped
[[ "$(<"$scratch/calls")" == $'launch\nready\nmap:gm_workshop_test' && ! -s "$scratch/out" ]] \
    || fail 'submitted user Lua before the target map was ready'
assert_outcome ready-timeout 124

reset_case workshop
cat >"$scratch/map.sh" <<'SH'
source "$MOCK_DIR/common.sh"
deck_lock
[[ "$1 $2 $3" == 'workshop_target privatewar --timeout' && "$4" -gt 0 ]]
printf '%s\n' changelevel >>"$MOCK_DIR/calls"
if [[ "$MOCK_CASE" != no-finish ]]; then
    printf '%s\n' '[PW] testgate: run finished, restored 5 match ConVars' >>"$MOCK_DIR/game dir/console.log"
else
    printf '%s\n' 'fresh target startup' '[PW] devbridge: private string' '> lua_run private' \
        'new-run marker: forbidden-before-eval' >>"$MOCK_DIR/game dir/console.log"
    printf 'incomplete target row' >>"$MOCK_DIR/game dir/console.log"
fi
SH
export PW_GAME_LUA_SECONDS=0 PW_MAP=workshop_target PW_GAME_LUA_BOOT_MAP=gm_construct PW_GAME_LUA_WAIT_TESTS=1
run server 0
[[ "$(<"$scratch/calls")" == $'launch\nready\nidle\nchangelevel\nidle\neval:server' ]] || fail 'workshop target or native test-idle boundary missed'
assert_stopped
reset_case no-finish
export PW_GAME_LUA_MARKER=forbidden-before-eval
printf '%s\n' 'prior run: private and forbidden-before-eval' >"$scratch/game dir/console.log"
run server 124
[[ "$(<"$scratch/calls")" == $'launch\nready\nidle\nchangelevel' ]] || fail 'stale previous-map restore marker accepted'
assert_stopped
assert_outcome ready-timeout 124
grep --quiet --line-regexp $'readiness_stage\ttarget-restore-marker' "$PW_GAME_LUA_OUTPUT.meta" || fail 'lost target stage'
[[ ! -s "$PW_GAME_LUA_OUTPUT" && ! -s "$scratch/out" ]] || fail 'readiness failure emitted user stdout'
grep --quiet --line-regexp 'fresh target startup' "$(transcript)" || fail 'lost fresh target console on readiness timeout'
grep --quiet --line-regexp 'new-run marker: forbidden-before-eval' "$(transcript)" || fail 'lost harmless pre-eval marker row'
! grep --quiet --extended-regexp 'prior run|private string|lua_run|incomplete target row' "$(transcript)" \
    || fail 'prior/private/partial data leaked into fresh readiness transcript'
[[ "$(<"$scratch/game dir/console.log.prev")" == 'prior run: private and forbidden-before-eval' ]] \
    || fail 'rotated prior console changed during capture'
unset PW_MAP PW_GAME_LUA_BOOT_MAP PW_GAME_LUA_WAIT_TESTS

reset_case probe-failure
export PW_GAME_LUA_MARKER=forbidden-before-eval
printf 'private prior\nforbidden-before-eval partial' >"$scratch/game dir/console.log"
printf '%s\n' 'untouched archive' >"$scratch/game dir/console.log.prev"
PW_GAME_KEEP_LOGS=1 run client 124
assert_stopped
assert_outcome ready-timeout 124
[[ "$(<"$scratch/calls")" == $'launch\nready' && ! -s "$PW_GAME_LUA_OUTPUT" ]] || fail 'readiness invoked user eval'
[[ "$(<"$(transcript)")" == 'fresh readiness row' ]] || fail 'retained capture lost fresh row or leaked prior bytes'
[[ "$(<"$scratch/game dir/console.log.prev")" == 'untouched archive' ]] || fail 'retained archive was mutated'
[[ "$(<"$scratch/game dir/console.log")" == $'private prior\nforbidden-before-eval partial[PW] testgate: host Mock loaded\nfresh readiness row' ]] \
    || fail 'reading the retained console mutated it'

reset_case probe-replaced-log
PW_GAME_KEEP_LOGS=1 run server 124
assert_stopped
assert_outcome ready-timeout 124
[[ ! -s "$(transcript)" ]] || fail 'captured console from a replacement log inode'

reset_case probe-overflow
run server 124
assert_stopped
assert_outcome ready-timeout 124
[[ "$(<"$(transcript)")" == $'[PW] testgate: host Mock loaded\nfresh readiness row' ]] \
    || fail 'readiness capture lost bounded complete lines'
grep --quiet 'startup console capture unavailable or incomplete' "$scratch/err" || fail 'missing startup cap notice'
export MOCK_CASE=ok

reset_case marker-absent
export PW_GAME_LUA_SECONDS=1 PW_GAME_LUA_MARKER='-[X]*\n'
printf '%s\n' "$PW_GAME_LUA_MARKER" >"$scratch/game dir/console.log"
run server 124
assert_stdout
assert_stopped
[[ "$(<"$(transcript)")" == 'H]X' ]] || fail 'stale log or bridge echo matched marker'
assert_outcome marker-timeout 124

reset_case overflow
export PW_GAME_LUA_SECONDS=0 PW_GAME_LUA_MARKER='late marker'
run server 1
assert_stdout
assert_stopped
assert_outcome console-error 1
grep --quiet 'transcript truncated' "$scratch/err" || fail 'missing console truncation diagnostic'
[[ "$(<"$(transcript)")" == 'H]X' ]] || fail 'overflow did not preserve complete lines within cap'

reset_case timer
export PW_GAME_LUA_SECONDS=1
run server 0
assert_stdout
assert_stopped
[[ "$(<"$(transcript)")" == *'async row:'* ]] || fail 'timer did not preserve asynchronous output'

reset_case eval-failure
run server 1
assert_stdout
assert_stopped
assert_outcome eval-error 1
grep --quiet 'runtime error' "$scratch/err" || fail 'lost runtime stderr'

reset_case already-running
bash "$scratch/game.sh" unrelated 2000
run server 1
[[ ! -s "$scratch/calls" && ! -e "$scratch/stopped" && -r "$scratch/proc/4242/stat" ]] || fail 'mutated running game'
assert_outcome already-running 1
assert_clean

reset_case replacement
PW_GAME_LUA_SECONDS=0 run server 0
[[ ! -e "$scratch/stopped" && -r "$scratch/proc/4242/stat" ]] || fail 'sent TERM to replacement at reused PID'
assert_clean

reset_case stop-failure
PW_GAME_LUA_SECONDS=0 run server 2
[[ ! -e "$scratch/stopped" && -r "$scratch/proc/4242/stat" ]] || fail 'unexpected stop state after TERM failure'
assert_outcome cleanup-error 2
assert_clean

reset_case ssh-failure
run server 255
[[ ! -s "$scratch/calls" ]] || fail 'attempted launch after failed preflight'
assert_clean

reset_case unsafe-output
printf '%s\n' existing >"$PW_GAME_LUA_OUTPUT"
run server 2
[[ "$(<"$PW_GAME_LUA_OUTPUT")" == existing && ! -s "$scratch/calls" ]] || fail 'overwrote output or launched after invalid output'
assert_clean
reset_case occupied-companion
printf 'existing metadata\n' >"$PW_GAME_LUA_OUTPUT.meta"
run server 2
[[ "$(<"$PW_GAME_LUA_OUTPUT.meta")" == 'existing metadata' && ! -e "$PW_GAME_LUA_OUTPUT" ]] || fail 'clobbered companion or created partial bundle'

reset_case lock-contention
ln --symbolic -- "$$|other|$(date +%s)|test|mock" "$PW_DECK_LOCK_PATH"
run server 75
[[ -L "$PW_DECK_LOCK_PATH" && ! -s "$scratch/calls" ]] || fail 'touched a held lock or accessed the game after lock timeout'
assert_outcome preflight-error 75
rm -- "$PW_DECK_LOCK_PATH"

reset_case symlink-output
ln --symbolic -- "$scratch/nonexistent" "$PW_GAME_LUA_OUTPUT"
run server 2
[[ -L "$PW_GAME_LUA_OUTPUT" && ! -e "$scratch/nonexistent" && ! -s "$scratch/calls" ]] || fail 'followed dangling output symlink'

reset_case probe-failure
PW_GAME_LUA_READY_TIMEOUT=2 run client 124
assert_stopped
! grep --quiet '^eval:' "$scratch/calls" || fail 'submitted user Lua before readiness'
assert_outcome ready-timeout 124

reset_case late-launch
bash "$wrapper" "$scratch/input.lua" >"$scratch/out" 2>"$scratch/err" &
wrapper_pid=$!
await_file "$scratch/launch-in-progress"
kill -- "$wrapper_pid"
rc=0; wait "$wrapper_pid" || rc=$?
[[ "$rc" == 143 ]] || fail "launch cancellation returned $rc"
assert_stopped
assert_outcome interrupted 143

reset_case signal-eval
bash "$wrapper" "$scratch/input.lua" >"$scratch/out" 2>"$scratch/err" &
wrapper_pid=$!
await_file "$scratch/eval-in-progress"
cmp "$scratch/want" "$PW_GAME_LUA_OUTPUT" || fail 'stdout was not streamed to file during evaluation'
kill -- "$wrapper_pid"
rc=0; wait "$wrapper_pid" || rc=$?
[[ "$rc" == 143 ]] || fail "evaluation cancellation returned $rc"
assert_stdout
assert_stopped
assert_outcome interrupted 143

reset_case default-output
PW_GAME_LUA_OUTPUT= PW_GAME_LUA_SECONDS=0 run server 0
PW_GAME_LUA_OUTPUT="$(awk -F ': ' '/^\[game-lua\] eval stdout: / { print $2 }' "$scratch/err")"
[[ "$PW_GAME_LUA_OUTPUT" == "$scratch"/pw-game-lua.* ]] || fail 'missing default output path'
assert_stdout
assert_outcome completed 0
for path in "$PW_GAME_LUA_OUTPUT" "$PW_GAME_LUA_OUTPUT.meta" "$PW_GAME_LUA_OUTPUT.console"; do
    [[ "$(stat --format=%a -- "$path")" == 600 ]] || fail 'artifacts must be private'
done
printf '%s\n' '[run-game-with-lua selftest] passed'
