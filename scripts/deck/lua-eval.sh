#!/usr/bin/env bash
# Evaluate a local Lua file once through the existing Deck dev bridge. See TASKS.md for prerequisites.
set -o errexit -o nounset -o pipefail

usage() {
    echo 'usage: lua-eval.sh SOURCE [server|client]' >&2
    exit 2
}
[[ $# -ge 1 && $# -le 2 ]] || usage
source_file="$1"
[[ -n "$source_file" ]] || usage
realm="${2-server}"
[[ "$realm" == server || "$realm" == client ]] || usage
wait_s="${PW_LUA_EVAL_TIMEOUT:-15}"
if [[ ! "$wait_s" =~ ^[1-9][0-9]{0,3}$ ]] || (( wait_s > 3600 )); then
    echo 'lua-eval: PW_LUA_EVAL_TIMEOUT must be an integer from 1 to 3600 seconds' >&2
    exit 2
fi
if [[ ! -f "$source_file" || ! -r "$source_file" ]]; then
    printf 'lua-eval: not a readable local file: %s\n' "$source_file" >&2
    exit 2
fi
# Take a bounded snapshot. Base64 is only used for shell-safe transport, never as a console argument.
source_b64="$(head --bytes=65537 <"$source_file" | base64 --wrap=0)"
encoded_size="${source_b64%%=*}"
if (( ${#encoded_size} * 3 / 4 > 65536 )); then
    echo 'lua-eval: source exceeds 65536 bytes' >&2
    exit 2
fi

here="$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=scripts/deck/common.sh
source "$here/common.sh"
export DECK_HOST DECK_USER PW_DECK_LOCK=1
deck_lock

deadline=$((SECONDS + wait_s))
result_local=""
remote_prefix=""
child=""

# Each SSH operation including detect/queue shares the same wall-clock budget, not a new retry timeout.
# Use wait so a signal to the evaluator interrupts the SSH step even under a re-entrant lock.
bounded() {
    local remaining=$((deadline - SECONDS)) rc=0
    (( remaining > 0 )) || return 124
    timeout --kill-after=2 "$remaining" "$@" <&4 &
    child=$!
    wait "$child" || rc=$?
    child=""
    return "$rc"
} 4<&0
remote() {
    bounded ssh "${SSH_OPTS[@]}" "$DECK_TARGET" 'bash -s' <<<"$1"
}
cleanup() {
    local rc=$?
    trap '' INT TERM HUP
    if [[ -n "$child" ]]; then
        kill -TERM "$child" 2>/dev/null || true
        wait "$child" 2>/dev/null || true
    fi
    if [[ -n "$remote_prefix" ]]; then
        # Clean only our invocation's files, including an unconsumed request on timeout. The lock stays held.
        # A trigger already read by Lua cannot be cancelled; unique result paths prevent cross-call output.
        if ! timeout --kill-after=2 4 ssh "${SSH_OPTS[@]}" "$DECK_TARGET" 'bash -s' \
            <<<"rm --force -- ${remote_prefix}_{source,run,partial,result}.txt" >/dev/null; then
            echo 'lua-eval: could not clean up this invocation on the Deck' >&2
            if (( rc == 0 )); then rc=1; fi
        fi
    fi
    if [[ -n "$result_local" ]]; then rm --force -- "$result_local"; fi
    if [[ -n "${_DECK_LOCK_OWNED:-}" ]]; then deck_lock_release; fi
    exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

transport_failure() {
    local rc="$1" phase="$2"
    if (( rc == 124 || rc == 137 )); then
        printf 'lua-eval: timed out after %ss (%s); check the map, pw_dev, and the listen host client for REALM=client\n' \
            "$wait_s" "$phase" >&2
        exit 124
    fi
    printf 'lua-eval: %s failed (exit %s)\n' "$phase" "$rc" >&2
    exit "$rc"
}

result_local="$(mktemp)"
bounded bash "$here/detect.sh" >"$result_local" || transport_failure "$?" 'Deck detection'
install="$(<"$result_local")"
if [[ "$install" != 'native /'*'/garrysmod' && "$install" != 'proton /'*'/garrysmod' ]]; then
    echo 'lua-eval: could not determine the Deck garrysmod directory' >&2
    exit 3
fi
dir="${install#* }/data/privatewar_dev"
request="eval_$(od -An -tx1 -N8 /dev/urandom | tr -d '[:space:]')"
[[ "$request" =~ ^eval_[a-f0-9]{16}$ ]]
prefix="privatewar_dev/$request"
launch="local c=file.Read('${prefix}_run.txt','DATA') if c then CompileString(c,'pw_eval')() end"
runner_b64="$({
    printf 'return (function(...)\n'
    cat -- "$here/lua-eval-runner.lua"
    printf "end)('%s', '%s', [=[%s]=])\n" "$prefix" "$realm" "$launch"
} | base64 --wrap=0)"
printf -v remote_dir '%q' "$dir"
printf -v remote_prefix '%q' "$dir/$request"
remote "set -o errexit -o pipefail
umask 077
mkdir --parents -- $remote_dir
printf '%s' '$runner_b64' | base64 --decode >${remote_prefix}_run.txt
printf '%s' '$source_b64' | base64 --decode >${remote_prefix}_source.txt" >/dev/null || transport_failure "$?" 'request upload'
bounded bash "$here/cmd.sh" "lua $launch" >/dev/null || transport_failure "$?" 'bridge queue'

# The Lua runner atomically publishes a per-invocation result. Do not read console.log at all.
result_file="${remote_prefix}_result.txt"
remote "timeout $wait_s bash -c 'while [[ ! -f \"\$1\" ]]; do sleep 0.2; done; head --bytes=73761 -- \"\$1\"' bash $result_file" \
    >"$result_local" || transport_failure "$?" 'waiting for the Lua result'

# Validate the bounded frame before writing output. Neither stream goes through Bash variables.
exec 3<"$result_local"
if ! IFS= read -r header <&3 || [[ ! "$header" =~ ^(ok|error)\ (0|[1-9][0-9]{0,4})$ ]]; then
    echo 'lua-eval: malformed result header' >&2
    exit 1
fi
status="${BASH_REMATCH[1]}"
stdout_size="${BASH_REMATCH[2]}"
result_size="$(wc --bytes <"$result_local")"
stderr_size=$((result_size - ${#header} - 1 - stdout_size))
if (( stdout_size > 65536 || stderr_size < 0 || stderr_size > 8192 )) \
    || [[ "$status" == ok && "$stderr_size" != 0 || "$status" == error && "$stderr_size" == 0 ]]; then
    echo 'lua-eval: invalid result length' >&2
    exit 1
fi
head --bytes="$stdout_size" <&3
cat <&3 >&2
[[ "$status" == ok ]]
