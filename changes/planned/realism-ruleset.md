# Realism ruleset (Firearms: Source ARC9 playlist)

Status: `planned`

Recorded: 2026-12-10

Approval (2026-12-10): the maintainer approved every design change proposed in this record and the recommended
default of every open question. This approves implementation; push, PR, merge to `main` and publication still need
separate approval.

Reviewed 2026-12-25: the base playlists have merged; Realism remains separate. Paths without a prefix are relative to
`addons/privatewar/lua/privatewar/`; references taken at `c0c9502`.

## December 27 revision

The current target is **GMOD REALISM**. Offer it only when `arc9_fas` (ARC9 Firearms: Source) is installed and has
usable registered weapons. Restrict players and bots to the FAS weapon pool, with built-in curated FAS loadouts.
Keep the prior objective-only map/mode policy and the approved 0.75 walk/run multipliers unless separately revised.

- **Shared gameplay:** 35 max and spawn HP, no health regeneration, slower movement, fast stamina depletion, and
  no sprint immediately after jumping. The sprint drain and exact release condition for the jump restriction
  need an implementation brief; do not silently introduce a permanent sprint lock or affect ordinary matches.
- **Shared HUD:** hide ammo counts, health, equipment counts and hitmarkers. Keep the earlier unlock/streak
  exceptions. Do not treat this as a new decision about killcam or radar behavior beyond the existing reduced-HUD
  policy; resolve any remaining ambiguity explicitly before changing those surfaces.
- Reuse the same rules for [Hardcore](hardcore-ruleset.md), independent of FAS. Separate rule implementation from
  pack membership and preset authoring. The sections below retain the earlier approval and implementation sketch;
  use this revision where it supersedes them, not as evidence that the expanded settings already exist.
- Extend the mandatory checks below with no regeneration, bounded stamina and jump restrictions, the specifically
  hidden HUD elements, and teardown/ordinary-playlist regression coverage. Verify the FAS presence/absence and
  that unrelated ARC9 weapons are excluded.

## 1. User request

- [ ] Recorded (translated, 2026-12-09): a GMod realism playlist with the Firearms: Source ARC9 weapon pack (heavy
  recoil): 35 HP, movement speed cut by 25 %, objective modes only.

## 2. Maintainer decisions (2026-12-09)

1. Players: max and spawn health 35, walk and run speed x0.75.
2. Modes: objective modes only (Domination, Hardpoint, Search and Destroy) where map data exists.
3. HUD reduced: everything hidden **except unlock popups and killstreaks**.
4. Delivered as the "Realism" playlist of `privatewar-arc9`, available only when Firearms: Source ARC9 is installed;
   5 hand-curated preset classes (see [Weapon-base playlists](../done/weapon-base-playlists.md)).
5. `docs/playlists.md` states that Hardcore is not shipped because no health/damage schema exists; this record adds
   the schema through `player_overrides`.

## 3. Design changes approved on 2026-12-10

- [ ] **D-RL1, `design/02-modes.md`:** new playlist-scoped settings, applied through the existing
  `PW_PlayerOverrides` question (`docs/api/player-overrides.md`: `maxHealth`, `spawnHealth`, `walkSpeedMult`,
  `runSpeedMult`):

```diff
+   - Playlist settings `rules.maxhealth`, `rules.walkmult`, `rules.runmult` (defaults: engine health, 1, 1) are
+     answered by a core `player_overrides` provider for every player and bot during the match.
+   - Playlist setting `hud.reduced` (default off): hides every HUD element except those that declare
+     `HUDELEMENT.Reduced = true` (unlock popups and killstreaks).
```

- [ ] **D-RL2, `design/09-hud.md`:** `HUDELEMENT.Reduced` flag; `hud/popups.lua` (unlocks) and `hud/streaks.lua` set it.
- [ ] **D-RL3, `docs/playlists.md`:** replace "Hardcore is not shipped" with the new rules settings; Hardcore itself
  stays unshipped unless requested.

## 4. Shape

- [ ] Provider: a small core module `match_rules` extension or new `rules_overrides` answering `PW_PlayerOverrides`
  from the active playlist settings; composes with perks (`PW.Stat(ply, "move_speed")`) as documented.
- [ ] HUD filter: the HUD module skips elements without `Reduced` while `hud.reduced` is on; the scoreboard (held Tab)
  stays available.
- [ ] Playlist file `addons/privatewar-arc9/lua/privatewar/playlists/realism.lua`: modes `dom`, `hardpoint`, `snd`;
  settings `rules.maxhealth = 35`, `rules.walkmult = 0.75`, `rules.runmult = 0.75`, `hud.reduced = true`; `Weapons`
  pool = Firearms: Source ARC9 classes; 5 curated `Classes`.
- [ ] Bots: same overrides; check that bot combat tuning still works at 35 HP (time to kill drops sharply).

## 5. Steps (TDD)

- [ ] Override provider tests; implement.
- [ ] Reduced HUD filter tests; implement.
- [ ] Playlist and curated classes (after the pack ID and classes are known).

## 6. Mandatory test cases

- [ ] With `rules.maxhealth = 35`, players and bots spawn with 35/35; without the setting, ordinary health.
- [ ] Walk/run multipliers compose with perk move speed and are released after the match.
- [ ] `hud.reduced`: only `Reduced` elements draw; unlock popups and streaks still draw.
- [ ] The playlist samples only objective modes with map data.
- [ ] Not available without Firearms: Source ARC9 installed (one readable log line).

## 7. Open questions

- Health regeneration is disabled and hitmarkers are hidden per the December 27 revision.
- Confirm killcam and radar behavior if the existing reduced-HUD rule does not settle their separate surfaces.

## 8. Gates

`make check`, `make test`; human playtest (feel at 35 HP with heavy recoil, bot fairness).

## Related

- [Weapon-base playlists](../done/weapon-base-playlists.md).
