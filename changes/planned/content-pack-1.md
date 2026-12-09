# Content pack 1 (pilot): CS:S and Half-Life 2 mix

Status: `planned`  
Recorded: 2026-12-10

Approval (2026-12-10): the maintainer approved every design change proposed in this record and the recommended
default of every open question. This approves implementation; push, PR, merge to `main` and publication still need
separate approval.

Tracking, not authorization. Third-party content is referenced as Required Workshop items or a collection, never
copied into this repository (distribution model decided 2026-11-22; `CLAUDE.md`, "Third-party code").

## 1. User request

- [ ] Recorded (translated, 2026-12-09): assemble the first content pack; earlier groundwork exists
  (`notes/40-random-integration-pack-research.md`, `docs/guide/extending/content-pack.md`).

## 2. Maintainer decisions (2026-12-09)

1. A **small pilot**, not a large pack (reasons: every friend on a listen server downloads every item; each map
   costs data authoring and a Deck run; the pack pilots the battle pass system).
2. Vibe: **a mix of Counter-Strike: Source and Half-Life 2**.
3. Maps (Lake and Agency rejected as off-vibe):

| Map | Workshop | Size [api] | Notes |
| --- | --- | --- | --- |
| Dm_Deconstruct | [716950964](https://steamcommunity.com/sharedfiles/filedetails/?id=716950964) | 3.2 MB | Needs CS:S content; navmesh to generate |
| gm_hl_killhouse_v3 | [3835473681](https://steamcommunity.com/sharedfiles/filedetails/?id=3835473681) | 177.9 MB | Navmesh included; v1 [3546811912](https://steamcommunity.com/sharedfiles/filedetails/?id=3546811912) as fallback |
| TDM Postbellum | [3283190993](https://steamcommunity.com/sharedfiles/filedetails/?id=3283190993) | 31.3 MB | HL2 City 17 style |
| DE_CrookCounty | [1853685400](https://steamcommunity.com/sharedfiles/filedetails/?id=1853685400) | 112.9 MB | CS:S urban, two bomb sites, T/CT starts, navmesh [desc]; may be large for small TDM |

4. Operators: CSS Terrorists Enhanced ([383977787](https://steamcommunity.com/sharedfiles/filedetails/?id=383977787),
   2.7 MB) and CSS Enhanced Special Forces ([3387382988](https://steamcommunity.com/sharedfiles/filedetails/?id=3387382988),
   13.2 MB).
5. Ours in the pack addon: map data (spawns; DOM/Hardpoint objectives authored separately), one playlist, the pilot
   battle pass (20 to 30 tiers), calling cards (original art), curated camos from the integrated weapon packs
   (`WEAPON.Camos`).
6. Reserve for pack 2: gm_floodgate ([1524274781](https://steamcommunity.com/sharedfiles/filedetails/?id=1524274781),
   7.3 MB) and gm_strife ([1916552136](https://steamcommunity.com/sharedfiles/filedetails/?id=1916552136), 5.4 MB),
   pure HL2 vibe, navmesh to generate with `navgen`.

Approximate subscription size for a friend: about 340 MB. No Deck measurements yet.

## 3. Additional research input (2026-12-09)

New candidates found beyond `notes/40` (subagent, Steam Web API, [api] sizes and subscribers; navmesh and dependencies
[desc]): DE_CrookCounty 1853685400, dm_infrapontis 2984467414, de_Nightfever 3509742306, gm_wastewater_basin 3238456445,
cs_central 3664457898, dm_sunburst_V2 3611388549, gm_floodgate 1524274781, gm_strife 1916552136, de_airstrip_css
2407547147. Add them as a section of `notes/40` (or a follow-up note) with the full table during implementation.

## 4. Work

- [ ] Pack addon `addons/privatewar-pack1/` (name open) with `addon.json` (`servercontent`), no third-party files.
- [ ] Read the real BSP names after installing each item on the Deck; record them.
- [ ] Map data `maps/<bsp>.lua` per map: team spawns, FFA spawns, DOM flags, Hardpoint zones, SnD sites where the map
  supports it (CrookCounty); generate navmeshes where missing (`navgen`).
- [ ] Operators: one `models/<id>.lua` per model (path read from the installed addon, `Price`/`Unlock`/`Rarity` set by
  the maintainer), checking `player_manager.AddValidModel`.
- [ ] Playlist (name in the CS:S + HL2 vibe, proposed by the implementer) over the four maps; modes TDM, KC, DOM, HP,
  SnD where data exists.
- [ ] Pilot pass `passes/<id>.lua` (depends on [Battle passes](battle-passes.md)): 20 to 30 tiers of cards, camos,
  operators, some XP/CR; 6 to 10 pass challenge templates with `Pool = "none"`.
- [ ] Calling cards: original art (art brief in the CS:S + HL2 vibe).
- [ ] Workshop collection or Required items list for the pack page (publication needs separate approval).
- [ ] Deck run per map: load time, frame times with bots (`notes/40` §3 heuristic), navmesh coverage.

## 5. Mandatory test cases

- [ ] Map data files pass validation (`PW.Map` loaders) for each BSP; `PW.Map.ModeFits` gives the intended modes.
- [ ] The playlist resolves only installed maps and survives a missing item with a readable reason.
- [ ] Operator entries register only when their model is valid; bots can use them.
- [ ] The pilot pass validates (see battle passes mandatory cases).

## 6. Open questions

1. Pack name and playlist name.
2. Prices and unlock levels of the operators.
3. Whether the pack requires CS:S content explicitly on its page (Deconstruct and CrookCounty need it).

## 7. Gates

`make check`, `make test`; Deck runs per map; human playtest with friends (download size and join flow).

## Related

- [Research: Random Integration Pack 1](../done/random-integration-pack-research.md).
- [Battle passes](battle-passes.md).
