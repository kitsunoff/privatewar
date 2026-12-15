# Private War: Crossfire (Content Pack 1 pilot)

Crossfire is an optional Private War addon. It adds a paid pass and original art, with the mood of Counter-Strike:
Source and Half-Life 2. Crossfire Patrol offers the audited Killhouse v3 layout when the map and its navmesh are
mounted, and otherwise stays unavailable. No core, weapon base, net protocol or default playlist changes are required.

## Local development install

1. Use a Private War build with the battle pass system. The pilot does not require the redesigned pass track previews.
2. With Garry's Mod stopped, copy this **entire** `privatewar-pack1` directory into `garrysmod/addons/` on the server
   and on every client used for the test. Keep both `lua/privatewar/` and `materials/privatewar_pack1/cards/` under
   that same addon directory. Install the core addon separately. This is a local source install, not `dist/`.
3. Start a supported stock map on Private War. The PASSES tab should offer **Crossfire Pass**; without a working
   economy it is free. Select it, finish matches, and inspect the weekly objectives and tier rewards in PASSES and
   claimed cards in LOADOUT. With the original Killhouse v3 map and its NAV mounted at startup, **Crossfire Patrol** should offer
   TDM and Kill Confirmed. Without those files the server logs why the playlist is unavailable. Workshop contents
   do not block the pass.
4. A native verification build must also mount the core GLuaTest suite and run the `PW Content Pack 1: Crossfire pilot`
   group with the pack present. Do not count a skipped group (pack unmounted) as a pack test.

Do not use the current `make package` output for this pilot. The staging script copies the pack Lua but only copies
calling card PNGs from the **core** addon; the verifier also rejects integration card PNGs. Facepunch's
[gmad file whitelist](https://github.com/Facepunch/gmad/blob/master/include/AddonWhiteList.h) does list
`materials/*.png`. Before publication, add a narrow pack-specific PNG staging/verification rule with positive and
negative package fixtures, verify all eight PNGs in the produced GMA, list the external Workshop items as dependencies,
then test a fresh client's download, mounting and materials.
A missing card at boot is rejected rather than offered as broken art; a reached tier's missing card is replaced by
50 CR when the economy is on, not restored automatically after that tier's receipt is spent.

## Pass

- Entry: 9,000 CR for new buyers; existing owners keep access. The 24 stable tiers cost 222,000 total pass XP
  (3,500 to 15,000 per tier).
- Guaranteed track unchanged: eight pack-exclusive calling cards, 19,350 account XP and 1,200 CR before any
  missing/duplicate-card fallback. With the original operator assets mounted, model milestones are Arctic (tier 4),
  SEB (8), Guerilla (12), SWAT (16), Leet (20) and Phoenix (24). They have no individual price or level unlock.
- Reached milestones grant only the operator, even if their original tier was claimed on an older build or the pass
  is not active. Missing models or insufficient storage defer the grant without replacement credits or a tier
  receipt. Unclaimed item rewards on currently accessible passes, including future Vanilla Pass tiers, take
  priority. This does not reserve capacity for packs installed or paid passes purchased later. Install the originals
  on both the server and clients; a local preview cannot confirm the host has the model.
- Standard Private War policies still apply: with the economy off, the pass is accessible without a purchase,
  but milestones still require pass XP. The sandbox `unlockall` setting may let humans equip mounted models
  without earning the grant; it does not award the model entitlement or purchase the pass.
- Four weekly selections from eight pass-only templates: kills, headshots, hipfire kills, matches, wins, assists,
  multikill medals and streaks earned. Each completion grants 3,000 pass XP and 250–650 account XP, no CR.
- Challenges do not require this pack's maps, a particular SWEP or a particular objective mode. Streak and medal
  objectives still need those ordinary Private War features enabled. Pacing is an authoring target, not playtest data.
- Final 512 × 128 PNGs are in `materials/privatewar_pack1/cards/`; editable SVGs in `art/`. Regenerate a PNG with
  `rsvg-convert --output materials/privatewar_pack1/cards/sector_gate.png art/sector_gate.svg` (DejaVu fonts for text).

## External content inventory

Sources: public Workshop pages and a separate authorized local probe on 2026-12-10. `steamworks.DownloadUGC`
returned six original GMA files, then `game.MountGMA` exposed the listed paths in both realms. No subscription is
implied. Local copies of the downloaded archives were verified by size and hash, but their presence alone did not
make them mount on a fresh launch; the probe mounted them explicitly. The byte counts are for the GMA files, not
network transfer size or a friend's join measurement. Mount alone is not evidence of usable game content. The pack does not download or
bundle any item. Use the originals, not repacks.

| Workshop item | Workshop display | Local GMA bytes | Mounted evidence |
| --- | --- | --- | --- |
| [Dm_Deconstruct (716950964)](https://steamcommunity.com/sharedfiles/filedetails/?id=716950964) | 3.441 MB | 10,304,479 | `maps/dm_deconstruct.bsp`; no bundled `.nav` listed. |
| [gm_hl_killhouse_v3 (3835473681)](https://steamcommunity.com/sharedfiles/filedetails/?id=3835473681) | 186.565 MB | 186,565,306 | `maps/gm_hl_killhouse_v3.bsp` and matching `.nav`. |
| [TDM Postbellum (3283190993)](https://steamcommunity.com/sharedfiles/filedetails/?id=3283190993) | 32.918 MB | 32,917,790 | `maps/tdm_postbellum.bsp`; no bundled `.nav` listed. |
| [DE_CrookCounty (1853685400)](https://steamcommunity.com/sharedfiles/filedetails/?id=1853685400) | 112.893 MB | 112,893,040 | `maps/de_crookcounty.bsp` and matching `.nav`; the mounted `de_crookcounty_sunny` variant is not in the pilot. |
| [CSS Terrorists Enhanced (383977787)](https://steamcommunity.com/sharedfiles/filedetails/?id=383977787) | 2.914 MB | 8,159,231 | Four candidate `_player.mdl` paths; their ragdolls and props are not operator candidates. |
| [CSS Enhanced Special Forces (3387382988)](https://steamcommunity.com/sharedfiles/filedetails/?id=3387382988) | 13.850 MB | 13,850,161 | SEB and SWAT models, each with a separate `_arms.mdl`. |

Totals: 352.581 MB displayed; 364,690,007 local GMA bytes, excluding CS:S. Deconstruct and Terrorists returned
legacy cache archives; their sizes differ from the page. Deconstruct and CrookCounty authors require CS:S content;
this probe did not detect the official `cstrike` game mount. Killhouse v3's author lists no required content and
Terrorists Enhanced's author says that its models do not need a CS:S mount. AI nodes are not a navigation mesh.
[Killhouse v1 (3546811912)](https://steamcommunity.com/sharedfiles/filedetails/?id=3546811912) is a reserve only,
not another dependency or an automatic substitute. Credits do not confer rights to redistribute any item.

The six admitted body paths (model and dependency checks, not an in-match animation or hands verification):

- Terrorists: `models/sirgibs/ragdolls/css/terror_arctic_player.mdl`, `terror_guerilla_player.mdl`,
  `terror_leet_player.mdl`, and `terror_phoenix_player.mdl` in the same directory.
- Special Forces: `models/css_seb_swat/css_seb.mdl` and `models/css_seb_swat/css_swat.mdl`. The c_hands base is
  credited, not explicitly marked required. The author reports a SWAT registration rename in the
  [Special Forces bug thread](https://steamcommunity.com/workshop/filedetails/discussion/3387382988/594009912331215256/);
  reports of an absent SWAT entry and broken SEB hands make file presence alone insufficient.

On the tested mount, the server accepted all six models and both arms files with `util.IsValidModel`, and the client
instantiated all eight at their exact paths. The six body models reported a pelvis bone and an idle sequence. None
of the paths appeared in `player_manager.AllValidModels()` in either realm during that probe. In a separate early
mount on a fresh launch, the client registered `CSS_Arctic_Enhanced`, `CSS_Guerilla_Enhanced`, `CSS_Leet_Enhanced`,
`CSS_Phoenix_Enhanced`, `Css_enhanced_seb` and `Css_enhanced_swat`; the server still registered none. This confirms
asset presence and client registration, but not animations or hands in a match. Private War admits the six exact
body paths through its `MODEL` kind and reserves those paths so stock aliases cannot bypass the pass. It does not
add `player_manager` registrations or select the separate CT arms. Without a server-side hands mapping, native
Garry's Mod falls back to citizen hands; weapon-base behavior and real match animations still need a playtest.

## Map authoring and remaining gates

Killhouse v3 has the pack's only audited spawn layout. It keeps the eleven original spawn positions and yaws in the
measured west/east banks (5/6). All starts had ground and standing clearance and a NAV area within 2 units. With 3,762
loaded areas, directed ordinary NAV adjacency connected all 30 opposing start pairs in both directions. None of
30 opposing eye-height world-brush rays had direct exposure; this does not test dynamic doors or blockers.
The client resolved all 85 non-tool BSP material references in the probe. Observed readiness for one level change
was 87.302 seconds; this includes readiness polling and is not a frame-time or bot performance benchmark.

An earlier probe found 20 T and 20 CT clear Deconstruct starts and 22 clear generic Postbellum starts; neither loaded
a navmesh in that run. A later Deconstruct probe loaded a navmesh and sampled three DOM/Hardpoint objective centers
at 32-unit intervals; the temporary Hardpoint layout passed activation. This is limited sampled evidence, not proof
of complete floor separation or a native objective match. The Deconstruct map data keeps auto-detected spawns and has
no audited-spawn marker, so it does not enter Crossfire Patrol. CrookCounty loaded 2,487 nav areas but the readiness
probe timed out before the structured spawn and materials checks. Its CS:S requirement remains unresolved.

Crossfire Patrol uses the public playlist resolver with TDM and KC only; it checks the four verified BSP names.
Each candidate must mount as a BSP with a matching NAV file and have an enabled map registry entry with
`Pack1Audited = true` and finite authored spawn definitions for both teams. Add the marker **only after** validating
that Workshop BSP's geometry and nav connectivity in game; a NAV file alone does not prove that bots can use it. Do not copy layouts from similarly named maps. If none qualify, the resolver
reports the rejected candidates and never treats an empty pool as the default map list. It can start a session with
a strict subset; if one admitted candidate later fails its gate, the playlist is suspended. Adding candidates to a
resolved pool requires a new session.

Next, playtest operators and validate camos from the integrated weapon registry; test spawn hulls, navmesh and bot
paths on each map, then validate objective layouts in real mode checks. The candidate Deconstruct DOM and Hardpoint
data have not been played in a native match; S&D has no Deconstruct layout. Crossfire Patrol remains TDM and KC only.
Measure load times and performance with bots, then test a fresh friend join and pass purchases, receipts and previews.
Source/asset checks do not establish any of these game results.
