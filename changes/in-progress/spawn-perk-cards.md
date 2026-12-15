# Perk cards on spawn

Status: `in-progress`

Recorded: 2026-12-10

Approval (2026-12-10): the maintainer approved every design change proposed in this record and the recommended
default of every open question. This approves implementation; push, PR, merge to `main` and publication still need
separate approval.

Paths without a prefix are relative to `addons/privatewar/lua/privatewar/`; references taken at `c0c9502`.

Implementation revision: the maintainer approved a compact owner-only `pw_loadout_spawn_perks` message on `LIVE`
spawn. The existing class state contains picks, not the actual granted perks and wildcards; the separate message
keeps the class-state wire and older clients' editor state unchanged.

## 1. User request

- [ ] Recorded (translated, 2026-12-09): on spawn, show squares with text on the right side of the HUD listing the
  perks of the loadout; they disappear after 3 seconds, as in Call of Duty.

## 2. Maintainer decisions (2026-12-09)

1. Perk icons: an optional `PERK.Icon` (material path); without it a monogram badge (as mode badges,
   `10-frontend.md` d.10), for example "GH" for Ghost.
2. Placement revision: a column directly above the right-edge killstreak HUD, separated by a small gap.
   If killstreaks are hidden or absent, keep their standard column position as the anchor.
3. Each row: square (icon or monogram) and the perk name, grouped by perk group (1, 2, 3), a short stagger on
   appearance, fade out after 3 seconds. No description.
4. Shown on every spawn during `LIVE`. Wildcards of the loadout are shown too.
5. Only the layout pattern is taken from the reference; the look is ours (`10-frontend.md` d.12).

## 3. Design changes requiring approval

- [x] **D-PC1, `design/09-hud.md` d.2 overlay list** gains:

```diff
+     - user-approved 2026-12-09: on every spawn during `LIVE`, a perk column directly above the right-edge
+       killstreak HUD, with a small gap. Without a visible killstreak column, use its standard on-screen position.
+       Show one row per perk (icon or monogram badge and name) and per wildcard, grouped by perk group. Use an
+       overflow row when space runs out. Stagger entry and fade out after 3 s (setting `hud.perkcards`, default on,
+       duration 3 s).
```

- [x] **D-PC2, `docs/api/perks.md`:** optional `PERK.Icon` (string, material path) and `WILDCARD.Icon`; absent means
  a monogram badge from the name initials. Additive, no `PW.API` bump (`01-extensibility.md` d.14).

## 4. Shape

- [ ] Pure layout in `modules/hud/sh_perkcards.lua`: `_PerkCardRows(perks, wildcards, defs)` (order, monograms,
  grouping) and `_PerkCardAlpha(elapsed, index, timing)` (stagger, hold, fade).
- [ ] HUD element `hud/perk_cards.lua`: `Phases = { "LIVE" }`, starts from the local player's owner-only spawn
  snapshot, caches strings and materials per spawn, allocates nothing per frame.
- [ ] Settings: `hud.perkcards` (bool, default on), `hud.perkcardstime` (seconds, default 3), client settings.
- [x] Vertical anchor: above this frame's `hud/streaks.lua` bounds, including status lines; fall back to the
  standard streak column. Keep rows in the viewport and count hidden entries in a final overflow row.
- [x] Snapshot limits are presentation-only: keep the first 32 encodable IDs of each kind (at most 128 bytes
  each), omit entries outside those limits, and send an empty owner snapshot when none can be shown.

## 5. Files

| File | Change |
| --- | --- |
| `modules/hud/sh_perkcards.lua` | New, pure |
| `hud/perk_cards.lua` | New HUD element |
| `types/perks.lua`, `docs/api/perks.md` | `Icon` field |
| `addons/privatewar/lua/tests/privatewar/hud_perkcards.lua` | Tests |

## 6. Steps (TDD)

- [x] Tests for rows and alpha timing; implement the pure helpers.
- [x] HUD element; client settings; docs.
- [ ] Deck screenshot at 1280x800 and 1920x1080 with three perks and a wildcard.

## 7. Mandatory test cases

- [ ] Rows sorted by group, then the loadout order; wildcards after perks.
- [ ] Monogram from the name ("Flak Jacket" gives "FJ", single word gives two letters), `Icon` wins when valid.
- [ ] Alpha: row N starts after N stagger steps, holds, reaches 0 at the configured duration; never negative.
- [ ] No rows for an empty loadout; the element draws nothing outside `LIVE` and after the fade.
- [ ] Setting off: nothing drawn.
- [ ] Anchor follows the current streak column at each HUD scale, with the stock position as a fallback.
- [ ] Excess rows are summarized on screen; the last visible row holds at full opacity even at 0.5 s.

## 8. Open questions

Approved defaults: stagger and entry fade of 0.08 s per row, exit fade of 0.4 s at the end of the shared duration.

## 9. Gates

`make check`, `make test`; human look on the Deck (CP: HUD readability above the streak HUD).

RED: the four initial `PW spawn perk cards` cases failed as intended before implementation. The complete Deck
suite timed out at 180 seconds; the four individual failures were confirmed in the console log.

Local `nix develop --command make check` passed with both features present: 695 Lua files in the rules gate,
151 Markdown files with zero issues, and the tooling self-tests.

Locked GLuaTest on `f81679935dcb135c0aef722f0793ea4633e3f4b9`: 2751 passed, 0 failed, 1 skipped after
one restart. The first attempt timed out at 480 seconds in support-device counterplay after entering `PREMATCH`;
the captured tail did not show the explicit reliable-overflow message. These are historical results, not verification of
this integration branch. Manual screenshots, acceptance and the current game gate remain open.
