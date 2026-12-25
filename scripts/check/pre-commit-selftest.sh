#!/usr/bin/env bash
# Exercise the generated hooks against a real index, replacing only the gate bodies.
set -o errexit -o nounset -o pipefail
config="$(pwd)/.pre-commit-config.yaml"
work="$(mktemp --directory)"
cd "$work"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
git init --quiet
mkdir --parents scripts/check docs
for gate in lint markdown rules types; do
    printf "echo %s >> \"\$PW_CALLS\"\n" "$gate" >"scripts/check/$gate.sh"
done

expect() {
    local actual
    PW_CALLS="$work/$1"
    export PW_CALLS
    pre-commit run --config "$config" >"$work/log" || { cat "$work/log" >&2; exit 1; }
    actual="$(sort "$PW_CALLS" | paste --serial --delimiters=' ')"
    [[ "$actual" == "$2" ]] || { echo "$1: expected '$2', got '$actual'" >&2; exit 1; }
    echo "[pre-commit] $1: $actual"
}

touch example.lua
git add example.lua
expect lua 'lint markdown rules types'
export GIT_AUTHOR_NAME=Fixture GIT_COMMITTER_NAME=Fixture
export GIT_AUTHOR_EMAIL=fixture@example.invalid GIT_COMMITTER_EMAIL=fixture@example.invalid
git update-ref HEAD "$(git commit-tree "$(git write-tree)" <<<baseline)"
touch 'docs/example file.md'
git add docs
expect docs-only markdown
touch flake.nix
git add flake.nix
expect mixed 'lint markdown rules types'
git restore --staged flake.nix
mv example.lua example.md
git add --update -- example.lua
expect deletion-with-docs 'lint markdown rules types'
git add example.md
expect rename 'lint markdown rules types'
