#!/usr/bin/env bash
# Isolate scripts and the real shared lock; all SSH, Lua transport and command dispatch are mocked.
set -o errexit -o nounset -o pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp --directory)"
[[ "$tmp" == /* && -d "$tmp" ]]
trap 'rm --recursive --force -- "$tmp"' EXIT
export MOCK_STATE="$tmp/state" MOCK_CALLS="$tmp/calls" DECK_HOST=fixture.invalid DECK_USER=fixture
export PW_DECK_LOCK_PATH="$tmp/deck.lock" PW_DECK_LOCK_TIMEOUT=0 PW_DECK_LOCK=0
unset PW_DECK_LOCK_TOKEN
export PW_DECK_READY_TIMEOUT=10 PW_LUA_EVAL_TIMEOUT=1
mkdir --parents "$tmp/repo/scripts/deck" "$tmp/bin"
controls="$tmp/repo/scripts/deck"
cp -- "$here/"{common,lock,ready,status,doctor,map,control-common}.sh "$here/control-probe.lua" "$controls/"
export PATH="$tmp/bin:$PATH"

cat >"$tmp/bin/ssh" <<'MOCK'
#!/usr/bin/env bash
set -o errexit -o nounset -o pipefail
[[ "$*" == *fixture@fixture.invalid* && "$(readlink "$PW_DECK_LOCK_PATH")" == *"|$PW_DECK_LOCK_TOKEN|"* ]]
read -r command
case "$command" in
    ':') echo connectivity >>"$MOCK_CALLS"; [[ "$MOCK_STATE_KIND" != offline ]] || exit 255 ;;
    'pgrep --full '*) echo process >>"$MOCK_CALLS"; [[ "$MOCK_STATE_KIND" != stopped ]] ;;
    *) exit 99 ;;
esac
MOCK
chmod +x "$tmp/bin/ssh"
cat >"$controls/lua-eval.sh" <<'MOCK'
#!/usr/bin/env bash
set -o errexit -o nounset -o pipefail
[[ $# == 2 && "${1##*/}" == control-probe.lua && -f "$1" ]]
[[ "$(readlink "$PW_DECK_LOCK_PATH")" == *"|$PW_DECK_LOCK_TOKEN|"* ]]
[[ "$PW_LUA_EVAL_TIMEOUT" == 1 ]]
printf 'probe %s\n' "$2" >>"$MOCK_CALLS"
if [[ "$MOCK_STATE_KIND" == healthy ]]; then echo 'benign SSH notice' >&2; fi
if [[ "$MOCK_STATE_KIND" == interrupted ]]; then
    trap 'echo cancelled >"$MOCK_STATE.signal"; exit 143' TERM
    echo started >"$MOCK_STATE.signal"
    for (( i=0; i<100; ++i )); do sleep 0.05; done
    exit 124
fi
if [[ "$MOCK_STATE_KIND" == client-down && "$2" == client ]]; then
    echo 'no listen host' >&2
    exit 1
fi
read -r map mode <"$MOCK_STATE"
if [[ "$MOCK_STATE_KIND" == wrong-map || "$MOCK_STATE_KIND" == wrong-mode ]]; then sleep 1; fi
if [[ "$MOCK_STATE_KIND" == wrong-client-map && "$2" == client ]]; then map=gm_old; sleep 1; fi
if [[ "$MOCK_STATE_KIND" == changing && "$map" == gm_construct && "$2" == server ]]; then
    printf 'gm_flatgrass privatewar\n' >"$MOCK_STATE"
fi
local_player=na
if [[ "$2" == client ]]; then local_player=yes; fi
printf 'map=%s gamemode=%s phase=LOBBY match_mode=na players=3 bots=2 local_player=%s\n' "$map" "$mode" "$local_player"
MOCK
cat >"$controls/cmd.sh" <<'MOCK'
#!/usr/bin/env bash
set -o errexit -o nounset -o pipefail
[[ "$PW_DECK_LOCK" == 1 && "$(readlink "$PW_DECK_LOCK_PATH")" == *"|$PW_DECK_LOCK_TOKEN|"* ]]
read -r map mode <"$MOCK_STATE"
for command; do
    printf 'cmd %s\n' "$command" >>"$MOCK_CALLS"
    case "$command" in
        'gamemode '*) mode="${command#* }" ;;
        'changelevel '*|'map '*) map="${command#* }" ;;
        *) exit 99 ;;
    esac
done
printf '%s %s\n' "$map" "$mode" >"$MOCK_STATE"
MOCK

fail() { echo "[deck-controls-selftest] $*" >&2; exit 1; }
contains() { [[ "$output" == *"$1"* ]] || fail "expected '$1' in: $output"; }
reset() {
    export MOCK_STATE_KIND="$1"
    printf 'gm_construct privatewar\n' >"$MOCK_STATE"
    : >"$MOCK_CALLS"
}
run() {
    local expected="$1" rc=0
    shift
    output="$(bash "$controls/$1.sh" "${@:2}" 2>&1)" || rc=$?
    [[ "$rc" == "$expected" ]] || fail "$*: expected exit $expected, got $rc: $output"
    [[ ! -L "$PW_DECK_LOCK_PATH" ]] || fail "lock leaked: $*"
}
calls() { [[ "$(<"$MOCK_CALLS")" == "$1" ]] || fail "unexpected calls: $(<"$MOCK_CALLS")"; }

reset healthy
run 2 ready --map 'gm_construct;quit'
run 2 ready --mode '../privatewar'
run 2 ready --timeout 99999
run 2 map 'gm_construct;quit'
run 2 map gm_flatgrass ''
run 2 map gm_flatgrass 'privatewar;quit'
run 2 map gm_flatgrass --timeout 0
run 2 doctor --restart
calls ''

ln -s "$$|other|1|other|fixture" "$PW_DECK_LOCK_PATH"
rc=0
output="$(bash "$controls/map.sh" gm_flatgrass 2>&1)" || rc=$?
[[ "$rc" == 75 && -L "$PW_DECK_LOCK_PATH" ]] || fail "map bypassed busy lock: $output"
calls ''
[[ "$PW_DECK_LOCK_PATH" == "$tmp/deck.lock" ]]
rm -- "$PW_DECK_LOCK_PATH"

# The fresh-session wrapper holds the lock and terminates ready while an eval is in flight.
reset interrupted
ln -s "$$|parent|1|parent|fixture" "$PW_DECK_LOCK_PATH"
PW_DECK_LOCK_TOKEN=parent bash "$controls/ready.sh" >"$tmp/ready.out" 2>&1 &
ready_pid=$!
for (( i=0; i<100; ++i )); do
    [[ -s "$MOCK_STATE.signal" ]] && break
    sleep 0.02
done
[[ -s "$MOCK_STATE.signal" && "$(<"$MOCK_STATE.signal")" == started ]] || fail 'eval did not start'
kill -s TERM "$ready_pid"
rc=0
wait "$ready_pid" || rc=$?
[[ "$rc" == 143 && "$(<"$MOCK_STATE.signal")" == cancelled ]] || fail 'ready left an in-flight eval behind'
[[ "$(readlink "$PW_DECK_LOCK_PATH")" == *'|parent|'* ]] || fail 'ready released the ancestor lock'
[[ "$PW_DECK_LOCK_PATH" == "$tmp/deck.lock" ]]
rm -- "$PW_DECK_LOCK_PATH"

reset healthy
run 0 ready --map gm_construct --mode privatewar
contains 'map=gm_construct'
calls $'probe server\nprobe client'
reset changing
run 0 ready --map gm_flatgrass --mode privatewar
contains 'map=gm_flatgrass'
calls $'probe server\nprobe server\nprobe client'
reset wrong-map
run 124 ready --map gm_flatgrass --timeout 1
contains 'expected map=gm_flatgrass'
contains 'map=gm_construct'
calls 'probe server'
reset wrong-mode
run 124 ready --map gm_construct --mode sandbox --timeout 1
contains 'gamemode=sandbox'
contains 'gamemode=privatewar'
calls 'probe server'
reset wrong-client-map
run 124 ready --map gm_construct --timeout 2
contains 'client'
contains 'map=gm_old'

reset client-down
run 0 status
contains 'phase=LOBBY'
contains 'client unavailable'
contains 'no listen host'
calls $'probe server\nprobe client'
reset healthy
run 0 doctor
contains 'configuration: OK'
contains 'connectivity: OK'
contains 'game process: OK'
contains 'server bridge: OK'
contains 'client bridge: OK'
calls $'connectivity\nprocess\nprobe server\nprobe client'
reset stopped
run 1 doctor
contains 'game process: not running'
calls $'connectivity\nprocess'
reset offline
run 1 doctor
contains 'connectivity: failed'
calls 'connectivity'
reset client-down
run 1 doctor
contains 'server bridge: OK'
contains 'client bridge: failed'
calls $'connectivity\nprocess\nprobe server\nprobe client'

reset healthy
run 0 map gm_flatgrass
calls $'probe server\ncmd changelevel gm_flatgrass\nprobe server\nprobe client'
contains 'map=gm_flatgrass'
reset healthy
run 0 map gm_flatgrass sandbox --timeout 5
calls $'probe server\ncmd gamemode sandbox\ncmd map gm_flatgrass\nprobe server\nprobe client'
contains 'gamemode=sandbox'
reset healthy
run 0 map gm_construct privatewar
calls $'probe server\nprobe server\nprobe client'
contains 'already on'
# Exercise the actual Lua source with only read-only engine functions available.
luajit - "$controls/control-probe.lua" <<'LUA'
local chunk = assert(loadfile(arg[1]))
local environment = {
    string = string,
    game = { GetMap = function() return "gm_construct" end },
    engine = { ActiveGamemode = function() return "privatewar" end },
    player = { GetCount = function() return 3 end, GetBots = function() return { {}, {} } end },
    LocalPlayer = function() return 1 end,
    IsValid = function(entity) return entity == 1 end,
    PW = {
        Match = { GetPhase = function() return "LIVE" end },
        Phase = { GetPhase = function() return "LIVE" end },
        ActiveMode = { ClassName = "tdm" },
    },
}
local line
local emit = function(value) line = value end
environment.print = emit
setfenv(chunk, environment)
environment.SERVER, environment.CLIENT = true, false
chunk()
assert(line == "map=gm_construct gamemode=privatewar phase=LIVE match_mode=tdm players=3 bots=2 local_player=na", line)
environment.SERVER, environment.CLIENT = false, true
chunk()
assert(line == "map=gm_construct gamemode=privatewar phase=LIVE match_mode=na players=3 bots=2 local_player=yes", line)
environment.LocalPlayer = function() return nil end
environment.engine.ActiveGamemode = function() return "sandbox" end
environment.PW = nil
chunk()
assert(line == "map=gm_construct gamemode=sandbox phase=na match_mode=na players=3 bots=2 local_player=no", line)
LUA
echo '[deck-controls-selftest] argument validation, cross-realm readiness, read-only diagnostics, and locked map changes ok'
