# Score events: assist and match win

Status: `done`

Recorded: 2026-11-28

Completion (2026-11-29): merged into `main` through PR #17 (squash `fd0d74d`) and accepted by the maintainer
after a Steam Deck playtest. The values (assist 50 points, 25 % and 10 s thresholds; match win 500 points) ship as
implemented; the maintainer did not separately confirm them.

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
([progression-rebalance.md](../in-progress/progression-rebalance.md) step 1), otherwise the measured match-equivalent is wrong and
every curve built on it shifts.

## Implementation (branch)

Branch `feat/score-assist-matchwin`, merged into the local integration branch `integration/overnight-2026-11-28`
(not into `main`, not reviewed by the maintainer). New module `match_awards`
(`addons/privatewar/lua/privatewar/modules/match_awards/`: pure rules in `shared.lua`, server glue in `init.lua`,
types in `lua/privatewar/types/match_awards.lua`), event files `score_events/assist.lua` and
`score_events/match_win.lua`, tests in `lua/tests/privatewar/score_assist_matchwin.lua`. Both events go through
`PW.Score.Award`; no existing event value changed.

| Id | `Name` | `Points` | `XP` | `Medal` | Awarded by |
| --- | --- | --- | --- | --- | --- |
| `assist` | `#pw.score.assist` | 50 | `nil` (= points) | `false` | `match_awards`: see the rule below |
| `match_win` | `#pw.score.match_win` | 500 | `nil` (= points) | `false` | `match_awards`: at the first `PW_MatchEnd` with a result that is not a draw |

Values chosen in the implementation, **pending the maintainer's confirmation**:

1. Assist rule: damage between enemies during `LIVE` is kept per victim and damager; at an enemy kill by another
   player, each damager whose damage within the last `AssistWindow` = 10 s reaches `AssistFraction` = 25 % of the
   victim's max health earns one assist for that death. Never the killer or the victim (self-damage is not
   recorded), never a player who is not an enemy of the victim at the death (also after an S&D side swap). World
   deaths, suicides and teamkills have no assisters. A death or a spawn clears the victim's ledger; a disconnect
   forgets the player. Bots are awarded like humans (score, streak progress); progression ignores bots as before.
2. Assist value 50 points (half a kill), no weapon XP (awarded without a weapon).
3. Match win value 500 points (the "Win bonus +500" of `design/visual-prompts/12-postmatch.md`), to every connected
   player of the winning team (team index at the end, so round modes credit the side holding the wins) or the FFA
   winner (entity or saved UserID); nothing on a draw or an abort (`PW_MatchEnd(nil)`); once per match.

Known side effect: `PW_MatchEnd` runs while the phase is still `LIVE`, so the `match_win` at `PW_MatchEnd` adds
score-mode streak progress at the very end of the match (it can earn a streak that cannot be used any more). It is
inside the summary sent at `POSTMATCH`.

Contracts: `docs/api/modes.md` documents both events (updated on the integration branch). Not done: an assists counter
on the scoreboard and the postmatch screen. Popups use the existing generic score popup ("Assist", "Match Win" from the ids).

## Status

In progress (2026-11-28). Implemented on the local integration branch; the values (assist 50 points with the 25 % and
10 s thresholds, match win 500 points) are pending the maintainer's confirmation, and no review or human acceptance is
claimed. This record is tracking, not authorization to merge, access the Deck or publish.
