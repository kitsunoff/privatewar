# Shipped playlist rotations

The user delegated these concrete content/calendar choices on 2026-11-11. These are offline host-UTC calendars,
not local time, uptime or online events. Intervals include their start and exclude their end, repeating weekly
unless marked daily. Availability is sampled outside matches under the existing playlist contract.

| Rotation | UTC window | Modes (equal weights) | Bot fill target |
| --- | --- | --- | --- |
| Shipment 24/7 Weekends | Saturday 00:00–Monday 00:00 | TDM, KC; DOM/Hardpoint only with eligible authored data | 12 |
| Ground War TDM 24 | Friday 18:00–Monday 00:00 | TDM | 24 |
| Infected | Daily 18:00–24:00 | `pw_infection` | 12 |
| Small Map Moshpit | Monday 00:00–Saturday 00:00 | TDM, KC, DOM, Hardpoint, each only where eligible | 8 |
| Objective Chaos | Tuesday 00:00–Friday 00:00 | DOM, Hardpoint, each only where eligible | 12 |
| Free-for-All Frenzy | Monday 00:00–Sunday 00:00 | FFA | 8 |

On Wednesday 2026-11-11, Small Map Moshpit, Objective Chaos and Free-for-All Frenzy are active all day with stock
enabled content and `gm_construct` installed. Infected is active after 18:00 only with its dependencies. The
pre-existing always-active Free for all and TDM & FFA playlists remain unchanged. Upcoming cards use the existing
48-hour rule, and Custom remains last. No live server/UI observation is claimed here.

## Maps and dependencies

- Standard pool: installed curated `PW.MapList.GetList()` maps plus installed `gm_construct`, `gm_flatgrass` and
  installed Shipment candidates. This fallback does not modify the host's curated list or whitelist.
- Shipment candidates are actual mounted `maps/*shipment*.bsp` files with an underscore/hyphen-delimited
  `shipment` token, not a guessed BSP id. No map downloads, aliases or authored objective layouts are invented.
  Names outside this discovery convention are not promised compatible. Shipment weekends use only that pool.
- Small Map Moshpit uses only installed `gm_construct` and discovered Shipment maps. Flatgrass is excluded.
  This is a compact activity preset on existing content, not a claim that all of Construct is a competitive arena.
- Every composition filters enabled concrete modes and `PW.Map.ModeFits` pairs. Only maps with at least one
  fitting mode and modes with at least one fitting map survive startup. Sampling continues to filter individual
  pairs, so DOM/Hardpoint cannot be sampled on a Shipment without authored objective data. The repository ships
  authored objective layouts for `gm_construct` and 18 Counter-Strike: Source maps (`lua/privatewar/maps/`); no
  other objective map availability is assumed.
- Admission and availability also call the same read-only `PW.Match._CheckDependencies` used by core start.
  Required modules/actions must be valid and not failed. Resolved Base declarations follow core's normal
  inheritance; nested dependency declarations are not recursively traversed because core does not traverse them.
  Malformed declarations are rejected by core, not interpreted as a new optional-dependency syntax.
  Applied enable snapshots and hard failures are respected; re-enabling a ConVar does not repair a hard failure.
  Pending enable-ConVar edits still take effect at core's existing boot/new-match boundary, not immediately on
  availability polling. This check does not mutate live registries or bind a match dependency snapshot.
  The server's default `Pick` eligibility repeats the core dependency check for every sampled candidate, so loss
  of one mode's requirement cannot select that mode while another mode keeps the rotation active. Recovery can
  sample that mode again without changing the frozen pool. Custom injected sampling predicates remain unchanged.
- Infection requires the separate `privatewar-infection` addon, its enabled `pw_infection` mode,
  `pw_infection_rules`, `teams`, `loadout`, `operators`, `player_overrides`, `match_rules`, `lobby`, native
  `weapon_fists` and at least two server slots. No substitute infection mode or melee weapon is supplied.
- Missing startup dependencies reject only that rotation with a readable console reason. It is not published as
  an empty active/upcoming card. Content loss after resolution suppresses availability and its next boundary.
  Pools remain fixed for the session; newly mounted/enabled content needs a fresh startup, not a promised reload.
- Bot play still requires usable navmesh and enough server slots; normal start/nav generation gates remain.
  Ground War means ordinary TDM with a fill target, not vehicles or new Ground War rules. Existing quota reserves
  one slot and caps bots: at maxplayers 12 with one human, the 24-player target produces at most ten bots. No playlist
  changes maxplayers. The existing lobby warning reports insufficient slots for the requested fill.

## Match settings and limitations

Ground War overrides `tdm.scorelimit = 150`, `tdm.timelimit = 900`. FFA Frenzy overrides `ffa.scorelimit = 25`,
`ffa.timelimit = 300`, `ffa.respawndelay = 1`. The fill targets above count humans and bots together.
Playlist matches default to Veteran unless the author sets `bots.difficulty` explicitly. Other unmentioned
settings keep their ordinary values. Playlist overrides do not edit the host's Custom Game settings.

Hardcore is TDM with 35 spawn and maximum health, no passive regeneration, normal movement and unrestricted
weapon-base selection. Ordinary unlock, ban and budget checks still apply. Radar, hitmarkers, vitals, ammo,
equipment counters, score popups and medals are hidden. Streaks, unlocks and the scoreboard remain available.
Hardcore requires no weapon pack. One in the Chamber remains absent.

## Weapon-base rotations

The optional `privatewar-tfa`, `privatewar-arc9` and `privatewar-mwbase` addons declare TFA Only, ARC9 Only and
MW Base Only, respectively. The UTC week starts with TFA (Monday and Tuesday), followed by MW Base (Wednesday
and Thursday) and ARC9 (Friday through Sunday). Each switch is at 00:00 UTC. These TDM/FFA rotations use the
exact registered adapter id, not a pack title
or class-name prefix. The adapter and enough legal weapons must be installed on the server; the rotation is
unavailable if five distinct classes cannot be offered. Missing archetypes use other legal primary and pistol
combinations, or a primary without a pistol, from the same pool. No attachments are generated. Only these three
official rotations can loan level-gated weapons, with no paid or reward items included in the loan.

In the match picker, these five presets replace normal presets. A custom class with a weapon outside the pool
is kept and displays `Not allowed in <playlist>`. Selecting a locked class does not change the player's pick;
without an eligible match pick the first eligible preset is used on spawn. The server only loans weapons while
giving the exact preset to its player or bot in LIVE. Copies in custom classes and ordinary pickups keep normal
unlock rules; host bans and budget still apply. Normal classes, progression and host settings are not edited. Ordinary picks return on the same map; as with other rotations, a normal
server-side pick itself does not persist across `changelevel`. TFA CoD4 and ARC9 Firearms: Source/Realism are not
enabled by these declarations.

See the [API contract](api/modes.md#weapon-pools-and-scoped-presets) for admission and restore.

## GMOD REALISM

This separate ARC9 playlist runs TDM with 35 HP, no passive regeneration, 75% walk and run speed, sprint
stamina and a reduced HUD. It checks known Firearms: Source classes against their ARC9 base, category and
view model. A matching class prefix alone is insufficient. Players and bots share the same restricted pool.

Assault, Flanker, Breacher, Overwatch and Anchor each need a legal starter. A banned weapon is skipped in
favour of another eligible weapon for the same role. Anchor may use a rifle if no starter LMG is available.
If any role cannot be filled the playlist is unavailable. No levels are loaned.

## Verification

`playlists_content.lua` adds composition, missing dependencies, map eligibility, schema, UTC exact-boundary,
repeat/clock-jump, Wednesday availability and reserved-slot quota assertions. Existing mandatory playlist and
entitlement suites are unchanged. `playlists_dependencies.lua` adds initial-disable/re-enable, applied runtime
toggles, failed-definition repair, inherited/action/malformed dependencies and nonrecursive-core regressions.
Its fixed-RNG real `Pick` regression covers partial DOM dependency loss, Hardpoint fallback, restoration,
total dependency loss and an unaffected ordinary playlist without injecting a replacement `fits` predicate.
Engine RED/GREEN, installed map mounting, actual lobby cards, controller and
multiplayer checkpoints still require an authorized game run; static checks alone do not establish them.
