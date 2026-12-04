#!/usr/bin/env bash
# Exercise the real lock, SSH shell snippets and Lua wrapper without reaching any device.
set -o errexit -o nounset -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm --recursive --force -- "$scratch"' EXIT
mkdir --parents "$scratch/bin" "$scratch/lib/steamapps/common/GarrysMod/garrysmod/data/privatewar_dev" \
    "$scratch/home/.local/share/Steam/steamapps"
export HOME="$scratch/home" MOCK_ROOT="$root" DECK_HOST=fake.invalid DECK_USER=fake
export MOCK_GAME="$scratch/lib/steamapps/common/GarrysMod/garrysmod"
export PW_DECK_LOCK=1 PW_DECK_LOCK_PATH="$scratch/lock" PW_LUA_EVAL_TIMEOUT=8
unset PW_DECK_LOCK_TOKEN
export PATH="$scratch/bin:$PATH"
printf '"path" "%s"\n' "$scratch/lib" >"$HOME/.local/share/Steam/steamapps/libraryfolders.vdf"
touch "$scratch/lib/steamapps/appmanifest_4000.acf"
printf '%s\n' 'stale print from previous invocation' >"$MOCK_GAME/console.log"

cat >"$scratch/bin/ssh" <<'SH'
#!/usr/bin/env bash
set -o errexit -o nounset -o pipefail
[[ "${*: -2:1}" == fake@fake.invalid && "${*: -1}" == 'bash -s' ]]
[[ -L "$PW_DECK_LOCK_PATH" ]]
bash -s
if [[ "${MOCK_BRIDGE:-on}" != off && -s "$MOCK_GAME/data/privatewar_dev/cmd.txt" ]]; then
    if [[ -n "${MOCK_EXPECT_SOURCE:-}" ]]; then
        cmp "$MOCK_EXPECT_SOURCE" "$MOCK_GAME/data/privatewar_dev"/eval_*_source.txt
    fi
    luajit "$MOCK_ROOT/tests/gates/fixtures/deck-lua-eval.lua" >>"$MOCK_GAME/console.log"
fi
SH
cat >"$scratch/bin/pgrep" <<'SH'
#!/usr/bin/env bash
exit 1
SH
cat >"$scratch/bin/steam" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >"$MOCK_GAME/launch"
SH
chmod +x "$scratch/bin/ssh" "$scratch/bin/pgrep" "$scratch/bin/steam"

fail() { printf '[lua-eval selftest] %s\n' "$*" >&2; exit 1; }
run_script() { bash "$root/scripts/deck/lua-eval.sh" "$@" >"$scratch/out" 2>"$scratch/err"; }
status_of() { local rc=0; run_script "$@" || rc=$?; printf '%s' "$rc"; }
assert_no_request_files() {
    local leftover
    for leftover in "$MOCK_GAME/data/privatewar_dev"/eval_*; do
        [[ ! -e "$leftover" ]] || fail 'request files leaked'
    done
}
assert_clean() {
    [[ ! -L "$PW_DECK_LOCK_PATH" ]] || fail 'lock not released'
    assert_no_request_files
}

source_file="$scratch/quote '\" \$value.lua"
printf '%s\r\n' 'local text = [=[quotes: "double", '\''single'\'', ;; $echo \ backslash]=]' \
    'local savedPrint = print' 'timer.Simple(0, function() savedPrint("late") end)' \
    'local function helper() print(text, SERVER, nil) end' 'helper()' \
    'print("first\nsecond")' 'print(string.rep("z", 4096))' >"$source_file"
printf '%s' '-- no final newline' >>"$source_file"
for pair in server:true client:false; do
    realm="${pair%:*}"
    rc="$(MOCK_EXPECT_SOURCE="$source_file" status_of "$source_file" "$realm")"
    [[ "$rc" == 0 ]] || fail "expected successful $realm evaluation (exit $rc): $(<"$scratch/err")"
    printf 'quotes: "double", '\''single'\'', ;; $echo \\ backslash\t%s\tnil\n' "${pair#*:}" >"$scratch/want"
    printf 'first\nsecond\n' >>"$scratch/want"
    printf '%4096s\n' '' | tr ' ' 'z' >>"$scratch/want"
    cmp "$scratch/want" "$scratch/out" || fail "wrong $realm stdout"
    [[ ! -s "$scratch/err" ]] || fail "unexpected $realm stderr"
    assert_clean
done
grep --quiet '^late$' "$MOCK_GAME/console.log" || fail 'deferred print did not reach the ordinary console'

# Make must not interpolate file names as code and must suppress its command echo.
make --no-print-directory -C "$root" lua-eval LUA="$source_file" REALM=client >"$scratch/out"
cmp "$scratch/want" "$scratch/out" || fail 'Make changed the path or emitted extra stdout'

printf 'print("before")\nerror("useful runtime error")\n' >"$source_file"
[[ "$(status_of "$source_file" server)" == 1 ]] || fail 'runtime error did not fail'
[[ "$(<"$scratch/out")" == before ]] || fail 'stdout before error was lost'
grep --quiet 'lua-eval.lua:2: useful runtime error' "$scratch/err" || fail 'runtime traceback missing'
grep --quiet 'stack traceback' "$scratch/err" || fail 'stack missing'
printf 'local =\n' >"$source_file"
[[ "$(status_of "$source_file" client)" == 1 && ! -s "$scratch/out" ]] || fail 'syntax error did not fail'
grep --quiet 'lua-eval.lua:1:' "$scratch/err" || fail 'syntax location missing'
: >"$source_file"
[[ "$(status_of "$source_file" server)" == 0 && ! -s "$scratch/out" ]] || fail 'empty script did not succeed silently'
[[ "$(MOCK_HOST=off status_of "$source_file" client)" == 1 ]] || fail 'missing listen host did not fail'
grep --quiet 'listen host' "$scratch/err" || fail 'missing listen host diagnostic'
printf 'print(string.rep("q", 70000))\n' >"$source_file"
[[ "$(status_of "$source_file" server)" == 1 ]] || fail 'output overflow did not fail'
[[ "$(wc --bytes <"$scratch/out")" == 65536 ]] || fail 'output cap was not enforced'
grep --quiet '65536' "$scratch/err" || fail 'output cap diagnostic missing'
printf 'print("a" .. string.char(0) .. "b")\n' >"$source_file"
[[ "$(status_of "$source_file" server)" == 0 ]] || fail 'binary output did not succeed'
printf 'a\0b\n' >"$scratch/want"
cmp "$scratch/want" "$scratch/out" || fail 'binary output was modified'
printf 'file.Write("privatewar_dev/late-side-effect.txt", "ran")\n' >"$source_file"
[[ "$(MOCK_BRIDGE=off PW_LUA_EVAL_TIMEOUT=2 status_of "$source_file" server)" == 124 ]] || fail 'response deadline did not fail'
grep --quiet 'waiting for the Lua result' "$scratch/err" || fail 'timed out in the wrong phase'
[[ -s "$MOCK_GAME/data/privatewar_dev/cmd.txt" ]] || fail 'mock did not leave the expired trigger queued'
[[ ! -s "$scratch/out" ]] || fail 'stale output escaped on timeout'
assert_clean
printf 'print("new invocation")\n' >"$source_file"
[[ "$(status_of "$source_file" server)" == 0 && "$(<"$scratch/out")" == 'new invocation' ]] || fail 'timed out request interfered with the next call'
[[ ! -f "$MOCK_GAME/data/privatewar_dev/late-side-effect.txt" ]] || fail 'expired queued request ran'
assert_clean

[[ "$(status_of "$source_file" menu)" == 2 ]] || fail 'invalid realm did not fail locally'
[[ "$(status_of "$scratch/missing" server)" == 2 ]] || fail 'missing source did not fail locally'
printf '%65536s' '' >"$source_file"
[[ "$(status_of "$source_file" server)" == 0 ]] || fail 'exact source limit was rejected'
printf ' ' >>"$source_file"
[[ "$(status_of "$source_file" server)" == 2 ]] || fail 'oversize source did not fail locally'
: >"$source_file"
ln -s "$$|another-owner|$(date +%s)|fake|$scratch" "$PW_DECK_LOCK_PATH"
[[ "$(PW_DECK_LOCK=0 PW_DECK_LOCK_TIMEOUT=0 status_of "$source_file" server)" == 75 ]] \
    || fail 'evaluation did not honor the shared lock'
[[ "$(readlink "$PW_DECK_LOCK_PATH")" == *'|another-owner|'* ]] || fail 'evaluation touched another owner lock'
rm -- "$PW_DECK_LOCK_PATH"

ln -s "$$|outer-owner|$(date +%s)|fake|$scratch" "$PW_DECK_LOCK_PATH"
MOCK_BRIDGE=off PW_DECK_LOCK_TOKEN=outer-owner PW_LUA_EVAL_TIMEOUT=10 \
    bash "$root/scripts/deck/lua-eval.sh" "$source_file" server >"$scratch/out" 2>"$scratch/err" &
evaluator=$!
for ((attempt=0; attempt<100; attempt++)); do
    [[ -s "$MOCK_GAME/data/privatewar_dev/cmd.txt" ]] && break
    sleep 0.02
done
[[ -s "$MOCK_GAME/data/privatewar_dev/cmd.txt" ]] || fail 'nested eval did not queue'
kill -TERM "$evaluator"
rc=0
wait "$evaluator" || rc=$?
[[ "$rc" == 143 ]] || fail "nested eval signal returned $rc"
assert_no_request_files
[[ "$(readlink "$PW_DECK_LOCK_PATH")" == *'|outer-owner|'* ]] || fail 'nested signal released the owner lock'
rm -- "$PW_DECK_LOCK_PATH"

make --no-print-directory -C "$root" deck-run >/dev/null
[[ "$(<"$MOCK_GAME/launch")" == '-applaunch 4000 -condebug +maxplayers 12 +gamemode privatewar +map gm_construct' ]] \
    || fail 'launcher did not use existing Steam controls'
[[ -f "$MOCK_GAME/console.log.prev" ]] || fail 'launcher did not use existing log rotation'
printf '%s\n' '[lua-eval selftest] passed'
