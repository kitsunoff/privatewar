# Bot-only simplified weapons ("potato weapons")

Status: `in-progress` (third-person presentation follow-up only)

Owner: `orchestrator`

Recorded: 2026-11-29

Updated: 2026-12-30

Potato Guns already shipped in [PR #50][merged] (`0ce119d`, present at audited `main` base `3eea3bf`). The remaining
work is to verify the candidate correction for a reproduced third-person placement mismatch without undoing the
performance benefit. This record does not authorize further runtime changes or Deck access.

## Field evidence and candidate

- An authorized external third-person Deck observation in isolated LIVE Team Deathmatch showed a native ARC9 AK in
  the Phoenix operator's hands, while the ARC9 and MW Base Potato AK substitutes sat below the same operator's
  hands. Native and Potato ARC9 both used `ar2` and sequence 97 in the comparison. The explicit TFA `iw3_ak47`
  control sat correctly in the hands. This supports a mesh-to-hand placement issue in the compared CS:S substitutes,
  not a change to the operator's animation, all weapon bases or all models.
- The new GLuaTest case failed on the Deck against the prior code with `missing hand pose...`. This is game RED for
  the absent pose; offline tests cannot establish the rendered position. The first calibration still drew low.
  A temporary instance trial (hand-local forward 3, right 1, up 0.5, pitch −10, roll 180) brought the meshes much
  closer, but the MP5 and pistol were still forward of the grip. The trial is not the static candidate or a visual pass.
- The revised candidate sets distinct hand poses for six CS:S models on the Potato runtime definitions. Existing explicit
  TFA poses and native SWEPs are unchanged. In the in-game idle side view, all six CS:S poses and a TFA control were
  inspected on Alyx; the MW Base and ARC9 AK substitutes were also rechecked on the original Phoenix operator.
  The guns now appear in the hands in those views; the M3's naturally low-ready stance is not a detached mesh.
- On 2026-12-30 the integrated candidate passed `make check` and `make test` (3232 passed, 0 failed, 1 skipped).
  The visual check does not establish finger alignment, other animations, spectator behavior or performance.
  Broader coverage, matched performance measurements and human acceptance remain pending.

## What shipped

- `weapons_potato.enabled` is an archived Host Settings switch, off by default, applied at the next loadout, not a
  playlist override. At `PW_WeaponsLoaded` the module reads each opting-in adapter's own discovery rows and registers
  private `weapon_pw_potato_<source>` classes. Loadout considers the replacement only for a bot's first weapon in
  a slot. Eligibility requires the winning source and runtime adapters, a matching runtime definition, valid model,
  ammo and sound, and readiness from every connected human at issue time. Absent or invalid substitutions fall back
  to native issuance with its build; successful replacements skip the build without editing saved loadouts. Humans
  keep their native SWEPs and attachments. See [settings][settings], [registration][registration], [proposal][proposal],
  [give][give] and the [loadout contract][loadout-api]. This is separate from the native base performance profiles.
- A model is not a source weapon. Damage curve, pellet count, RPM, capacity, ammo and shot sound come from source
  data; spread and reload can be category approximations, and some fire modes and MW sniper projectiles are simplified.
  This is a stock approximation, not native gameplay parity. Runtime classes do not enter the catalogue; the runtime
  adapter checks the source mapping. Killfeed uses a source icon alias where available, otherwise redirects the
  notice to the source class. See [runtime adapter][runtime-adapter], [definition][definition],
  [registration][registration] and [death notice][death-notice].

| Source base | Shipped third-person model | Source sound |
| --- | --- | --- |
| [ARC9][arc9] | Counter-Strike: Source (CS:S) category model, with an AK model for `arc9_go_ak47`; no custom pose | `ShootSound` |
| [MW Base][mw] | CS:S category model, with an AK model for `mg_akilo47` and `mg_gamma3`; no custom pose | `Primary.Sound` |
| [TFA][tfa] | Only `iw3_ak47` and `iw3_ak74u` can retain their exact `w_<class>.mdl`, and only with no world-model assembly; those profiles have a hand pose. Other profiles use a CS:S class/category substitute without a pose. | `Primary.Sound_World`, then `Primary.Sound` |

A usable sound string or the first usable variation of an array is selected on both realms. Missing assets veto the
chosen profile; a missing allowlisted TFA model does not trigger a second model selection at asset validation.
The old "keep any complete single TFA model" description was a policy goal, not a generic detector in the merged code.
See [profile selection][profile-selection], [TFA model rule][tfa] and [asset checks][registration]. Do not redistribute
model, sound or icon assets.

## What could put the shipped gun at the waist?

| Layer | Verified code path | What to verify in game |
| --- | --- | --- |
| Player animation | The profile's category supplies `ar2` (AR, DMR, LMG, sniper), `smg`, `pistol` or `shotgun`. Source hold type is consulted only as a category fallback when the discovery row has none. The runtime sets `HoldType` in the definition and calls `SetHoldType` in `Initialize`. See [category defaults][categories], [category lookup][profile-selection], [definition][definition], [initialize][initialize] and [GMod hold types][gmod-hold]. | If the gun tracks the grip and the **hands themselves** stay at the waist in an inappropriate state, inspect the effective client hold type and the operator model's activities/poses first. An offset cannot raise the hands. Compare the same operator with native gear; a low-ready stance alone is not proof of a bug. |
| World model and hand anchor | The [opaque world-model draw][gmod-draw] calls plain `DrawModel` for unposed profiles. When `pose` is present, it reads the owner's `ValveBiped.Bip01_R_Hand` bone matrix, moves along the hand's right/up axes, rotates about right/forward, overrides render origin/angles for the draw, then clears both. No valid hand matrix means plain drawing; there is no explicit hand attachment lookup and no custom translucent or first-person path in this SWEP. See [draw][draw] and the [TFA pose][tfa] (`right = 1`, `up = 0.5`, `pitch = -9`, `roll = 180`). | If the hand is correct and the **mesh** sits away from it, compare the normal engine draw with bone/attachment and model-origin reference markers. Check for a model-specific grip/orientation mismatch, missing or stale bone transform, or a different render pass/camera. Do not infer how the engine attaches a mounted model just from its path. Check a stock operator and the reported operator: [bot operators][operators] are selected separately from weapons. |
| Firing visuals vs hits | Server fire emits the source sound on the weapon, calls `DoAttackEvent` and [`MuzzleFlash`][gmod-flash] on the bot, and uses `GetShootPos`/`GetAimVector` for hitscan with `Tracer = 0`. Reload calls `DoReloadEvent`. No Potato code samples a weapon muzzle attachment or uses the client render offset for hit origin. See [attack and reload][attack]. | Inspect the flash/light separately from the barrel and the hit/impact; a temporary render override does not establish where the engine places an effect outside that draw. If only the light is misplaced, diagnose that effect, not grip or aim. Do not move the server shot origin, change hit rules or re-enable native effects to hide a visual mismatch. |

## Reproduction and implementation boundaries

1. **Reproduce and classify.** The maintainer reports the issue broadly, not on one identified gun (2026-12-29).
   Start with the common unposed draw path across ARC9, MW Base and TFA substitutes on the same stock operator,
   then a posed TFA control and a second rig. Compare native on each. Do not assume all profiles fail. Record the source
   and active runtime class on both realms (do not infer substitution from the toggle), world model, effective hold,
   pose/draw branch, operator model, stance and observer mode. Compare native vs Potato on a fresh loadout, as well as
   an unposed CS:S substitute vs a posed TFA original. Use a bounded dev-only sample of entity origin, hand transform,
   an available hand attachment such as `anim_attachment_RH`, and weapon `muzzle` if present; resolve attachment
   IDs on their correct entities and treat missing data as missing ([GMod attachment API][gmod-attachment]). One side
   view with grip and hand markers, and a short idle-to-fire clip, should distinguish pose from placement and effects.
2. **Choose one cheap fix for the confirmed layer.** For an animation mismatch, first test the correct supported
   category hold or fix a verified hold application issue on the runtime SWEP; keep native bases untouched. For a mesh
   mismatch, prefer a known-good model from the existing mounted set if the model policy permits it, or reuse the
   existing client draw with a calibrated per-model pose (not one world-Z lift shared by all weapons). Leave good
   stock draws alone. If a hand attachment works better on the affected rigs, test it with a guarded bone matrix and
   finally plain draw as fallbacks; validate index/matrix and render cleanup. Only cache stable IDs by owner/model
   with invalidation on change, never a stale animated matrix. No global hooks, extra model per bot, attachment tree,
   forced per-draw bone setup, per-tick networking or custom IK in this slice.
3. **Stop at the contract boundary.** Keep bot-only eligibility, stock approximation, source identity, native
   fallback and the host default. This follows [Weapons][weapons-design] d.1/d.4 and [Bots][bots-design] d.1/d.2.
   [Loadout design][loadout-design] d.15 describes the native build path; the merged [loadout API][loadout-api] records
   the bot-only stock exception. Do not extend it. An internal draw fix should need no new public method or wire data.
   If provider pose semantics, accepted assets or peer compatibility change, agree the delta through the orchestrator
   before implementation: [profile types][profile-type], [optional profile contract][profile-api] and the [readiness
   fingerprint][registration] (currently source/model/sound/ammo, not pose or hold). Do not assume matching readiness
   proves matching pose data; scalar profile changes are refused against existing stored definitions, while table
   fields such as `pose` are not compared or replaced there. Re-test with a fresh map, not a server-only reload.

Do not wait for a named pack or clip. Record camera, operator, weapon and movement state for each case.
Confirm intended idle/sprint low-ready versus firing stance only if
that distinction changes the fix. Ask separately before changing the CS:S/TFA model policy, adding a new asset or
changing fallback behavior. A standalone viewer test does not depend on new spectator routing: use an ordinary
third-person observer view first. Current restricted SnD follow uses `OBS_MODE_IN_EYE` with a fixed fallback
([spectator policy code][spectator]); coordinate chase-camera acceptance with the [SnD rework][snd], without changing
camera ownership, eligible targets or team restrictions here.

## Verification and acceptance

- **Tests first.** Preserve the [profile integration][profile-tests], [runtime/identity][runtime-tests],
  [give/build][give-tests], [readiness][ready-tests] and [loadout substitution][substitute-tests] suites, plus applicable
  [T-3.1–T-3.8 cases][test-map]. Add shared GLuaTest coverage for the actual fix: selection precedence for the reported
  model vs unaffected defaults, malformed or absent pose/anchor data as applicable, unchanged source fields and no
  native-path changes. If render glue changes, exercise a thin client probe for one draw, fallback and clearing both
  overrides even when the draw errors, plus owner/model changes if cached. Server GLuaTest does not verify engine
  pose, culling, effects or the spectator camera. Record RED/GREEN and run the normal runtime gates when authorized.
- **Visual and gameplay checkpoint.** In the same scene before/after, use a live external view and permitted
  third-person follow (when available), with listen host and a second client. Cover the reported combination, a stock
  and an affected/custom operator, ARC9 and MW CS:S models, a TFA original and fallback, and a pistol vs a long gun.
  At idle, aim/fire, walk, sprint, crouch, reload, switch, death and respawn, the visible grip should track the correct
  hand without a detached waist mesh, roll, clipping, duplicate draw or intermittent disappearance; long guns should
  read as supported when firing without forcing a constant raised idle pose. Check spectator target changes and fixed
  fallback separately. Check the light near the visible muzzle when visible, source shot sound and death icon/name,
  unchanged fire/reload/ammo/damage, native human view/hands and native fallback when a client lacks the model/sound.
  Inspect captures after a fresh map with the [authorized locked workflow][workflow], not after `pw_reload` alone.
- **Deck performance checkpoint.** Compare current Potato vs candidate first, with native-only as the reference,
  using the same map, camera, operator/weapon mix, bot count and firing workload, ready peer set and base profile
  settings. Verify the actual native/substitute counts; include a dense multi-bot firing scene. Repeat matched runs
  and report client frame mean/p95/p99 (and long-frame counts), server interval/CPU tails and draw/weapon costs;
  hook-only profiling does not include all weapon or engine draws. Accept no reproducible regression outside
  run-to-run variation versus current Potato, and retain the measured saving versus native where present. The
  [2026-11-29 investigation][perf] is a historical baseline, not a result for this follow-up.

[merged]: https://github.com/kitsunoff/privatewar/pull/50
[settings]: ../../addons/privatewar/lua/privatewar/modules/weapons_potato/shared.lua#L1-L9
[registration]: ../../addons/privatewar/lua/privatewar/modules/weapons_potato/shared.lua#L128-L193
[proposal]: ../../addons/privatewar/lua/privatewar/modules/weapons_potato/init.lua#L14-L30
[give]: ../../addons/privatewar/lua/privatewar/modules/loadout/init.lua#L69-L131
[loadout-api]: ../../docs/api/loadout.md#L186-L200
[runtime-adapter]: ../../addons/privatewar/lua/privatewar/weapon_adapters/pw_potato.lua#L1-L23
[definition]: ../../addons/privatewar/lua/privatewar/modules/weapons_potato/shared.lua#L41-L72
[death-notice]: ../../addons/privatewar/lua/privatewar/modules/weapons_potato/cl_init.lua#L3-L12
[arc9]: ../../addons/privatewar-arc9/lua/privatewar/weapon_adapters/arc9/sh_potato.lua#L3-L19
[mw]: ../../addons/privatewar-mwbase/lua/privatewar/weapon_adapters/mwbase/sh_potato.lua#L5-L36
[tfa]: ../../addons/privatewar-tfa/lua/privatewar/weapon_adapters/tfa/sh_potato.lua#L67-L93
[profile-selection]: ../../addons/privatewar/lua/privatewar/modules/weapons_potato/sh_profiles.lua#L1-L51
[categories]: ../../addons/privatewar/lua/privatewar/modules/weapons_potato/shared.lua#L18-L33
[initialize]: ../../addons/privatewar/gamemodes/privatewar/entities/weapons/weapon_pw_potato_base.lua#L26-L37
[draw]: ../../addons/privatewar/gamemodes/privatewar/entities/weapons/weapon_pw_potato_base.lua#L88-L108
[attack]: ../../addons/privatewar/gamemodes/privatewar/entities/weapons/weapon_pw_potato_base.lua#L46-L85
[operators]: ../../addons/privatewar/lua/privatewar/modules/operators/init.lua#L107-L148
[gmod-hold]: https://wiki.facepunch.com/gmod/Weapon:SetHoldType
[gmod-draw]: https://wiki.facepunch.com/gmod/WEAPON:DrawWorldModel
[gmod-flash]: https://wiki.facepunch.com/gmod/Entity:MuzzleFlash
[gmod-attachment]: https://wiki.facepunch.com/gmod/Entity:GetAttachment
[weapons-design]: ../../design/04-weapons.md#L40-L101
[bots-design]: ../../design/07-bots.md#L9-L18
[loadout-design]: ../../design/05-loadout.md#L207-L212
[profile-type]: ../../addons/privatewar/lua/privatewar/types/potato.lua#L9-L27
[profile-api]: ../../docs/api/adapter.md#L493-L516
[spectator]: ../../addons/privatewar/lua/privatewar/modules/lobby/sv_spectator.lua#L65-L94
[snd]: ../planned/snd-rework-research.md#investigation-tracks
[profile-tests]: ../../addons/privatewar/lua/tests/privatewar/integration_potato.lua#L54-L114
[runtime-tests]: ../../addons/privatewar/lua/tests/privatewar/weapons_potato.lua#L124-L194
[give-tests]: ../../addons/privatewar/lua/tests/privatewar/weapons_potato_give.lua#L146-L155
[ready-tests]: ../../addons/privatewar/lua/tests/privatewar/weapons_potato_ready.lua#L46-L142
[substitute-tests]: ../../addons/privatewar/lua/tests/privatewar/loadout_bot_substitute.lua
[test-map]: ../../docs/agent-test-map.md#weapon-adapters
[workflow]: ../../docs/agent-workflow.md#L105-L145
[perf]: ../../docs/perf-report.md#L634-L687
