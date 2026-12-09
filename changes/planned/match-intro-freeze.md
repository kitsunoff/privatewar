# Match intro freeze with map, mode and side

Status: `planned`  
Recorded: 2026-12-10

Approval (2026-12-10): the maintainer approved every design change proposed in this record and the recommended
default of every open question. This approves implementation; push, PR, merge to `main` and publication still need
separate approval.

Tracking, not authorization: section 3 needs approval. Paths without a prefix are relative to
`addons/privatewar/lua/privatewar/`; references taken at `c0c9502`.

## 1. User request

- [ ] Recorded (translated, 2026-12-09): at match start, a 5-second freeze with a card showing the map, the mode and
  your side, as in current Call of Duty.

## 2. Current state

- `PREMATCH` waits for every player and runs a 10 s countdown while the lobby screen is shown
  (`design/00-core.md` d.5, `modules/lobby_ui/sh_flow.lua`). On `LIVE` players move at once.
- Round modes already freeze players during preparation in Search and Destroy (`modes/snd.lua`, `ply:Freeze`),
  through `round_base` `_Prepare` / `PrepareRound` and `PW_RoundPrepared`.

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

## 4. Design changes requiring approval

- [ ] **D-IF1, `design/00-core.md` d.1 phase table, `LIVE` row:**

```diff
-   | `LIVE` | ... |
+   | `LIVE` | Starts with an intro freeze (`match.introfreeze`, default 5 s; 0 disables): players and bots cannot
+   move or fire, the intro card is shown; the mode's time limit starts when the freeze ends. Round modes apply
+   `match.roundfreeze` (default 3 s) at every later round start. ... |
```

- [ ] **D-IF2, `design/09-hud.md` d.2:** the intro card overlay (map, mode, side, countdown; round banner).
- [ ] **D-IF3, `docs/api/modes.md`:** optional `MODE:IntroSide(ply) -> string?` (for example "Attack"), and the
  notifications `PW_IntroFreezeStart(duration, round)` / `PW_IntroFreezeEnd(round)`. Additive.

## 5. Shape

- [ ] Server: module `match_intro` (new) or inside `match_rules`: on `LIVE` entry and on `PW_RoundPrepared` for
  rounds > 1, set NW2 `pw_freeze_end` (`CurTime()` based, no tick traffic, `00-core.md` d.10 style), block movement
  in `SetupMove`/`StartCommand` and firing in `PW_CanFire`-style question or `StartCommand` button masking; bots go
  through the same `StartCommand` path.
- [ ] Mode time limit offset: modes read the freeze end as their start time (one shared helper, not per mode).
- [ ] Reconcile with SnD's own preparation freeze: SnD keeps its prep; the round banner is shown, no double freeze.
- [ ] Client HUD element `hud/match_intro.lua`: pure layout in `modules/hud/sh_intro.lua` (`_IntroLines(map, mode,
  side, round)`); map display name from map data if present, else the BSP name prettified.

## 6. Files

| File | Change |
| --- | --- |
| `modules/match_intro/{shared,init,cl_init,sh_intro}.lua` | New |
| `hud/match_intro.lua` | New HUD element |
| `modes/round_base.lua`, `modes/snd.lua` | Round freeze hook-up, no double freeze |
| Mode time limit code (`tdm`, `dom`, `hardpoint`, `kc`, `ffa`) | Start after freeze through one helper |
| `docs/api/modes.md`, `types/modes.lua` | Contract |

## 7. Steps (TDD)

- [ ] Pure tests for intro lines, side resolution and timing; implement.
- [ ] Server freeze tests (movement and fire blocked for players and bots, released at the end, setting 0 disables).
- [ ] Time limit offset tests; round banner tests in a round mode.
- [ ] HUD element; Deck screenshots.

## 8. Mandatory test cases

- [ ] Entering `LIVE` freezes every living player and bot for `match.introfreeze` seconds, then releases all.
- [ ] Firing and movement are blocked during the freeze; view angles change.
- [ ] The mode time limit ends `introfreeze` seconds later than without the freeze.
- [ ] Round 2+ in a round mode freezes for `match.roundfreeze`; SnD does not freeze twice.
- [ ] A player joining during the freeze is frozen until the same end time.
- [ ] FFA side text is "Free for all"; team modes show the team name; SnD shows Attack/Defend.
- [ ] Settings 0 disable each freeze.

## 9. Gates

`make check`, `make test`; human checkpoint (feel of the freeze, bots not acting early).
