# Disappearing hands with ARC9 weapons while bots carry MW Base weapons

Status: `done`

Recorded: 2026-11-29

Updated: 2026-11-29 (root cause found; fix and tests on branch `fix/stim-hands-arc9`)

## User report

Translated from the maintainer's message: during a match the player's hands (viewmodel) sometimes disappear. Once
the hands were seen rendered at a bot's position and following that bot. The maintainer suspected a bot used a stim
and the stim hand animation broke the local hands. It happens with ARC9 weapons; MW Base is not affected.

## Root cause

Not stims. MW Base's viewmodel entity (`lua/entities/mg_viewmodel/cl_init.lua`, the `m_CHands:RenderOverride` of
its c_hands model) runs `LocalPlayer():GetHands():SetParent(self:GetParent())` whenever VManip is installed and the
MW Base rig is `chands` (the Deck's `mgbase_rig` value). That draw hook also runs on the client for the
`mg_viewmodel` of a **bot's** MW Base weapon. The local `gmod_hands` entity is then parented (bone-merged) to the
bot's MW Base viewmodel: the hands follow that bot and vanish from the local view. A weapon that uses the player's
`gmod_hands` and the engine viewmodel (ARC9, TFA, HL2 weapons) never parents them back, so the hands stay gone. An
MW Base weapon in the local player's hands is not affected because its own draw hook parents the hands back to the
local MW Base viewmodel every frame. Stims play nothing for bots (`pw_stim_used` goes to the owner only, never to a
bot); in the reproduction every bot carried a flashbang, no stim.

## Evidence (Deck, 2026-11-29)

1. Bot viewmodels (`viewmodel`) and bot `gmod_hands` entities exist on the host's client during a match (client
   probe listing `ents.FindByClass`).
2. A client probe on `Entity:SetParent` while the local player held `arc9_fas_mac11` on `cs_office` (TDM, 11 bots):
   the local hands were reparented to `mg_viewmodel` entities whose weapon (`mg_357`, `mg_kilo121`, `mg_m9`,
   `mg_lima86`) belonged to bots; every call had the stack `lua/entities/mg_viewmodel/cl_init.lua:146` (MW Base
   c_hands `RenderOverride`), with `mgbase_rig` = `chands`. The hands' parent alternated between those bot
   viewmodels and NULL instead of the local viewmodel.
3. VManip itself (`autorun/client/cl_vmanip.lua`) and Arctic's medshot addon only act on `LocalPlayer()`; ARC9's
   third-person IK of other players is off (`arc9_tpik_others 0`) and does not touch hands.

## Fix

`addons/privatewar-mwbase` (the integration of the base that causes it): pure rules in
`lua/privatewar/modules/mwbase/sh_hands.lua` (`PW.MwBase._HandsHolder`: the player at the end of the hands
parent's owner chain, at most three links; `PW.MwBase._HandsMisplaced`: alive, not observing, hands and viewmodel
valid, held by someone else or nobody) and a `PreDrawViewModel` glue in `cl_init.lua` that reattaches misplaced
local hands to the local viewmodel 0 (through `gmod_hands:AttachToViewmodel`) right before the local viewmodel and
its hands draw. It runs only while MW Base is installed, never while dead or observing (spectator hands follow the
observed player), and leaves hands on the local MW Base viewmodel alone. No third-party code is changed or copied.

## Tests

`addons/privatewar/lua/tests/privatewar/mwbase_hands.lua` (group "PW MW Base hands guard", 8 pure cases).
RED observed on the Deck before the implementation (all 8 failed with `attempt to call field '_HandsHolder'`),
GREEN after it.

- `set -o pipefail; nix develop --command make check`: exit 0.
- `nix develop --command env PW_TEST_TIMEOUT=480 make test` (Deck): 2688 passed, 1 failed, 1 skipped; make exit 2.
  The one failure is the known `bots.tickbudget` baseline case (the host's persisted setting is 2.48, the case
  expects the default 2); it is unrelated to this change. The RED run before the fix: 2680 passed, 9 failed (the 8 new
  cases and the same baseline case), 1 skipped.
- After the fix, in game (cs_office TDM, ARC9 `arc9_fas_mac11` in hand, bots given MW Base weapons, about 45 s,
  2351 hands draws): MW Base moved the local hands to bot viewmodels 4 times, and at every hands draw they were back
  on the local viewmodel 0. Six draws reported another viewmodel only because the base gamemode drew the local
  hands for a bot's viewmodel (166) while the hands stayed on the local one (169); that is a separate base gamemode
  behaviour, not a misplacement.

## Remaining for the maintainer (in game)

1. With VManip, MW Base (`mgbase_rig chands`) and bots carrying MW Base weapons, hold an ARC9 weapon through a few
   minutes of a match: the hands must stay in view and must never be seen at a bot.
2. Switch to an MW Base weapon and back: hands correct in both; VManip actions (Quick Slide, Arctic stim) still play.
3. Spectate a bot in-eye after death: no regression of the spectator view.

Playtest (2026-11-29, `de_train`, bots, Deck): the maintainer reported the animations all fine (item 2). Items 1
and 3 were not reported separately.

Related: [Deck performance: frame drops while shooting with bots](../in-progress/deck-perf-frame-drops.md) (bot-held
viewmodels are drawn or at least processed on the client; a possible frame-time cost).
