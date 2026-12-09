# Perk cards on spawn

Status: `planned`  
Recorded: 2026-12-10

Approval (2026-12-10): the maintainer approved every design change proposed in this record and the recommended
default of every open question. This approves implementation; push, PR, merge to `main` and publication still need
separate approval.

Tracking, not authorization: section 3 needs the maintainer's approval. Paths without a prefix are relative to
`addons/privatewar/lua/privatewar/`; references taken at `c0c9502`.

## 1. User request

- [ ] Recorded (translated, 2026-12-09): on spawn, show squares with text on the right side of the HUD listing the
  perks of the loadout; they disappear after 3 seconds, as in Call of Duty.

## 2. Maintainer decisions (2026-12-09)

1. Perk icons: an optional `PERK.Icon` (material path); without it a monogram badge (as mode badges,
   `10-frontend.md` d.10), for example "GH" for Ghost.
2. Placement: a column above the bottom-right weapon and equipment block (the classic genre layout; the agent's
   recollection of CoD4/MW2/BO1, not verified against a source). If active stim effects are drawn at that moment, the
   perk column sits above them.
3. Each row: square (icon or monogram) and the perk name, grouped by perk group (1, 2, 3), a short stagger on
   appearance, fade out after 3 seconds. No description.
4. Shown on every spawn during `LIVE`. Wildcards of the loadout are shown too.
5. Only the layout pattern is taken from the reference; the look is ours (`10-frontend.md` d.12).

## 3. Design changes requiring approval

- [ ] **D-PC1, `design/09-hud.md` d.2 overlay list** gains:

```diff
+     - user-approved 2026-12-09: on every spawn during `LIVE`, a perk column above the bottom-right weapon and
+       equipment lines: one row per perk (icon or monogram badge and name) and per wildcard, grouped by perk
+       group, staggered in, faded out after 3 s (setting `hud.perkcards`, default on, duration 3 s).
```

- [ ] **D-PC2, `docs/api/perks.md`:** optional `PERK.Icon` (string, material path) and `WILDCARD.Icon`; absent means
  a monogram badge from the name initials. Additive, no `PW.API` bump (`01-extensibility.md` d.14).

## 4. Shape

- [ ] Pure layout in `modules/hud/sh_perkcards.lua`: `_PerkCardRows(perks, wildcards, defs)` (order, monograms,
  grouping) and `_PerkCardAlpha(elapsed, index, timing)` (stagger, hold, fade).
- [ ] HUD element `hud/perk_cards.lua`: `Phases = { "LIVE" }`, starts on the local player's spawn, reads the equipped
  perks already networked for the loadout (no new net traffic), caches strings and materials per spawn, allocates
  nothing per frame.
- [ ] Settings: `hud.perkcards` (bool, default on), `hud.perkcardstime` (seconds, default 3), client settings.
- [ ] Vertical anchor: above `hud/equipment.lua` lines (design units, `PW.HUD.S`); move up when `hud/vitals.lua`
  stim effects are visible.

## 5. Files

| File | Change |
| --- | --- |
| `modules/hud/sh_perkcards.lua` | New, pure |
| `hud/perk_cards.lua` | New HUD element |
| `types/perks.lua`, `docs/api/perks.md` | `Icon` field |
| `addons/privatewar/lua/tests/privatewar/hud_perkcards.lua` | Tests |

## 6. Steps (TDD)

- [ ] Tests for rows and alpha timing; implement the pure helpers.
- [ ] HUD element; client settings; docs.
- [ ] Deck screenshot at 1280x800 and 1920x1080 with three perks and a wildcard.

## 7. Mandatory test cases

- [ ] Rows sorted by group, then the loadout order; wildcards after perks.
- [ ] Monogram from the name ("Flak Jacket" gives "FJ", single word gives two letters), `Icon` wins when valid.
- [ ] Alpha: row N starts after N stagger steps, holds, reaches 0 at the configured duration; never negative.
- [ ] No rows for an empty loadout; the element draws nothing outside `LIVE` and after the fade.
- [ ] Setting off: nothing drawn.

## 8. Open questions

None blocking. Default stagger 0.08 s per row and fade 0.4 s are the agent's proposal.

## 9. Gates

`make check`, `make test`; human look on the Deck (CP: HUD readability with stims active).
