# Weapon base and class name on weapon cards

Status: `planned`  
Recorded: 2026-12-10

Approval (2026-12-10): the maintainer approved every design change proposed in this record and the recommended
default of every open question. This approves implementation; push, PR, merge to `main` and publication still need
separate approval.

Tracking, not authorization. Paths without a prefix are relative to `addons/privatewar/lua/privatewar/`; references
taken at `c0c9502`.

## 1. User request

- [ ] Recorded (translated, 2026-12-09): in the weapon lists of the loadout builder, write the weapon's technical name
  in a barely visible font in the bottom-right corner of the card, because it is hard to tell which weapon pack a gun
  comes from.

## 2. Maintainer decisions (2026-12-09)

1. Shown **everywhere** a weapon card appears (class editor picker, gunsmith, store, progress).
2. Format: `<BASE> · <class>`, for example `ARC9 · arc9_eft_ak74`; the base comes from the weapon adapter.
3. Small font, `text_muted` with reduced alpha; long class names are shortened from the start with an ellipsis,
   keeping the prefix and the tail readable (proposed: keep the first 10 and last 14 bytes, UTF-8 safe).

## 3. Design changes requiring approval

- [ ] **D-WL1, `design/10-frontend.md`** new note under d.13 (or a new decision):

```diff
+15. **Weapon source label** (user-approved 2026-12-09). Every weapon card shows `<BASE> · <class>` in the bottom-right
+    corner in the `small` font, `text_muted` at reduced alpha. `<BASE>` is the claiming adapter's `Short` (fallback:
+    the adapter id upper-cased); weapons without an adapter show `SWEP · <class>`.
```

- [ ] **D-WL2, `docs/api/adapter.md`:** optional `ADAPTER.Short` (string, at most 8 bytes) used as the base label.
  The ARC9, TFA and MW Base adapters set `ARC9`, `TFA`, `MW`. Additive.

## 4. Shape

- [ ] Pure `PW.UI.WeaponSource(class) -> string` in `modules/ui_kit/sh_weapon_source.lua` (adapter lookup through the
  existing adapter registry, label cache per class, middle ellipsis helper `_Ellipsize(text, maxBytes)`).
- [ ] `PWCard` (`modules/ui_kit/cl_cards.lua`) gains an optional `SetFootnote(text)` painted bottom-right; weapon
  cards set it where they are built: `screens/loadout_editor.lua`, `screens/loadout_gunsmith.lua`,
  `screens/store_home.lua`, `screens/store_bundle.lua`, `screens/progress_home.lua` (through `modules/ui_kit/sh_progress.lua`).
- [ ] No per-frame allocation: the footnote string is built once per card.

## 5. Steps (TDD)

- [ ] Tests for `WeaponSource` and `_Ellipsize`; implement.
- [ ] `PWCard:SetFootnote`; wire every weapon card site; adapters set `Short`.
- [ ] Deck screenshots of the editor and gunsmith with ARC9, TFA and MW weapons.

## 6. Mandatory test cases

- [ ] ARC9/TFA/MW weapons give `ARC9 · …`, `TFA · …`, `MW · …`; an HL2 weapon gives `SWEP · weapon_ar2`.
- [ ] An adapter without `Short` uses its id upper-cased.
- [ ] `_Ellipsize` keeps byte limits, never splits a UTF-8 sequence, returns short input unchanged.
- [ ] The label is cached (one adapter lookup per class).

## 7. Gates

`make check`, `make test`; Deck screenshot review.
