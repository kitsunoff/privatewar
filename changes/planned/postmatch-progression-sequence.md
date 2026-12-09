# Postmatch progression sequence: level, unlocks, weapon bars

Status: `planned`  
Recorded: 2026-12-10

Approval (2026-12-10): the maintainer approved every design change proposed in this record and the recommended
default of every open question. This approves implementation; push, PR, merge to `main` and publication still need
separate approval.

Tracking, not authorization: section 3 needs approval. Paths without a prefix are relative to
`addons/privatewar/lua/privatewar/`; references taken at `c0c9502`.

## 1. User request

- [ ] Recorded (translated, 2026-12-09): refactor the postmatch screens: screens with progress bars for the player
  level, an animation celebrating each unlock, and weapon progress bars.

## 2. Current state (studied 2026-12-09)

- One screen, `screens/postmatch.lua` (tab SUMMARY of the postmatch root, `modules/ui_kit/cl_postmatch.lua`): left the
  result banner and the scoreboard; right the "YOUR MATCH" card with an animated level bar (`pm.LevelSteps`,
  `pm.BarAt` in `modules/ui_kit/sh_postmatch.lua`) and a LEVEL UP badge, then three `PWInfoCard`s: XP by source,
  "Levels and unlocks", medals.
- Unlocks and weapon levels are **plain text rows** in one info card ("AK-74 · LVL 7 (+1)", "Ghost · Perk"), capped at
  5 rows plus "And N more". No bars, icons or animation.
- The server summary (`PW.ProgressionSummary`, `types/progression_storage.lua`) lists only weapons that **gained a
  level**, with levels before/after and no XP inside the level. A weapon that gained XP without a level is absent.

## 3. Maintainer decisions (2026-12-09)

1. An automatic sequence of steps after the match:
   1. **Player level:** large XP bar with the XP by source; a level-up animation; each unlock of that level as an
      "UNLOCKED" card (icon or monogram, name, kind), one at a time.
   2. **Weapons:** a progress bar per weapon used in the match (not only those that levelled), with that weapon's
      unlocks (attachments, camos) as cards on level-up.
   3. **Challenges and pass:** weekly and active pass progress (pass part only when the passes module is present).
2. Steps advance automatically; Enter finishes the current animation, then advances; Esc skips to the end.
3. After the sequence, the **current summary screen stays** as the final overview (result, scoreboard, medals as a
   text row).
4. Total time is capped so `VOTE` is not delayed (proposed cap: within the existing `POSTMATCH` duration).
5. Rules kept: no near-miss wording (`06-progression.md` d.10), every XP source visible.

## 4. Design changes requiring approval

- [ ] **D-PM1, `design/06-progression.md` d.5 / d.10 summary:**

```diff
-   - At match end the client receives a summary (XP earned, levels gained) for the `POSTMATCH` screen.
+   - At match end the client receives a summary (XP earned, levels gained, and for every weapon used in the
+     match its weapon XP before and after and the XP needed for its next level) for the `POSTMATCH` screens.
```

- [ ] **D-PM2, `design/10-frontend.md` d.1 POSTMATCH:**

```diff
 POSTMATCH
-├── result + scoreboard
-├── XP / unlocks summary
+├── progression sequence   level + unlock cards → weapon bars + unlock cards → challenges / pass (auto, skippable)
+├── result + scoreboard + XP / unlocks summary (final overview)
 └── VOTE                      (map + mode cards)
```

## 5. Shape

- [ ] Protocol: extend `pw_progression_summary` with `weaponsUsed = { { class, xpBefore, xpAfter, levelBefore,
  levelAfter, need } }` (bounded count, sorted by XP gained). Version the message; older clients ignore the extension.
- [ ] Pure sequencing in `modules/ui_kit/sh_postmatch_seq.lua`: `_BuildSequence(summary, unlocks, challenges, pass)`
  returns ordered steps; `_StepAt(steps, elapsed, timing, skips)` returns the current step, its progress and which
  unlock card is shown. Reuse `pm.LevelSteps` and `pm.BarAt` for bars.
- [ ] Unlock cards: kind label and display name from the existing `pm.UnlockLines` namer; icon from the item
  (`PERK.Icon`, card material, weapon icon), else a monogram.
- [ ] Screen `screens/postmatch_sequence.lua` pushed before `postmatch.lua` by `cl_postmatch.lua`; the existing
  summary stays the root's final screen.
- [ ] Weapons bar list: up to 6 weapons by XP gained; the rest summarized in the final overview.

## 6. Files

| File | Change |
| --- | --- |
| `modules/progression/init.lua`, `cl_init.lua`, wire helpers | Summary extension |
| `types/progression_storage.lua` | `weaponsUsed` type |
| `modules/ui_kit/sh_postmatch_seq.lua` | New, pure |
| `screens/postmatch_sequence.lua` | New screen |
| `modules/ui_kit/cl_postmatch.lua` | Open order: sequence, then summary |
| `screens/postmatch.lua` | Keep; drop the duplicated weapon rows if shown in the sequence (decide in review) |

## 7. Steps (TDD)

- [ ] Summary extension tests (bounds, ordering, weapons without a level-up included); implement.
- [ ] Sequence builder and timing tests; implement.
- [ ] Screen; skip/advance input; Deck screenshots of each step.

## 8. Mandatory test cases

- [ ] A weapon that gained XP without a level appears with a bar from `xpBefore/need` to `xpAfter/need`.
- [ ] Multi-level gains produce one bar step per level (reuse of `LevelSteps`), with unlock cards at the right level.
- [ ] Enter during an animation completes it; Enter again advances; Esc jumps to the final overview.
- [ ] The whole sequence fits the timing cap; with no XP and no unlocks the sequence is skipped.
- [ ] Without the passes module the pass step is absent; without challenges the challenges step is absent.
- [ ] No string produced by the sequence matches `pm.NearMiss`.
- [ ] Older summary payload (no extension) still renders the level step and the final overview.

## 9. Gates

`make check`, `make test`; human checkpoint on the Deck (pace, readability at 1280x800).

## Related

- [Battle passes](battle-passes.md): pass step.
- [Progression rebalance](../done/progression-rebalance.md): d.10 summary rules.
