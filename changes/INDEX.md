# Change queue

This is the single entry point to the current queue. A linked change record owns its status; this index does not
copy statuses. Records are grouped by status directory, not priority. Read the record and its dependencies before selecting
work. A record is tracking, not authorization to implement or publish.

## Statuses

- `planned`: identified future work, not currently being implemented.
- `in-progress`: active implementation or verification; record owner and scope.
- `blocked`: cannot proceed; record the blocker and what would unblock it.
- `done`: the recorded scope and required gates are complete; name any separate pending human acceptance explicitly.

The directory and the record's `Status` must agree. On a transition, move the record to the matching directory,
update its `Status`, evidence and date, and repair the index and any inbound links in the same change. Never turn a
historical test result into a current pass. Maintain one record per change and link related work instead of duplicating it.

## Planned

For the order of bot experiments, evidence levels and rollback criteria, see the
[AI fix hypotheses](../notes/41-bot-fix-hypotheses.md). The linked mode records still own their status.

- [Party modes addon](planned/party-modes-addon.md): four new modes and migration of Infection.
- [Lambda Players behaviour research](planned/lambda-bot-behaviour-research.md): movement, aggression and weapons.
- [GMOD REALISM](planned/realism-ruleset.md): ARC9 Firearms: Source only, with curated classes and harsher shared rules.
- [Hardcore](planned/hardcore-ruleset.md): the same health, movement and HUD rules without a restricted weapon pool.
- [AI killstreaks and counter perk](planned/ai-killstreaks.md): HL2 turret, incoming helicopter and a tier-three counter.
- [Pick 10 budget research](planned/pick-10-budget-research.md): audit real loadouts and attachment trade-offs before tuning.
- [Gunsmith attachment effects](planned/gunsmith-attachment-effects.md): one-line impact on the current build.
- [Playlist rotation and defaults](planned/playlist-rotation-defaults.md): separate Only windows, Veteran bots and Ground War 24.
- [Missing Crossfire operator skins](planned/crossfire-missing-operators.md): diagnose mounting, rewards and previews.
- [TFA CoD4 playlist](planned/tfa-cod4-playlist.md): pack-specific presets.
- [Postmatch pass progress](planned/postmatch-pass-progress.md): separate pass stage.
- [Bot yielding in narrow passages](planned/bot-narrow-passage-yielding.md): prevent mutual blocking in transit.
- [Bot combat position spacing](planned/bot-combat-position-spacing.md): distinct usable positions during firefights.
- [Search & Destroy rework research](planned/snd-rework-research.md): phase-specific approach, post-plant defense
  and retake study; no runtime change.
- [Lobby voice modes and speaker HUD](planned/lobby-voice-and-speaker-hud.md): proximity or all-lobby voice for humans
  and bots, with audible-speaker indicators.
- [December batch integration playtest](planned/december-batch-integration-playtest.md): combine ready changes on a
  separate branch, then stop for maintainer playtest and approval.

The remaining gameplay/social records below separate the user-approved 2026-11-11 design/API revision from
unresolved choices and unimplemented work. [Approved contracts](../docs/api/feature-contracts.md) are not gate or
human-acceptance evidence; planned status is retained.

- [Fira Sans fonts](planned/fira-sans.md)
- [Starter classes per installed weapon base](planned/starter-loadouts-per-base.md): deterministic, labelled per
  base ("ARC9 Run and Gun"); open questions on unlocks, visibility and bots
- [In-game hint when no weapon base is installed](planned/no-weapon-base-hint.md): open questions on placement and
  the button action

## In progress

- [Restock](in-progress/restock.md): independent 30-second refill; scripted refill and same-kit balance checks recorded.
- [Specialist](in-progress/specialist.md): scripted perk grants and host HUD backdrop inspected; human acceptance pending.
- [Dual equipment](in-progress/dual-equipment.md): all 18 native ARC9 throws observed in scripted host smoke;
  later host probes observed armed Breach reselection and same-kit reissue. The integrated static and game gates
  passed; physical controls and P2P remain open.
- [Battle passes](in-progress/battle-passes.md): Vanilla Pass and reward previews merged; native verification pending.
- [Crossfire pilot](in-progress/content-pack-1.md): pack and operator rewards merged; full match verification pending.
- [Weapon card labels](in-progress/weapon-card-class-label.md): merged; game and visual checks pending.
- [Perk cards on spawn](in-progress/spawn-perk-cards.md): implementation integrated; manual HUD acceptance pending.
- [Match intro and early spawn](in-progress/match-intro-freeze.md): staged actors integrated; combined game gate pending.
- [Deck Lua evaluation and fresh-run workflows](in-progress/deck-lua-workflows.md): locked local-file evaluation,
  launch/readiness controls and fresh-run artifacts; server and Workshop smoke verified, client/timer and game gate pending.
- [Bot crowding around objectives](in-progress/objective-bot-crowding.md): Hardpoint distribution merged in #26;
  `de_port` observation complete (300/300 LIVE bins); Alley approach and matched control runs remain open.
- [Bot-only simplified weapons ("potato weapons")](in-progress/potato-bot-weapons.md): runtime merged in #50;
  revised CS:S grips inspected in idle views, with wider visual and performance checks pending.
- [Weekly challenges](in-progress/weekly-challenges.md): core feature and PLAY preview locally integrated;
  guarded dev commands, API documentation, and manual acceptance remain open.
- [Automatic Search and Destroy support for `de_` maps](in-progress/snd-de-autodetect.md): runtime merged into
  `main`; game verification and human acceptance pending.
- [Scheduled events (T-11.16)](in-progress/scheduled-events.md): Lua infrastructure/content candidate; game gates pending.
- [Stims into the `privatewar-stims` addon](in-progress/stims-into-addon.md): merged with original title restored;
  the last recorded full suite had one unrelated failure.

## Blocked

None.

## Done

- [Postmatch progression sequence](done/postmatch-progression-sequence.md): account, weapons and Weekly progression;
  a distinct pass stage remains outside this delivery.
- [Objective modes and spawns on Counter-Strike: Source maps](done/css-map-objectives.md): authored data for
  18 CS:S maps in `main` (PR #17), spawns and TDM accepted after the 2026-11-29 playtest; the generated-layout
  proposal (R1 to R7) was not approved and is not part of the closed scope.
- [Progression rebalance: pacing, attachment spread and long tail](done/progression-rebalance.md): steps 1, 2, 3a
  and 3b in `main` (PR #17), accepted as it stands; further tuning is future work; the T-4.9 and T-11.7
  rewordings were not approved, so the old wording stays in `TASKS.md`.
- [Weapon-base playlists](done/weapon-base-playlists.md): ARC9 Only, TFA Only and MW Base Only; pack-specific and
  Realism variants are separate work.
- [Deck performance: frame drops while shooting with bots](done/deck-perf-frame-drops.md): bot-death stall fix
  merged into `main` (PR #19) and accepted after the 2026-11-29 playtest; see the
  [Potato weapons follow-up](in-progress/potato-bot-weapons.md) for the remaining ARC9 cost.
- [Research: "Random Integration Pack 1" content from the Steam Workshop](done/random-integration-pack-research.md):
  shortlist and proposed playlists delivered in notes/40; the pack contents remain the maintainer's choice.
- [Disappearing hands with ARC9 weapons while bots carry MW Base weapons](done/stim-hands-arc9.md): root cause
  is MW Base's c_hands draw hook (with VManip) reparenting the local hands to a bot's viewmodel; guard in
  `privatewar-mwbase`; animations confirmed in a playtest, hands and spectator checks not reported separately.
- [MW Base integration and Deck performance profile (T-3.8)](done/mwbase-integration.md): merged into `main`
  (PR #17) and playtested; section 9 checkpoint items not individually signed off.
- [TFA Base integration with attachments (T-3.7)](done/tfa-integration.md): merged into `main` (PR #17) and
  playtested; section 9.4 checkpoint items not individually signed off.
- [Search and Destroy bot behaviour: site choice, route variety, corner checks, empty grenade](done/snd-bot-behaviour.md):
  merged into `main` (PR #17) with the carrier fixes and playtested; `round_noise` amplitude confirmation open.
- [Score events: assist and match win](done/score-assist-matchwin.md): merged into `main` (PR #17); values ship
  as implemented.
- [Calling cards in the scoreboard and the lobby](done/calling-card-scoreboard-lobby.md): merged into `main`
  (PR #17); human co-op check pending.
- [Additional weapon-base integrations (T-3.7 and T-3.8)](done/weapon-integrations.md): device blocker resolved
  (both bases installed, in-game smoke 2026-11-28); the integrations' own records are done as well.
- [Lambda-compatible bot voices, names and chat](done/lambda-bot-voice.md): merged and game-tested;
  manual acceptance remains separate.
- [After-match rotation by default for playlists](done/aftermatch-rotation-default.md): local overnight integration;
  human checkpoint pending.
- [Programmatic unlocks and entitlements](done/unlock-entitlements.md): local overnight integration;
  human checkpoint pending.
- [Stim equipment: heal, speed and armor stims](done/stim-equipment.md): local overnight integration;
  optional installed-Arctic case skipped, human checkpoint pending.
- [Calling cards: equip a card, show the victim's card to the killer](done/calling-card-kill-banner.md):
  local integration with Deck smoke; human checkpoint pending.

Historical completion evidence for unmigrated work remains in TASKS.md.

## Remaining queue and history

Migration is intentionally partial: all items not listed above remain tracked in
[TASKS.md Phase 11](../TASKS.md#phase-11--playtest-follow-ups-2026-11-07), including its
[known follow-ups](../TASKS.md#known-follow-ups-not-scheduled-some-need-a-user-decision),
historical implementation evidence and pending human checkpoints. The corresponding text for a migrated item is
historical context; its change record is the only current status. Do not treat historical branches, old phase rows
or a previous automated pass as current completion. Inspect the current code and dependencies before choosing work.

Other unmigrated planning and barriers remain in [design tasks still open](../TASKS.md#design-tasks-still-open),
the [phase plans and checkpoints](../TASKS.md#phase-0--setup), and the
[handover](../TASKS.md#how-to-continue-handover). They are not implicitly assigned one of the new statuses.

[TASKS.md](../TASKS.md) remains authoritative for mandatory test cases, lane ownership, checkpoints and the existing
plan; its toolchain and design-question sections link to their thematic files. When migrating another item, preserve those requirements and history, link the original entry from the new
record, add the record here, and explicitly mark the old status as historical without discarding evidence. Do not
create an overlapping record or silently assign a status to an unverified legacy item.
