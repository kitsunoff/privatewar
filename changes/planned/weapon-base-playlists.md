# Weapon-base playlists with preset loadouts

Status: `planned`  
Recorded: 2026-12-10

Approval (2026-12-10): the maintainer approved every design change proposed in this record and the recommended
default of every open question. This approves implementation; push, PR, merge to `main` and publication still need
separate approval.

Tracking, not authorization: section 3 needs approval. Paths without a prefix are relative to
`addons/privatewar/lua/privatewar/`; references taken at `c0c9502`.

## 1. User request

- [ ] Recorded (translated, 2026-12-09): playlists such as "TFA Only", plus, if the TFA CoD4 pack is installed, a
  playlist with only that pack's guns; "ARC9 Only" and a separate GMod realism playlist with the Firearms: Source ARC9
  pack (heavy recoil); "MW Base Only". Put the installed-content check into each integration. At the start of such a
  playlist give players 5 loadouts, replacing the defaults such as `run_and_gun`.

## 2. Maintainer decisions (2026-12-09)

1. Playlists ship in their integration addons, with their own presence checks:
   - `privatewar-tfa`: "TFA Only"; "TFA CoD4" when the TFA CoD4 pack is installed.
   - `privatewar-arc9`: "ARC9 Only"; "Realism" when Firearms: Source ARC9 is installed (rules in
     [Realism ruleset](realism-ruleset.md)).
   - `privatewar-mwbase`: "MW Base Only".
2. Custom classes with weapons outside the playlist's pool are **locked for the match** (not auto-substituted).
3. Players get **5 preset loadouts** from the pool for the match, replacing the default presets (`assault`,
   `close_quarters`, `run_and_gun`).
4. "X Only" presets are **generated deterministically** by category from the pool (consistent with
   `starter-loadouts-per-base.md` decision 1). "TFA CoD4" and "Realism" presets are **hand-curated**.
5. Workshop IDs of the TFA CoD4 pack and the Firearms: Source ARC9 pack are found by subagents (Workshop search, then
   the Deck's installed addons through `make lua-eval` when the game runs).

## 3. Design changes requiring approval

- [ ] **D-WP1, `design/02-modes.md` playlists:** new optional fields

```diff
+   - `PLAYLIST.Weapons` (optional): the weapon pool of the playlist, either `{ bases = { "arc9" } }`,
+     `{ classes = { ... } }`, `{ prefixes = { "tfa_cod4_" } }` or a function `(class, weapon) -> boolean`.
+     While such a playlist runs, only pool weapons are offered and equipped, for humans and bots.
+   - `PLAYLIST.Classes` (optional): exactly the preset classes offered during the playlist (a list of class ids,
+     or a function returning generated class tables). They replace the default presets for the match.
+   - `PLAYLIST:IsAvailable()` already gates presence; integrations use it for pack detection.
```

- [ ] **D-WP2, `design/05-loadout.md` d.13/d.14:** during a playlist with `Weapons`, a saved custom class containing
  a weapon outside the pool is shown locked with the reason "Not allowed in `<playlist>`"; bot loadouts draw only from
  the pool; generated playlist presets are not saved to the player's classes.
- [ ] **D-WP3, `docs/api/modes.md` "Playlists" and `docs/playlists.md`:** contract for both fields.

## 4. Shape

- [ ] Pool resolution (pure, `modules/playlists/sh_pool.lua`): `_ResolvePool(spec, catalog)` over the registered weapon
  catalog (class, adapter id, category). Frozen at match start.
- [ ] Enforcement points: class validation (`PW_ValidateLoadout`), class picker visibility (locked state), spawn
  loadout give, bot loadout generators (`modules/bots_*_loadouts`, `bots_loadouts`), store/gunsmith unaffected.
- [ ] Generated presets (pure, shared with `starter-loadouts-per-base.md`): five archetypes, for example Assault (AR +
  pistol), Close Quarters (SG + pistol), Run and Gun (SMG + pistol), Support (LMG + pistol), Marksman (sniper or DMR +
  SMG/pistol); deterministic pick: lowest unlock level, then class byte order; an archetype without weapons is
  skipped and the next fallback archetype fills the slot.
- [ ] Unlocks: preset weapons are usable during the playlist regardless of the player's unlocks (proposed; see open
  questions), via a scoped `PW_UnlockOverride` answer limited to the match.
- [ ] Pack detection: Workshop id via `engine.GetAddons()` (`wsid`, `mounted`) with a class-prefix fallback.

## 5. Files

| File | Change |
| --- | --- |
| `modules/playlists/sh_pool.lua`, `init.lua`, `shared.lua` | Pool and classes fields |
| `modules/loadout/*` | Validation and locked state |
| `modules/bots_loadouts`, `bots_*_loadouts` | Pool filter |
| `addons/privatewar-tfa/lua/privatewar/playlists/tfa_only.lua`, `tfa_cod4.lua` (+ curated classes) | New |
| `addons/privatewar-arc9/lua/privatewar/playlists/arc9_only.lua`, `realism.lua` (+ curated classes) | New |
| `addons/privatewar-mwbase/lua/privatewar/playlists/mwbase_only.lua` | New |
| `docs/playlists.md`, `docs/api/modes.md` | Contract |

## 6. Steps (TDD)

- [ ] Pool resolution tests; implement.
- [ ] Locked custom classes and preset replacement tests; implement.
- [ ] Bot pool filter tests; implement.
- [ ] Generated presets tests (shared picker); implement.
- [ ] Integration playlists and pack detection; curated classes after the pack IDs are known.

## 7. Mandatory test cases

- [ ] A pool by base admits only that adapter's weapons; by prefix only matching classes.
- [ ] During the playlist the class picker shows exactly the playlist presets plus custom classes, the latter locked
  when any weapon is outside the pool.
- [ ] Spawning with a locked class is refused server-side; the player gets the first preset.
- [ ] Bots receive only pool weapons.
- [ ] Generated presets are byte-identical for identical installed content; a missing archetype falls back.
- [ ] Without the base or pack installed the playlist is not available and logs one readable reason.
- [ ] After the playlist ends, default presets and custom classes are back unchanged.

## 8. Open questions

1. Preset weapons and unlocks: usable regardless of unlocks during the playlist (proposed), or only unlocked ones?
2. Attachments on generated presets: none (proposed) or a fixed deterministic build?

## 9. Gates

`make check`, `make test`; Deck run of each playlist with its base installed.

## Related

- [Starter classes per installed weapon base](starter-loadouts-per-base.md): shared deterministic picker.
- [Realism ruleset](realism-ruleset.md).
