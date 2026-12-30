# Research: Lambda Players bot behaviour (aggression, movement, weapons)

Status: `planned`

Recorded: 2026-12-10

Approval (2026-12-10): the maintainer approved every design change proposed in this record and the recommended
default of every open question. This approves implementation; push, PR, merge to `main` and publication still need
separate approval.

Research only: the output is a note in `notes/` and a list of proposed changes. Changing `design/07-bots.md`
decisions needs the maintainer's approval.

## 1. User request

- [ ] Recorded (translated, 2026-12-09): study the sources of the Lambda Players addon. Its bots behave in a way the
  maintainer likes: they push and rush aggressively, go straight at you when needed, bunny hop and strafe. Compare
  what they do with ours and bring it over; find what is in their AI and what their weapons do, perhaps they simplify
  weapon handling, which allows such movement.

## 2. Source

- [ ] GitHub `IcyStarFrost/Lambda-Players` (maintainer's choice, 2026-12-09), cloned outside this repository at
  `~/git/github.com/IcyStarFrost/Lambda-Players`; record the commit hash in the note.
- [ ] Check and record the licence. Project rule (`CLAUDE.md`, "Third-party code"): ideas only, original
  implementation; vendoring only under a GPL-compatible licence with a notice in `THIRD_PARTY_NOTICES.md`.
- [ ] The earlier note `notes/28-lambda-voice-research.md` covered only voice/text (YerMash edition); behaviour was
  not studied.

## 3. Questions for the note

1. Movement: how rush/push, strafing and bunny hopping are produced (real `CUserCmd` input vs direct velocity or
   position changes); jump timing, air strafing, speed caps.
2. Targeting and aggression: target choice, engagement distance, when they commit to a push, retreat rules,
   reaction times, aim error model.
3. Weapons: Lambda's own weapon system (likely not real SWEPs): what is simplified (hitscan, no viewmodel, instant
   reload, spread model), how firing while moving is handled, and which simplifications our real-SWEP bots (ARC9,
   TFA, MW Base adapters) could adopt. Cross-check with [Potato weapons](../in-progress/potato-bot-weapons.md).
4. Navigation: nav usage, path smoothing, corner handling, stuck recovery.
5. Performance: per-bot cost, think rates, how many bots they target.

## 4. Comparison with our stack

- [ ] For each question: what `modules/bots_*` does today (`bots_brain`, `bots_combat_movement`, `bots_tactics`,
  `bots_aim`, `bots_input`, `bots_nav`, `bots_goal`), what is missing, what is portable, the expected effect and cost.
- [ ] Respect `design/07-bots.md` decisions; mark every proposal that would change one.

## 5. Deliverables

- [ ] `notes/NN-lambda-behaviour-research.md` with evidence labels ([code] with Lambda file paths and commit,
  [inference]).
- [ ] A ranked list of concrete changes (effect, cost, design impact), each a candidate change record.
- [ ] No code changes in this record.

## 6. Open questions

1. Is bunny hopping acceptable for bots by design (it is a movement exploit for humans in Source)? Decide after the
   note.
