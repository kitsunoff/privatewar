# Deck Lua evaluation and fresh-run workflows

Status: `in-progress`

Recorded: 2026-12-04

Owner: Deck tooling. Worktree branch `feat/deck-lua-eval`, initial base `1ff05f8`.

## Scope and checklist

- [x] Provide a Make entry point for the existing Deck launch/restart controls and document readiness separately.
- [x] Evaluate a local Lua file in an already-running server or listen-host client through the existing dev-only bridge;
  return only synchronous `print` and this evaluation's diagnostics, with bounded request/output, timeout and cleanup.
- [x] Implement `run-game-with-lua`: refuse a running game, launch and wait under one lock, run once in the selected
  realm, then stop only the owned session on a finite timer, literal console marker or failure. Preserve scoped stdout
  in the terminal and a new caller-selected or unique local file; keep the separate console and run report available.
- [x] Expose readiness, map selection, read-only status/doctor, a Lua assert alias and local artifact readers through Make.
- [x] Verify evaluator, controls, fresh sessions and artifact handling with deterministic local fixtures through Nix.
- [ ] With fresh approval and confirmation that the Deck is free, verify real server/client evaluation, launcher,
  readiness/map behaviour, marker/timer completion and session ownership, then run the required game gate.

No new network listener, remote entry point, persistent configuration or gameplay contract. The companion console is
not per-invocation stdout; output after the evaluated chunk returns is not captured by `lua-eval`.

## Verification and remaining gate

The evaluator selftest was written first and observed RED (the target script did not yet exist). Under Nix it
subsequently passed, including both realms, exact local source bytes, bounded output, Lua errors, expired requests
and nested lock cancellation. The targeted runner lint, workspace types, agent-guide and Markdown checks also passed.
`nix develop --command make check` passed, including the evaluator, controls, fresh-session lifecycle, and artifact
reader selftests. The local gate initially exposed that its wrapped test command relied on a system `bash` despite
running with a bare `PATH`. The wrapper now includes Bash in its Nix runtime inputs instead of assuming a host
installation.

The fixtures use fake SSH plus LuaJIT stand-ins for engine APIs; they do not verify shared native/Proton DATA
visibility, real client `ConCommand` dispatch or fresh-run process management.

Follow-up: fresh runs now warm up on `gm_construct` before switching to the target map. The offline fixture covers
switching before evaluation, skipping the switch for `gm_construct`, and suppressing evaluation after target readiness
times out. A Steam Deck smoke listed 30 mounted maps from `gm_construct`, then confirmed both realms on
`dm_deconstruct` after the switch and captured `hello` from server Lua. The first run timed out at the default startup
budget; the successful map-switch run used 300 seconds. Broader live smoke coverage and `make test` remain pending.

A subsequent Steam Deck run verified real server evaluation, cross-realm readiness, literal marker completion and
separate synchronous/console artifacts. Launching directly into an unmounted Workshop map failed; the runner's
stock-map bootstrap and locked map switch loaded the installed Workshop target. The opt-in native test wait used a
fresh restoration marker and checked that the gate was idle before evaluating the probe. A stock-map match produced
all 30 frame records without row drops and passed the offline telemetry queries. The runner was idle between fresh
sessions; no deployment was needed. A separate Workshop run reached both realms but timed out before evaluation,
revealing an empty console artifact on readiness failure. Offline regressions now cover the `readiness_stage` report,
up to 1 MiB of verified fresh startup lines, preservation of the original status, and exclusion of old markers. The
failure path has not been rerun on the device.

Client evaluation, native timer completion and the full candidate `make test` gate have not been verified. Keep the
real-device checklist open. The [runtime query guide](../../scripts/deck/runtime-query.md) explains how to consume the
separate artifacts. See also [Make targets for Deck development](../../TASKS.md#make-targets-for-deck-development).
