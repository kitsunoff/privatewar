# Generated ARC9 bot loadouts

Implementation notes for the optional `privatewar-arc9` provider. Existing design decisions and human classes
are unchanged: `05-loadout.md` d.14–15, `04-weapons.md` d.1–4, `06-progression.md` d.2 and `07-bots.md` d.2.

## Host control and selection

- Game Setup exposes **BOTS_ARC9_LOADOUTS → Generate ARC9 loadouts**
  (`bots_arc9_loadouts.generate`, match-scoped, default on). Existing permission checking, schema validation,
  generated controls and match snapshots apply. Changes during a match take effect next match.
- The provider adds up to **18** candidates, three each of SMG assault, assault rifle, shotgun, LMG, sniper
  and pistol-only. It neither registers `classes/` entries nor modifies presets, hidden classes or custom classes.
  `bots.classes` continues to control its existing preset/player sources independently. Turning off generation
  restores that exact source policy; disabling/removing the integration has the same fallback.
- Candidates join the existing individual-class weighted draw, not a separate guaranteed bot allocation.
  The existing personality weights and `bots.classrepick` cadence remain. Explicit generated archetype metadata
  supplies the weight category for pistol-only and LMG builds; existing classes retain primary-category weights.
- Each candidate passes adapter static legality plus the existing `PW.Loadout.Validate(bot, loadout)` on every
  pool request, including match budgets, attachment caps, weapon/attachment bans, enabled items, slot filters,
  perk groups and `PW_ValidateLoadout`. Rejection removes the candidate, never trims it to fit or rerolls it.
  Bot progression is not consulted; no human unlock, purchase, class selection or storage path changes.

## Content defaults

All styles use the existing frag, flash and UAV / Counter-UAV / airstrike items. Knife discovery requires an
ARC9 melee weapon with the published knife hold type or knife class name. Without one, pistol-only candidates
are omitted rather than substituting a crowbar or another firearm. Other styles may omit an unavailable knife
or pistol backup. Missing categories are omitted; no weapon classes are invented or replaced.

| Archetype | Group 1 | Group 2 | Group 3 |
| --- | --- | --- | --- |
| SMG assault | Fleet Foot | Quick Draw | Quiet Steps |
| Assault rifle | Ready Up | Recoil Control | Continuity |
| Shotgun | Flash Guard | Sleight of Hand | Continuity |
| LMG | Flak Jacket | Sleight of Hand | Retaliation |
| Sniper | Soft Landing | Sightline | Ghost |
| Pistol-only | Flak Jacket | Quick Draw | Continuity |

Pistol-only has no primary: one pistol firearm, knife, grenades and normal perks. Flak Jacket resists explosives,
Quick Draw supports switching from grenades or the knife, and Continuity preserves streak progress on death.
There are no bot-only stat buffs.
LMG discovery recognizes curated `lmg` categories, the installed packs' English `SubCategory = Light Machine Guns`,
and MW2019's `_lm_` class family. ARC9's enum classifies those as assault rifles; the human catalogue is not
recategorized. Unknown packs keep their published category, not a speculative damage/magazine heuristic.
Published `ShootEnt` or gun `NotForNPCs = true` excludes scripted special guns: inspection found MW3 XM25/Thumper
projectile weapons mislabeled as SMG/shotgun and an NPC-disabled MW2019 minigun labeled as a shotgun. The knife's
`NotForNPCs` flag is intentionally irrelevant because the integration drives player-bot melee through normal input.

Builds retain integral/default parts and select up to two accessories from offered top-level empty slots,
using published optic/scope, muzzle, grip, stock or laser attachment categories. Receivers, ammo conversions,
weapon perks, underbarrel firearms and arbitrary cosmetic material swaps are not intentionally generated.
Slot discovery and adapter `Validate` establish static compatibility; ARC9 can still prune a conflict that is
only knowable on a live weapon. Spawn uses the existing `Apply` / `PrepareForBot` and partial-build repair path.
No live weapons are created during generation, avoiding first-`Give` model-loading stalls.

## Camouflage evidence and limits

The installed ARC9 reports version `1.0`. Read-only public table/source inspection found 163 attachments with
`CustomCamoTexture` / `CustomCamoScale`, including `camo_arc9_base_flat_blue` and `cod2019_camo_tiger_01`.
These publish `Category = universal_camo`. MW2019 M4 exposes its camo in adapter slot `13`; its knife uses `3`.
The installed `arc9_base/cl_drawmodel.lua`, `cl_model.lua` and `sh_bodygroups.lua` read processed
`CustomCamoTexture` into their model rendering path. This is ARC9 weapon camouflage, not entity `SetSkin`,
`SetMaterial` or `SetSubMaterial`. No third-party code was copied or private functions evaluated.

The provider chooses an offered `universal_camo` option only when its public attachment table actually contains
a nonempty `CustomCamoTexture`. The adapter recognizes that category as cosmetic (free and outside the attachment
cap), including installations whose `ARC9.CosmeticCategories` omits `universal_camo`. Unknown/rejected camouflage
falls back to the base appearance. Nested-only cosmetics are not traversed by this conservative generator.
Packs without a suitable top-level camo slot keep their normal appearance; not every generated weapon has a camo.

The mounted test asserts that actual `Apply` readback retains generated camos and that the live weapon's processed
`CustomCamoTexture` matches the chosen attachment. That establishes server build/texture state, not a visual or
remote-client acceptance checkpoint. Rendering quality, first-person/world-model support and P2P remain manual checks.

## Map lifecycle and performance

- Generation starts after `PW_WeaponsLoaded`, deferred until all registration listeners have completed.
  The precomputation is map-scoped even when inclusion is toggled off: toggling on later does not reroll a map.
- A coroutine yields between weapons, slots and option metadata reads. Each server Think gets at most 32 resumes
  and a cooperative 0.75 ms slice. Individual public addon calls cannot be preempted; the budget is not a hard
  promise that no frame exceeds 0.75 ms. The completion log records total work, maximum slice and frame count.
- Only a completed pool is published. Match startup and spawning never wait; pending, unavailable, empty or failed
  generation contributes nothing to the original pool. An error discards unpublished partial work and is not retried.
- Completed plain-data candidates survive same-map development reloads. An in-flight reload cancels its old coroutine
  and falls back for that map; a schema-version mismatch retires old data. Neither case silently rerolls candidates.
  A real map lifecycle gets a fresh state. Current adapter validation prevents reuse of removed/banned attachment data.
- Hooks and spawn repair receive copies, not ownership of cached builds. Cache contents are never saved to player
  files, networked as human classes or regenerated because match settings change.

## Tests

`bots_arc9_generated.lua` covers archetypes, fallback, actual camo representation, rejection, atomic publication,
time/resume limits, cache/reload/map keys, additive selection weights and settings. `bots_arc9_generated_rules.lua`
exercises the existing slot/budget/cap/ban rules and cache ownership. `bots_arc9_generated_native.lua` checks mounted
generation, live application/camouflage, current pool settings/budget/bans and progression independence.
Existing T-5.13 and hidden-class policy assertions remain in place; the latter explicitly turns off this independent
source when testing the old empty-source policy.

### Additive provider seam

`PW_BotLoadoutCandidates(bot: Player, candidates: PW.BotClassEntry[])` is a notification. A provider appends plain
entries and returns nothing; it must not replace or modify existing entries. The bot-loadout owner appends copies
that pass the existing current-match validator after notification dispatch. Existing presets/player classes are
built first and retain their ordering and source gates. No provider can skip the final validator through this seam.

## Mounted verification (2026-11-10)

On the Steam Deck, `PW_MAP=gm_construct PW_TEST_TIMEOUT=480 nix develop --command make test` passed
**1952 / 0 / 0** (passed / failed / skipped), 193 groups, 182.530 seconds, on runtime commit `1f3baa5`.
`nix develop --command make check` also passed, including type/lint, rules and tool/package/export self-tests.
The mounted generator produced 18 candidates in **198 Think slices**, **107.11 ms total CPU work**,
**1.67 ms maximum slice**. The native case retained and read back actual ARC9 camouflage texture state on
**13 generated builds** (not a count of unique textures).
No claim is made that these measurements pass gameplay, rendering or P2P human acceptance.

Ten isolated provider + ordinary match-validation calls (18 accepted candidates each) measured **5.21 ms mean**,
**5.66 ms maximum**; adapter legality alone averaged 0.53 ms. This cost is paid when building a bot's pool, not
every frame. Complete `PoolFor` calls with the session's existing human classes were much slower and noisy:
five-call batches measured 107.84 ms mean with generation off and 59.30 ms with it on. These are not a controlled
frame-time comparison or evidence that enabling generation accelerates the original pool. They include original
human-class harvesting/validation and cache/GC effects; the isolated provider number is the added-path measurement.
Broader bot-spawn performance acceptance remains pending; no original pool logic was rewritten to hide that cost.

The first full run reported 1950 passes and two failures from the new native case (an assertion plus its ensuing
timeout). Investigation identified unrelated human-upload repair inside the progression counter and same-tick test
weapon removal ahead of ARC9's deferred `PostModify` callbacks. The corrected fixture isolates human harvesting,
uses the public LIVE lifecycle, retains native weapons until callbacks drain, and keeps the original assertions.
All pure generator/rule cases and existing inherited tests passed in that first run as well.

A fresh-map 1280×720 screenshot confirmed the generated Game Setup toggle is visible, its label fits and its
default state is on. This was an agent UI check, not the user's visual/controller checkpoint.

The later [native match-start follow-up](bot-loadout-start-performance.md) found startup spikes that the earlier
provider microbenchmark did not establish or exclude. Functional gates are green, but startup-lag acceptance remains
blocked; do not treat the generation-slice measurements above as a match-start performance pass.

## TFA provider (T-3.7)

The optional `privatewar-tfa` addon ships the same provider for TFA Base weapons as the module
`bots_tfa_loadouts`, a file-by-file mirror of the ARC9 one (`changes/done/tfa-integration.md` section 5.8):

- Game Setup exposes **BOTS_TFA_LOADOUTS → Generate TFA loadouts** (`bots_tfa_loadouts.generate`, match-scoped,
  default on), with the same description, archetypes, perks, version handling, time slice (0.75 ms, 32 resumes)
  and atomic publication. Candidate refs are `generated:tfa:<category>:<variant>`, names `TFA <category> <variant>`.
- Weapons: TFA guns and melee weapons of the catalogue; projectile guns (`Primary.Projectile`), grenades and bows
  are excluded. A knife is a melee weapon with `IsKnife` or the knife hold type; without one, pistol-only
  candidates are omitted.
- Roles: `camo` for a cosmetic attachment (a `WeaponTable` that changes only visual keys); `optic`, `muzzle`, `grip`
  and `laser` from the name the option's own id gives through `PW.Tfa.SlotNames`. Ammunition, magazines,
  underbarrel launchers and unnamed options get no role. The option's id decides rather than its slot's name
  because packs may put sights, suppressors and launchers into one attachment slot.
- Builds: at most one camo and two accessories, accessories only in top slots without a class default, then the
  adapter's `Validate`; candidates pass `Legal` (adapter `Validate` clean) before they join
  `PW_BotLoadoutCandidates`. Completion is logged as `[PW] tfa: bot loadouts ...`.

`bots_tfa_generated.lua` covers the archetypes, unavailable content, roles, async publication, cache keys and the
setting.
