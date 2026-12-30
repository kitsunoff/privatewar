.PHONY: lint types markdown rules agent-guides check test test-selftest package package-selftest export-selftest
.PHONY: deck-run deck-restart deck-ready deck-map deck-status deck-doctor deck-logs deck-assert deck-run-report
.PHONY: help lua-eval run-game-with-lua deck-lua-selftest lua-eval-selftest run-game-with-lua-selftest
.PHONY: deck-controls-selftest deck-artifact-selftest

REALM ?= server
# Export literal values to the recipe environment, rather than interpolating paths into shell code.
unexport LUA REALM MAP MODE RUN OUT MARKER LOG_KIND
lua-eval deck-assert run-game-with-lua: export PW_MAKE_LUA := $(value LUA)
lua-eval deck-assert run-game-with-lua: export PW_MAKE_REALM := $(value REALM)
deck-ready deck-map: export PW_MAKE_MAP := $(value MAP)
deck-ready deck-map: export PW_MAKE_MODE := $(value MODE)
deck-logs deck-run-report: export PW_MAKE_RUN := $(value RUN)
deck-logs: export PW_MAKE_LOG_KIND := $(value LOG_KIND)
run-game-with-lua: export PW_MAKE_OUT := $(value OUT)
run-game-with-lua: export PW_MAKE_MARKER := $(value MARKER)

.DEFAULT_GOAL := lint

help:
	@printf '%s\n' \
		'make check / make deck-lua-selftest   Local checks (no Deck)' \
		'make deck-run / make deck-restart     Request a launch using the existing Steam controls' \
		'make deck-ready [MAP=... MODE=...]    Wait for the live dev bridge (optional map/gamemode filters)' \
		'make deck-map MAP=... [MODE=...]      Load and wait for a map (optional engine gamemode)' \
		'make deck-status / make deck-doctor   Inspect the authorized Deck' \
		'make lua-eval LUA=... REALM=server|client    Evaluate once in the running game (default: server)' \
		'make deck-assert LUA=... REALM=server|client Same evaluator; a failed Lua assert fails Make' \
		'make run-game-with-lua LUA=... [OUT=... MARKER=...]   Run a fresh game session and save output' \
		'make deck-logs [RUN=... LOG_KIND=logs|console]  Read live logs once or read a saved artifact locally' \
		'make deck-run-report RUN=...          Read a saved fresh-run report locally' \
		'See TASKS.md: Dev loop on the Steam Deck. Run through nix develop --command.'

# Quality gates (same scripts as nix flake check and the git hooks).
lint:
	bash scripts/check/lint.sh

types:
	bash scripts/check/types.sh

markdown:
	bash scripts/check/markdown.sh

# File and function size limits, no net.WriteTable (DESIGN.md global rules 3 and 4).
rules:
	bash scripts/check/rules.sh

agent-guides:
	bash scripts/check/agent-guides.sh
	bash scripts/check/agent-guides-selftest.sh

check: lint types markdown rules agent-guides
	bash scripts/check/pre-commit-selftest.sh
	bash scripts/check/selftest.sh
	bash scripts/package/selftest.sh
	bash scripts/deck/publish-selftest.sh
	bash scripts/export/selftest.sh
	$(MAKE) --no-print-directory deck-lua-selftest

# GLuaTest in the real game on the Steam Deck (scripts/deck/test.sh).
test:
	bash scripts/deck/test.sh

# Proves that a failing case makes the test run fail.
test-selftest:
	bash scripts/deck/test.sh --expect-failure

# Local Workshop build into dist/ (T-10.2); never uploads. See docs/packaging.md.
package:
	bash scripts/package/build.sh

# Builds into a temp dir and asserts the exclusions hold.
package-selftest:
	bash scripts/package/selftest.sh

# Proves that the public export verify step rejects Cyrillic, scrub terms, local-only paths and private files.
export-selftest:
	bash scripts/export/selftest.sh

# Authorized Deck workflows; invoke through the Nix dev shell.
deck-run:
	@PW_DECK_LOCK=1 bash scripts/deck/run.sh

deck-restart:
	@PW_DECK_LOCK=1 bash scripts/deck/run.sh --restart

deck-ready:
	@set --; \
		if [ -n "$${PW_MAKE_MAP}" ]; then set -- "$$@" --map "$${PW_MAKE_MAP}"; fi; \
		if [ -n "$${PW_MAKE_MODE}" ]; then set -- "$$@" --mode "$${PW_MAKE_MODE}"; fi; \
		bash scripts/deck/ready.sh "$$@"

deck-map:
	@set -- "$${PW_MAKE_MAP}"; \
		if [ -n "$${PW_MAKE_MODE}" ]; then set -- "$$@" "$${PW_MAKE_MODE}"; fi; \
		bash scripts/deck/map.sh "$$@"

deck-status:
	@bash scripts/deck/status.sh

deck-doctor:
	@bash scripts/deck/doctor.sh

deck-logs:
	@if [ -n "$${PW_MAKE_RUN}" ]; then \
		case "$${PW_MAKE_LOG_KIND:-logs}" in \
			logs|console) bash scripts/deck/run-artifact.sh "$${PW_MAKE_LOG_KIND:-logs}" "$${PW_MAKE_RUN}" ;; \
			*) printf '%s\n' 'deck-logs: LOG_KIND must be logs or console' >&2; exit 2 ;; \
		esac; \
	else \
		bash scripts/deck/logs.sh --once; \
	fi

deck-run-report:
	@bash scripts/deck/run-artifact.sh report "$${PW_MAKE_RUN}"

lua-eval deck-assert:
	@bash scripts/deck/lua-eval.sh "$${PW_MAKE_LUA}" "$${PW_MAKE_REALM}"

run-game-with-lua:
	@PW_GAME_LUA_OUTPUT="$${PW_MAKE_OUT:-$${PW_GAME_LUA_OUTPUT:-}}" \
		PW_GAME_LUA_MARKER="$${PW_MAKE_MARKER:-$${PW_GAME_LUA_MARKER:-}}" \
		bash scripts/deck/run-game-with-lua.sh "$${PW_MAKE_LUA}" "$${PW_MAKE_REALM}"

deck-lua-selftest: lua-eval-selftest run-game-with-lua-selftest deck-controls-selftest deck-artifact-selftest
	@luajit tests/gates/runtime-sample.lua
	@luajit tests/gates/hp-capture.lua
	@luajit tests/gates/potato-pose.lua
	@bash scripts/deck/runtime-schema-selftest.sh
	@bash scripts/deck/runtime-query-selftest.sh
	@bash scripts/deck/runtime-anomalies-selftest.sh
	@bash scripts/deck/hp-query-selftest.sh

lua-eval-selftest:
	@bash scripts/deck/lua-eval-selftest.sh

run-game-with-lua-selftest:
	@bash scripts/deck/run-game-with-lua-selftest.sh

deck-controls-selftest:
	@bash scripts/deck/deck-controls-selftest.sh

deck-artifact-selftest:
	@bash scripts/deck/run-artifact-selftest.sh
