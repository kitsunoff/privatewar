# AGENTS.md

Entry point for coding agents. Read the rules before changing files; a skill is implementation guidance, not authorization.

## Read in this order

1. `CLAUDE.md`: project rules, repository layout, platform facts, third-party code rules.
2. `TASKS.md`: section "How to continue (handover)" (orchestration loop, gates, Deck rules), then `changes/INDEX.md` (current queue and legacy pointers).
3. `DESIGN.md` and `design/NN-*.md`: decisions, cited as `<file> d.<n>`.
4. `.claude/commands/orchestrate.md`: the orchestration rules and brief template, valid for any agent.
5. [Agent workflow](docs/agent-workflow.md): concrete TDD, verification, failure and reporting steps. Then load the relevant skill below and its API contracts.

## Coding skills

| Task | Load this skill |
| --- | --- |
| Add/change an internal game mode, rounds, map objectives | [privatewar-mode](.opencode/skills/privatewar-mode/SKILL.md) |
| Add/change a weapon-base integration or adapter | [privatewar-weapon-adapter](.opencode/skills/privatewar-weapon-adapter/SKILL.md) |
| Add/change a perk, passive stat or owner-local event effect | [privatewar-perk](.opencode/skills/privatewar-perk/SKILL.md) |
| Add/change a Pick X wildcard or slot-rule modifier | [privatewar-wildcard](.opencode/skills/privatewar-wildcard/SKILL.md) |

OpenCode discovers `.opencode/skills/<id>/SKILL.md`; invoke by exact id with the skill tool or `@<id>`.
Other harnesses can read the linked file directly; no duplicated skill copies or harness-specific API guesses are needed.
Read [API index](docs/api/README.md) and [mandatory test map](docs/agent-test-map.md) for the task's seams.
Validate guidance with `nix develop --command bash scripts/check/agent-guides.sh` (also in `make check`).

## Core rules

1. Decided means decided: do not change `design/` without the user's approval; open questions go to the user.
2. English in the repository (code, commits, docs); Russian in chat with the user. Public text is English only.
   Private content, including the local manual checklist listed in `scripts/export/local-only.txt`, must stay outside the public repository and any published tree. Export tooling is optional (see `docs/publishing.md`).
3. TDD with GLuaTest: tests first in `addons/privatewar/lua/tests/privatewar/*.lua`; the cases in `TASKS.md` "Mandatory test cases" are obligatory.
4. Merge gates: `nix develop --command make check` and `nix develop --command make test` (with `pipefail`).
   **Documentation-only PRs may merge without either gate passing or running.** Verify the full PR diff against
   its base. A `docs` title or label alone is insufficient. Any code, test, script, configuration or other
   non-documentation change requires both gates. Pre-commit hooks, review and approval requirements still apply.
   Run lint, type and test tools only through `nix develop --command`; run git directly in your own worktree.
5. Commits: `git commit --signoff`, semantic message, the trailer `Assisted-by: LLM` and nothing else naming a product or model. Never `--no-verify`; never disable a lint or type rule without the user's approval.
6. Develop directly in this canonical repository (`kitsunoff/privatewar`), on feature branches. Never commit or merge locally on `main`; use reviewed PRs, draft by default. Push only with the user's authorization. Show the PR title and body and obtain approval before creating it. Merge only with separate explicit user approval, using `gh pr merge --squash --delete-branch`.
7. Steam Deck: obtain explicit permission and confirmation that it is free before any access; use only the locked `scripts/deck/*.sh`. Never run `cp1.sh` unless asked. Without permission, report game tests skipped and the merge gate incomplete when required by rule 4.
8. Licence: GPL-3.0-or-later (`LICENSE`). Vendor third-party code only under a GPL-compatible licence and add its notice to `THIRD_PARTY_NOTICES.md` in the same change (`CLAUDE.md`, "Third-party code").

## Deck development shortcuts

Use the [Deck Make targets](TASKS.md#make-targets-for-deck-development) instead of building ad hoc bridge and
log-polling scripts. Run them through `nix develop --command`. The permission and exclusive-access rule above still
applies to every live Deck action.

- Use `make deck-ready MAP=gm_construct MODE=privatewar` before sending Lua to a freshly loaded game; it checks both
  the server and the listen host's client. Use `make deck-map` to change and verify the map in one operation.
- Use `make lua-eval LUA=path/to/probe.lua REALM=server` (or `REALM=client`) for a running game. Use `make deck-assert`
  with a Lua assertion to make a failed probe fail the command.
- Use `make run-game-with-lua LUA=path/to/probe.lua OUT=path/to/stdout.log` for a fresh session. An optional `MARKER`
  ends the run when seen in the fresh console; otherwise the run ends after a bounded timer. Synchronous Lua stdout
  is also written to `OUT`; asynchronous console messages go to its separate console artifact.
- Use `make deck-lua-selftest` and `make deck-run-report RUN=path/to/stdout.log` locally without Deck access.

## Change tracking

Start with [changes/INDEX.md](changes/INDEX.md). Each migrated change has one thematic record in exactly one of
`changes/planned/`, `changes/in-progress/`, `changes/blocked/` or `changes/done/`; its status must match its directory.
On a status change move the record, update its evidence, index and inbound links in the same change. Update blockers
in the record. `done` does not waive gates or imply human acceptance.
Unmigrated work remains in `TASKS.md`, linked from the index; do not infer its status from old phase rows.
Keep mandatory test clauses, checkpoint rules and historical evidence in `TASKS.md` until references and tooling
can be migrated safely. A tracking entry is not authorization to implement, access the Deck or publish.
