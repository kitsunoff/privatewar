# Match intro freeze with map, mode and side

Status: `in-progress`

Recorded: 2026-12-10

Approval (2026-12-10): the maintainer approved every design change proposed in this record and the recommended
default of every open question. This approves implementation; push, PR, merge to `main` and publication still need
separate approval.

## Current integration

> The intro now places participants on safe spawn points during the final countdown in supported modes. Prepared
> players and bots stay locked until `LIVE`; the transition activates that first life rather than respawning it.
> The maintainer accepted the earlier standalone staging playtest. The combined build has not been run in the game.

## Historical lifecycle correction (2026-12-10)

The maintainer moved the intro to `PREMATCH`: the last five seconds of the existing countdown by default,
not another countdown. The lobby yields to the engine's current map view without spawning playable bodies early.
The world starts grayscale and returns smoothly to color; HUD and lobby UI are not graded. The start/end
notifications retain their names and round 1 payload. There is no shared later-round freeze; mode-specific
intermissions, such as S&D, keep their existing rules and spawn order.

The prior LIVE and later-round design and its test evidence below are historical; they do not verify the
correction based on `635485a`. See the [current timing and compatibility contract](../../docs/api/modes.md#match-intro-notifications).
The local `nix develop --command make check` passed (lint, type checks, 151 Markdown and 692 Lua files,
agent guidance and gate self-tests); `ac406bb` passed all four commit hooks. Game RED/GREEN and the visual
checkpoint are pending; the correction was not run on the Deck. Verify the engine view, frozen controls, single
countdown and ungraded HUD on a same-map start and a map change before accepting the visual result.

Paths without a prefix are relative to `addons/privatewar/lua/privatewar/`; original references below were taken
at `c0c9502`.

## 1. User request

- [ ] Recorded (translated, 2026-12-09): at match start, a 5-second freeze with a card showing the map, the mode and
  your side, as in current Call of Duty.

## 2. Current state

- `PREMATCH` waits for every player and runs a 10 s countdown while the lobby screen is shown
  (`design/00-core.md` d.5, `modules/lobby_ui/sh_flow.lua`). On `LIVE` players move at once.
- Before this change Search and Destroy engine-froze players during intermission (`PW_RoundEnd`) and released
  them in `AdmitRoster` before the next spawn. There was no independent timed freeze after preparation.

## 3. Maintainer decisions (2026-12-09)

1. At the start of `LIVE`: **5 s freeze** with a full card: map name (large), mode (`MODE.Name` and badge), the
   player's side (team name and colour; Attack/Defend in SnD and other attack/defence modes), a countdown.
2. Each following round in round modes: **3 s freeze** with "Round N · Attack/Defend".
3. FFA shows "Free for all" instead of a side.
4. Both durations are module settings per the usual module settings scheme (`01-extensibility.md` d.17), defaults
   5 and 3.
5. During the freeze: no movement and no firing, looking around allowed; bots are frozen too.
6. The match timer starts after the freeze (the freeze does not consume match time).
7. Only the genre pattern is taken; the look is ours (`10-frontend.md` d.12).

## 4. Approved design changes

- [x] **D-IF1, `design/00-core.md` d.1 phase table, `LIVE` row:**

```diff
-   | `LIVE` | ... |
+   | `LIVE` | Starts with an intro freeze (`match.introfreeze`, default 5 s; 0 disables): players and bots cannot
+   move or fire, the intro card is shown; the mode's time limit starts when the freeze ends. Round modes apply
+   `match.roundfreeze` (default 3 s) at every later round start. ... |
```

- [x] **D-IF2, `design/09-hud.md` d.2:** the intro card overlay (map, mode, side, countdown; round banner).
- [x] **D-IF3, `docs/api/modes.md`:** optional `MODE:IntroSide(ply) -> string?` (for example "Attack"), and the
  notifications `PW_IntroFreezeStart(duration, round)` / `PW_IntroFreezeEnd(round)`. Additive.

## 5. Shape

- The `match` module publishes `pw_freeze_end` at `LIVE` entry and on `PW_RoundPrepared` for rounds after the first.
  `StartCommand` and `SetupMove` block firing and movement without changing view angles. Bots share the deadline;
  their input writer reapplies the command mask after writing its intent, independent of hook order. The server
  also refuses new equipment uses and streak activations before spending inventory: both can bypass user commands.
  Existing effects, spawn equipment and post-intro balance are unchanged.
- Mode time limits use the shared gameplay clock origin `PW.MatchRules.PlayAt`. Clients compute the intro
  countdown from the deadline and hold the mode clocks at their starting values until play begins.
- Search and Destroy keeps its existing no-combat intermission; roster admission releases its engine freeze
  before `PW_RoundPrepared` opens the one timed intro for the next round.
- `hud/match_intro.lua` draws text from the pure model in `modules/match/sh_intro.lua`. The map display name
  comes from map metadata when present, otherwise from the prettified BSP name. The client accepts a mode-specific
  side label only when its replicated deadline, round and local team match the world state; otherwise it draws
  the public team name. The world deadline and round remain separate world NW2 values; their delivery under
  packet loss has not been measured.

## 6. Files

| File | Change |
| --- | --- |
| `modules/match/{shared,init,cl_init,sh_intro}.lua` | Shared freeze logic, settings owner, server lifecycle and client card model |
| `hud/match_intro.lua` | New HUD element |
| `modes/round_base.lua`, `modes/snd.lua` | Round clock, side labels and no double freeze |
| Continuous mode time limit code | TDM, inherited FFA, Domination, Hardpoint and Kill Confirmed use the same clock helper |
| Optional Infection mode and HUD | Its existing 120 s clock uses the shared round origin, with no change to round rules |
| `docs/api/modes.md`, `types/match_intro.lua` | Contract and LuaCATS types |

## 7. Steps (TDD)

- [x] Pure tests and implementation for intro lines, side resolution and timing.
- [x] Server command lock, release and independent zero-setting tests.
- [x] Time limit offset and round-handoff tests.
- [x] HUD element.
- [ ] Deck screenshots and human acceptance.

## 8. Mandatory test cases

- [x] Entering `LIVE` freezes every living player and bot for `match.introfreeze` seconds, then releases all.
- [x] Firing and movement are blocked during the freeze; view angles change.
- [x] The mode time limit ends `introfreeze` seconds later than without the freeze.
- [x] Round 2+ in a round mode freezes for `match.roundfreeze`; SnD does not freeze twice.
- [x] A player joining during the freeze is frozen until the same end time (shared policy and native late nextbot).
- [x] FFA side text is "Free for all"; team modes show the team name; SnD shows Attack/Defend.
- [x] Settings 0 disable each freeze.

## 9. Gates

Required gates: `nix develop --command make check` and `nix develop --command make test`.

- RED: the first Deck invocation stopped before deploying or running GLuaTest because `DECK_HOST` was not configured
  in the isolated worktree's shell (exit 2). This is not a RED test result.
- The stock GLuaTest and Deck runner have no targeted test filter. The later regressions were written first but were
  not run on an intentionally old deployment.
- `make check` on code and tests through `a7d7476`: exit 0. Lint, LuaLS, Markdown (151 files, 0 issues), rules (692 Lua files), agent guides and
  all gate self-tests passed.
- Deck retry on `326033d`: the first readiness probe timed out (240 s); the locked doctor confirmed connectivity
  but no running game. One locked launch and readiness retry succeeded. The full suite with `PW_TEST_TIMEOUT=480`
  passed (2743 passed, 0 failed, 1 skipped; exit 0). This result predates the optional Infection clock follow-up.
- First full run on `a7d7476`: the intro, S&D handoff, Infection clock, equipment and airstrike cases each
  reported PASS. The runner never produced a final summary: 480 s timeout (script exit 124, Make exit 2), after
  `Client 0 overflowed reliable channel` disconnected the listen host in support native counterplay at
  `LOBBY → PREMATCH`.
- Final run on the same `a7d7476` after one locked restart and a successful server/client readiness check:
  `nix develop --command make test` with `PW_TEST_TIMEOUT=480` and shell `pipefail`: 2748 passed, 0 failed,
  1 skipped; exit 0. No code or test changes were made between the two deployments.
- Automated coverage: `match_intro.lua` covers settings, card lines and side selection, command masking,
  clock boundaries, independent zero settings and eligibility at the shared deadline. `match_intro_smoke.lua`
  exercises a real TDM start and a late nextbot's movement, fire and view. The S&D native input suite exercises
  the intermission-to-intro handoff with a real bot; the Infection fixture reaches round two and checks both deadlines.
  Equipment and streak cases exercise off-command activation before and at the intro deadline.
- Human checkpoint: full card and round-banner screenshots, freeze feel and bots not acting early.
