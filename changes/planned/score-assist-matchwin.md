# Score events: assist and match win

Status: `planned`

Recorded: 2026-11-28

## Gap

`design/06-progression.md` d.3 lists the MVP score events: kill, headshot, assist, point capture, tag confirmed and
tag denied, match win, plus medals. Two of them were never implemented: **assist** and **match win**. Kills,
headshots, point capture, tag events, the S&D plant and defuse events and the medals exist.

## Evidence (verified on `main` 2026-11-28)

- `addons/privatewar/lua/privatewar/score_events/` holds `kill`, `headshot`, `dom_capture`, `kc_confirm`, `kc_deny`,
  `snd_plant`, `snd_defuse`, `double_kill`, `triple_kill`, `first_blood`, `revenge`, `saviour` and `streak5`. There
  is no assist or match win file.
- A search of the whole `addons/` tree for `assist` and `match win` finds only: a literal `"assist"` used as test
  data in `addons/privatewar/lua/tests/privatewar/progression_storage.lua` and
  `addons/privatewar/lua/tests/privatewar/challenges_filters.lua`, and the text "Open in design, item 1" in
  `docs/api/modes.md` (lines about the ids of "assist, match win, the medals"). No code awards either event.

## Scope

- Add the two score event files per `design/06-progression.md` d.3 (`Points`, `XP`, `Medal` as for other events;
  concrete values are chosen in the implementation and listed in `docs/api/modes.md` next to the other event ids).
- Award them through the existing plumbing only: `PW.Score.Award`, `PW_ScoreEvent` listeners (progression, streaks in
  `score` mode, HUD popups, challenges). Assist: to a player who damaged a victim killed by someone else, with a
  damage threshold and a time window decided in the implementation. Match win: to every human and bot of the
  winning team (or the FFA winner) at match end, once per match.
- Tests first (GLuaTest, pure functions over plain data where possible), including: assist awarded once per victim
  and never to the killer or to the victim, none after the window; match win awarded once, only to the winners, none
  on a draw; XP and streak progress flow through the existing listeners; `PW_ScoreValue` still applies.
- Update `docs/api/modes.md` (event table, remove the "Open in design" lines for these two ids) and any HUD or
  postmatch text needed for the new popups, in the same change (each feature ships its UI part).

## Dependency

This changes the average XP per match. It must land **before the baseline of the pacing log is trusted**
([progression-rebalance.md](progression-rebalance.md) step 1), otherwise the measured match-equivalent is wrong and
every curve built on it shifts.

## Status

Planned. No implementation, test run, Deck access or human acceptance is claimed. This record is tracking, not
authorization to implement, access the Deck or publish.
