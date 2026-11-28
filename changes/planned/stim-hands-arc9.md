# Disappearing hands after a bot uses a stim (ARC9)

Status: `planned`  
Recorded: 2026-11-29

## User report

Translated from the maintainer's message: during a match the player's hands (viewmodel) sometimes disappear. Once
the hands were seen rendered at a bot's position and following that bot. The maintainer suspects a bot used a stim
and the stim hand animation broke the local hands. It happens with ARC9 weapons; MW Base is not affected.

## Known facts (checked 2026-11-29 at `c48a0ac`)

- The core sends `pw_stim_used` only to the owner and never for a bot
  (`addons/privatewar/lua/privatewar/modules/stims/init.lua`, `lib.Played`). The client animation hook
  `PW_StimInjected` in `addons/privatewar-stims/lua/privatewar/modules/stims_arctic/cl_init.lua` plays on
  `LocalPlayer()` through GCAL or VManip. So the gamemode does not directly play the hand animation for a bot's stim.
- The ARC9 `deck` profile sets `arc9_tpik_others 0` (`design/04-weapons.md` d.7); third-person hands of other
  players are an ARC9 feature and a candidate.

## Hypotheses to check

1. The bot stim path (`bot_behaviors/use_stim.lua` -> `UseEquipment`) switches the bot's active weapon or triggers
   an ARC9 or Arctic medshot code path that runs client-side for the bot's weapon and touches the local viewmodel.
2. VManip or GCAL state is left active (or bound to a wrong entity) after an interrupted animation while an ARC9
   weapon draws, hiding the viewmodel.
3. ARC9 third-person IK or viewmodel ownership confusion for bot-held weapons.

## Plan

1. Reproduce on the Deck with ARC9: force a bot to use a stim near the player; capture screenshots and logs.
2. Write a failing GLuaTest for the root cause where it is testable; fix; keep the hand-test for the checkpoint.

Related: [Deck performance: frame drops while shooting with bots](deck-perf-frame-drops.md) (bot-held ARC9 hands
rendered on the client are also a frame-time cost).
