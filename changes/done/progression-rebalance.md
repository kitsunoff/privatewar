# Progression rebalance: pacing, attachment spread and long tail

Status: `done`

Recorded: 2026-11-22
Updated: 2026-11-29 (accepted by the maintainer as it stands; further tuning is future work)

## Closure (2026-11-29)

Steps 1, 2, 3a and 3b are in `main` (PR #17). After the 2026-11-29 playtest the maintainer accepted the rebalance
as it stands for now and expects to rebalance again later; that future tuning needs its own record.

- The "Interpretations awaiting maintainer confirmation" below ship as implemented.
- The mandatory-case rewordings for T-4.9 and T-11.7 below were **not** approved: the old wording stays
  authoritative in `TASKS.md` and the old cases keep passing through the legacy paths.
- Human checkpoints: accepted as a whole from the playtest; the three checkpoint items were not signed off one by one.

## Goal and scope

Rebalance account levels, weapon levels and unlock distribution so progression sits between two failure modes the
maintainer named: the "Forza Horizon problem" (a reward flood where nothing feels earned) and the "WoW 1x server" (so
slow that players quit first). Target audience: solo or 2–4 friends against bots, often short Steam Deck sessions,
free, no monetization, no FOMO.

In scope: account XP curve and level count, weapon XP curve and level cap, the automatic attachment and weapon spread
(`autounlock`), a long tail after the core unlocks, catch-up bonuses, local pacing telemetry and a pure pacing
simulation. Out of scope (separate records, built on `unlock-entitlements` and `weekly-challenges`): weapon camo
challenges, a season pass framework.

The maintainer answered every question on 2026-11-28; the answers are in "Decisions" and are approvals, including
the rewrite of `design/06-progression.md` (Q13), which is done in the same change set. The record is tracking, not
authorization to implement, access the Deck or publish. Implementation follows "Step plan".

## Research

- [notes/34](../../notes/34-progression-psychology.md): psychology of reward pacing (goal gradient, hedonic
  adaptation, SDT/PENS, crowding-out, FOMO, stopping points).
- [notes/35](../../notes/35-progression-industry-practice.md): GDC talks, Call of Duty progression, Forza, WoW, Halo
  Infinite, Deep Rock Galactic, XP curve formulas, unlock distribution, long tails.
- [notes/36](../../notes/36-progression-player-data.md): motivation surveys, questionnaires (miniPXI, BANGS), session
  length, sentiment, playtest methods.
- [notes/37](../../notes/37-progression-pacing-synthesis.md): synthesis and options; read it first.

## Current state (verified on `main` 2026-11-22)

1. `addons/privatewar/lua/privatewar/modules/progression/sh_curves.lua:10`: `maxLevel = 55`, player XP to next level
   `1000 × L^1.2`, `maxWeaponLevel = 30`, weapon XP to next level `500 × L^1.1`; exponents are server settings
   (`modules/progression/shared.lua:26`, `:30`).
2. `design/06-progression.md:80` says "about 12 000 at level 55"; the formula gives about 122 600. The code follows
   the formula; the design text was corrected on 2026-11-28 (Q13).
3. Attachment clump root cause: `modules/autounlock/sh_rules.lua` `_SlotLevels` (line 170) spreads each slot's options
   independently over `1..30` via `_Spread` (line 137); one option per slot lands on level 16, options without stats
   on the slot middle (16). Nothing opens at weapon level 1, most first options meet at 16–17.
4. Maintainer playtest feel: about 2 matches per account level at level 12, about 3–4 matches per weapon level.
   Derived (calculation, notes/35 section 7): about 9 900 XP per match, about 300 matches from 1 to 55, about 160
   matches to weapon level 30 for one weapon, about 12 matches for account level 54 alone.

## Questions for the maintainer (answered 2026-11-28)

Each question lists the options and, where research supports one, a recommendation. The answers are in "Decisions"
below; this list is kept as the context of the questions.

### A. Time budget and measurement

1. **Average match length per mode, in minutes** (TDM, Domination, Hardpoint, S&D, others). All pacing math depends
   on it. No default; measure or estimate.
2. **Target player profile:** A — about 2 h per week, at least one unlock per 30–45 minute session; B — about 5 h per
   week; C — hybrid: fast start, weekly goals sized for about 2 h, catch-up for missed time. Recommendation: C or A
   (notes/36 section 8; median PC session about 18 minutes).
3. **Target time to finish the gameplay unlocks**, in *sessions* (not matches): for the account core and for one
   typical weapon. No default; the research supports pacing per session (notes/34 Q1, notes/35 Q2).
4. **Measure before tuning?** Build a local JSON pacing log (XP per match, levels, unlocks, match length, quit point)
   and a pure simulation ("after N matches the player has X") before changing curves. Recommendation: yes.
5. **Telemetry scope:** opt-in for players and stays on the player's machine, or dev builds only. Recommendation: dev
   builds plus opt-in local log; never sent anywhere.
6. **Playtest:** how many testers for two weeks, and will they answer a 1–2 minute survey (5 items, or miniPXI with
   11 items) after each session?

### B. Account levels

7. **Structure:** one long count (500–1000 levels), or a finite core (1–55, all gameplay unlocks) plus a long tail
   with flat cost and milestone rewards? Recommendation: core plus tail; every 500–1000-level system in Call of Duty is
   two-part (notes/35 section 2, 7.2).
8. **Core length:** keep 55, or derive it from the content count (more weapons → more levels, with a cap on unlocks
   per level)?
9. **Tail:** length (for example 500 or 1000), cost per level (0.5 / 1 / 1.5 matches) and milestone interval (every
   10 / 25 / 50 levels). See the hours table in notes/35 section 7.2.
10. **Prestige reset:** never reset, or optional classic prestige? Recommendation: never take away unlocked content
    (Cold War prestige rationale, Destiny sunsetting, notes/35 section 3 and 6).
11. **Shape of `m(L)` (matches per level):** for example fast early levels (0.5 match), then a smooth rise to a cap
    (2–3 matches), no spikes. Which cap per level is acceptable for a 2-match evening? The current curve reaches
    about 12 matches per level near 54.
12. **Protect existing players:** never make an already started path slower; recompute levels from total XP so
    nobody loses a level? Recommendation: yes (notes/34 section 1).
13. **Design text:** which is the intent at level 55, "about 12 000" or the formula (about 122 600)? Fix
    `design/06-progression.md:80` in the same change?

### C. Weapon levels and attachments

14. **Spread across slots:** rank all options of a weapon together and open about one per level (round-robin by
    slot), instead of per slot. Recommendation: yes; this fixes the clump (notes/35 section 7.1 option 1).
15. **Starter at level 1–2:** open one option at weapon level 1 or 2 so the first unlock arrives in the first match
    with the weapon? Recommendation: yes.
16. **Weapon level cap:** fixed 30, or follow the attachment count (bounded, for example 10..40, padded with
    cosmetics)? (notes/35 Q3, 7.1 option 2.)
17. **Front-loading:** dense unlocks in weapon levels 2–10, sparser later (Battlefield 6 fix, notes/35 section 5)?
18. **Options without stats:** spread them between ranked options instead of the slot middle? Recommendation: yes.
19. **Player choice:** fixed unlock order, or a choice ("armory" / token style, MWIII and BO6) on the Deck UI?
    (notes/34 Q3.)
20. **Weapon spread on account levels:** keep "1–2 per category open, the rest spread over 1..55", or add a cap on
    weapons per level?
21. **Per-weapon tracks for every auto-discovered weapon,** or grouped class mastery so the reward volume does not
    grow with installed packs? (notes/34 Q4.)

### D. Rewards, catch-up and solo play

22. **Catch-up:** rested-style pool (fills while away, doubles the first match or matches), a descending
    first-matches-of-the-day bonus (Halo), or none? Recommendation: rested-style; the daily descending bonus can feel
    like a cut for longer sessions (notes/35 section 7.4).
23. **Unannounced bonuses** (occasional surprise rewards, not random loot): acceptable? Research: unexpected rewards
    do not lower intrinsic motivation (notes/34 section 2).
24. **End-of-session or end-of-match summary** with "next unlock in N" information? Trade-off: strong goal gradient
    versus a near-miss pull (notes/34 Q7).
25. **Long-tail milestone rewards:** which types (calling cards, camos, titles, kill-card frames) and how many assets
    can realistically be produced?
26. **Where the best rewards sit:** most players never finish a game (notes/36 section 5). Move the best rewards
    earlier, or keep them at the end and frame them as long-term goals?
27. **Calling cards for co-op friends:** bots are not an audience; should friends see your card in other places
    (scoreboard, lobby)? (notes/34 Q6.)
28. **Variable weapon set:** how mastery camos and challenges count weapons when the installed set varies — counts
    per category ("gold on 5 rifles"), a collection score that grows with content, or per weapon only? (notes/35 Q5;
    belongs partly to the camo challenge record.)
29. **Weekly challenges:** expire weekly, roll over, or bank (for example up to 3 weeks)? (notes/36 Q3; coordinate
    with `weekly-challenges`.)

## Decisions

All answers were given by the maintainer on 2026-11-28 and are approvals. Terms: a "match-equivalent" is the average
XP of one match, measured by the pacing log (step 1); curves are expressed in match-equivalents so they survive a
change of the XP per match.

### Answers A. Time budget and measurement

- Q1: about 10 minutes per match in all modes (2026-11-28).
- Q2: C, hybrid: fast start, weekly goals sized for about 2 h, catch-up for missed time (2026-11-28).
- Q3: the account core takes about 30 sessions, about 120 matches. One weapon fully levelled takes about 5 sessions,
  about 20 matches (2026-11-28).
- Q4: yes. A local pacing log and a pure simulation come before any curve change (2026-11-28).
- Q5: dev builds plus player opt-in; the log is a local file only and is never sent anywhere (2026-11-28).
- Q6: the maintainer playtests alone, no survey (2026-11-28).

### Answers B. Account levels

- Q7: one visible level counter, 1 to 500. The core is content-driven: gameplay unlocks are placed by `autounlock`
  with a per-level cap (see Q8 and Q20). The tail follows the core (2026-11-28).
- Q8: the total core time is fixed (about 120 matches). The minimum core length is about 96 levels (120 matches
  divided by an average of 1.25 matches per level). More content makes the core longer, not slower per level: the
  `m(L)` shape (Q11) is scaled so that the core sum stays fixed. Sparse core levels are filled with cosmetics
  (2026-11-28).
- Q7/Q8 tail rule (2026-11-28):
  - Per weapon category, K = 5 weapons go to the core, chosen evenly across the stat-score ranking: the weakest, the
    strongest and the rest evenly between them. The remaining weapons of the category are spread over the tail.
  - A category with 5 or fewer weapons puts all of them in the core.
  - Perks, killstreaks and equipment are always in the core.
  - Exceptions only through the existing `Unlock = level` and `PW_UnlockOverride`; no new flags in weapon
    integrations.
- Q9: the tail costs a flat 1.5 matches per level up to level 500; a calling card every 10 tail levels
  (2026-11-28).
- Q10: never reset; no prestige (2026-11-28).
- Q11: core `m(L)` starts at 0.5 matches per level and rises smoothly to a cap of 2 matches per level, no spikes
  (2026-11-28).
- Q12: recompute the level from total XP; new level = max(old level, recomputed level); unlocks are never lost
  (2026-11-28).
- Q13: rewrite the design text; `design/06-progression.md` d.2 (revision), d.4, d.6 and a new d.10 are rewritten
  and the wrong "about 12 000 at level 55" line is fixed (2026-11-28).

### Answers C. Weapon levels and attachments

- Q14: rank all attachment options of a weapon together and open them round-robin across slots, about one per level
  (2026-11-28).
- Q15: a starter option opens at weapon level 1 or 2 (2026-11-28).
- Q16: the weapon level cap equals the number of attachment options, bounded to 10..40 (2026-11-28).
- Q17: front-loaded weapon levels: fast from level 2 to 10, then smoothly slower (2026-11-28).
- Q18: options without stats are spread between the ranked options (2026-11-28).
- Q19: a fixed unlock order for now; no choice or token system (2026-11-28).
- Q20: as now: 1 to 2 weapons per category are open at the start; plus a per-level cap on unlocks (2026-11-28).
- Q21: a per-weapon progression track for every weapon (2026-11-28).

### Answers D. Rewards, catch-up and solo play

- Q22: rested XP. The pool accrues 0.5 match-equivalent per day up to 4 match-equivalents; XP of matches played
  while the pool lasts is doubled (2026-11-28).
- Q23: no unannounced bonuses (2026-11-28).
- Q24: an end-of-match summary shows gains and progress, without "almost there" or "N left" near-miss framing
  (2026-11-28).
- Q25: tail milestones are calling cards. Cosmetic addons declare their own unlock through the unlock-entitlements
  API; there is no auto-placement (2026-11-28).
- Q26: the best rewards are spread over the whole length, with one top reward at the very end (2026-11-28).
- Q27: the calling card is also visible in the scoreboard and the lobby (2026-11-28).
- Q28: camo challenges are per weapon only (a future separate record) (2026-11-28).
- Q29: weekly challenges expire every week (2026-11-28; matches `design/06-progression.md` d.9).

### Extra decisions

- The existing level calling cards `level_20`, `level_40` and `level_55` become core-relative: 20 % of the core,
  40 % of the core and the end of the core (the ids stay) (2026-11-28).
- Weekly challenge XP rewards are re-tuned by hand after the pacing measurement so that they feel rewarding; there
  is no formula (2026-11-28).

## Step plan

Order approved 2026-11-28; each step is TDD with pure functions in `sh_` files.

1. Pacing log and pure simulation (Q4, Q5). Mandatory cases: the simulation reproduces the current curve numbers in
   "Current state"; the log records match length, XP and unlocks. Before the baseline is trusted, the missing assist
   and match win score events land ([score-assist-matchwin.md](../done/score-assist-matchwin.md)), because they change the
   average XP per match.
2. Cross-slot attachment spread (Q14 to Q18, Q20). Mandatory cases: one option per level across slots; starter at
   weapon level 1 or 2; no level receives more than the configured number of options; unranked options are spread;
   weapon level cap from the option count, bounded 10..40; deterministic order.
3. Curves, core and tail, rested XP, end-of-match summary, and the calling card in scoreboard and lobby (Q7 to Q13,
   Q22, Q24, Q25, Q27). Mandatory cases: level recomputed from total XP never lowers a level; the core sum is fixed
   while the core grows; the per-category K = 5 rule; tail milestones through `PW.Unlocks.Grant` or the
   entitlements API; rested XP accrual, cap and doubling; the summary text has no near-miss wording.

Implementation status (2026-11-28): steps 1, 2, 3a and 3b are implemented on the local integration branch
`integration/overnight-2026-11-28`; the Steam Deck human checkpoint and the maintainer's acceptance are pending, so this is
not a completed verification.

- Step 1: the local pacing log, the pure simulation of the current and the rebalance model, and the dev command
  `pw_progression_simulate` ([API](../../docs/api/progression.md#pacing-log-and-simulation-rebalance-step-1)).
- Step 2: cross-slot attachment spread (Q14 to Q18, Q20), cache version 3.
- Step 3a: core and tail curves, per-weapon caps, save floors (levels never lowered), K = 5 core selection, core-relative
  level calling cards, and the cap settings `levelcap` and `weaponlevelcap` that replaced `maxlevel` and
  `maxweaponlevel` (archived ConVars would have clamped the new caps on an updated install).
- Step 3b: rested XP, the end-of-match summary by source, and its postmatch screen.
- The calling card in the scoreboard and the lobby (part of step 3, Q27) is recorded in
  [calling-card-scoreboard-lobby.md](../done/calling-card-scoreboard-lobby.md).
- Contracts: [docs/api/progression.md](../../docs/api/progression.md) ("Automatic unlock levels", "Curves", "Rested XP",
  "Storage and deltas", "Match summary").

Interpretations awaiting maintainer confirmation: weapon XP and claimed reward XP are not doubled by rested XP (the
pool is measured in account match-equivalents); the weapon cap bound is `weaponlevelcap` (40) with 10 as the lower
bound.

### Mandatory-case rewordings awaiting maintainer approval

The agents did not change the wording of any `TASKS.md` mandatory test case. They kept the old per-slot helper and the
legacy curve helpers so that the existing cases stay green, and propose these rewordings for the maintainer to approve:

- T-4.9 (XP curve values at levels 1, 10, 55; `unlockall`): the values at levels 10 and 55 no longer describe the
  runtime curve (account levels count to 500 with a core and a tail, weapon caps follow the option count). Proposal:
  state the checks against the core and tail curves (level 1, a core level, the core end, the tail, the cap) and keep the
  legacy values as the migration-floor check.
- T-11.7 (stat-based unlock levels: weapons over 1..55, attachments over 1..30 within a slot, an option without stats
  gets the middle level of its slot): the runtime placement is now cross-slot with the starter at weapon level 2,
  front-loaded levels, options without stats spread between ranked ones, K = 5 per category in the core, the rest in
  the tail. Proposal: reword to these rules; the old per-slot cases remain valid only for the fallback without a
  placement plan.

Until the maintainer approves them, the old wording stays authoritative in `TASKS.md` and the old cases keep passing
through the legacy paths.

## Human checkpoints (to be filled when implementation starts)

- [ ] First weapon unlock arrives within the first match with a new weapon.
- [ ] No weapon level grants a visible flood of attachments.
- [ ] An evening of two matches always shows visible progress.
