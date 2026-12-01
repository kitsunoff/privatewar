# Extending Private War

Content is added as small Lua files in a folder per kind, with no manifest. Each file defines one global class table
(`MODE`, `PERK`, ...) that the loader creates for it. The file name is the id: lowercase letters, digits and `_`.

This page is the entry point: how loading works, the rules every kind shares, and a table of recipes. Each recipe in
[extending/](extending/) shows when to use it, the folder, table and required fields, a minimal example and a
realistic one, the hooks and libraries to use, pitfalls, how to test it and the API contract to read next. The full
contracts are in [docs/api/](../api/README.md). Read the current code next to them; when a contract and the code
disagree, the code is what runs today.

Coding agents start at [AGENTS.md](../../AGENTS.md), load the matching skill (mode, adapter, perk or wildcard), and
follow [tests-first verification](../agent-workflow.md) with the [mandatory case map](../agent-test-map.md). The
examples are authoring patterns: they were checked against the current API, not run as shipped content, and they do
not authorize adding duplicate content to this repository.

## Recipes

| I want to add | Recipe |
| --- | --- |
| My own addon that ships any of the content below | [Content pack](extending/content-pack.md) |
| A game mode: a variant of a built-in mode, a round mode, an objective mode | [Modes](extending/modes.md) |
| A perk: a passive stat or an event-driven effect | [Perks](extending/perks.md) |
| A killstreak, including one that deploys a device | [Killstreaks](extending/streaks.md) |
| A wildcard (Pick X slot rule) | [Wildcards](extending/wildcards.md) |
| Equipment: a thrown grenade or a weapon-less item | [Equipment](extending/equipment.md) |
| A bot behaviour | [Bot behaviours](extending/bots.md) |
| Support for a weapon base, or curation of weapons | [Weapon-base adapters](extending/weapon-adapters.md) |
| A module with host, match or personal settings | [Modules and settings](extending/modules-settings.md) |
| A HUD element or a menu screen | [HUD and screens](extending/ui.md) |
| Map data: spawns, flags, zones, bomb sites | [Map data](extending/maps.md) |
| A playlist, including a scheduled one | [Playlists](extending/playlists.md) |
| Class presets, operator models, calling cards, store bundles, unlocks and reward grants | [Progression content](extending/progression.md) |
| Code that reacts to game events | [Hook reference](extending/hooks.md) |

## How content is loaded

Garry's Mod merges the `lua/` folders of every mounted addon into one tree. The loader scans
`lua/privatewar/<folder>/` of that merged tree, so a file of your addon in `lua/privatewar/perks/` is found exactly
like a built-in perk. Nothing in `lua/privatewar/` runs in other gamemodes: only the Private War loader reads it.

Boot order, on both realms (`PW.Loader.Boot`, [core.md](../api/core.md), "Loader"):

1. `kinds/`: the kind declarations (an addon may declare a new kind here).
2. `modules/`: every module. Module files run before content files, so a content file may read a module library at
   load time (the Infection mode does `local lib = PW.Infection`).
3. Every declared kind folder (modes, perks, maps, hud, ...).
4. `Base` resolution and the required-field check for every registry.
5. The notification `PW_RegistriesLoaded`. Read other registries only from here on.
6. Weapons come later: after `InitPostEntity` the core fires `PW_RegisterWeapons(reg)` and then `PW_WeaponsLoaded`,
   because SWEPs load after the gamemode.

## Rules for every kind

See [core.md](../api/core.md), "Entity files", "Required fields", "Enable ConVars" and "Instances".

- One file is one entity: `<folder>/<id>.lua`, shared by both realms. The other form is a folder `<id>/` with
  `shared.lua` (both realms), `init.lua` (server) and `cl_init.lua` (client). If both forms exist, the folder wins
  with one log line.
- The loader sends single files, `shared.lua` and `cl_init.lua` to clients itself. Any other file your entity
  `include`s needs its own `AddCSLuaFile` on the server.
- Use the global class table only while the file runs. The loader restores the previous global value afterwards, so
  callbacks use `self` or a local captured at load time (`local mode = MODE`).
- A syntax or runtime error while loading skips that entity with one log line; the rest keeps loading.
- A missing or mistyped required field removes the entity from every list with one log line. Required fields are
  checked after `Base` inheritance, so a child need not repeat them.
- `Base = "<id>"` inherits fields and methods from another entity of the same kind. `Abstract = true` marks an
  entity usable only as a base: it is never listed and gets no enable ConVar.
- Every listed entity gets a server enable ConVar `pw_<token>_<id>_enabled` (default `1`, archived), where `<token>`
  is the kind's global table name in lowercase. The host switches content in Settings > Enabled content; the flags are
  read when a new match starts.
- The core calls entity methods through `PW.Call`. An error disables that entity until the next map or reload; an
  error in the active mode aborts the match to the lobby; an error in a per-player instance ends only that instance.
  Plain `hook.Add` listeners keep the normal GMod error behaviour.
- Notifications (`PW.Notify`) must return nothing: a returned value stops the remaining listeners and the mode's
  default. Questions (`PW.Ask`) take the first non-nil answer; the active mode's method of the same name answers last.
- Modules are auto-subscribed to their `PW_*` methods; every other kind is not. Engine hooks of a module or mode go
  through `PW.HookFor(classTable, name, fn)`, which removes them while the entity is disabled. Perks, killstreaks and
  equipment get a per-player instance with `self:Hook(name, fn)` and `self:Timer(delay, reps, fn)`; both end with the
  instance.
- After editing, the console command `pw_reload` (superadmin) rescans the server and tells clients to reload. A
  remote client may need to reconnect to get new or changed client files. A reload never changes a running match:
  the new definitions apply from the next match.

## Kinds

| Folder | Global table | Required fields | Enable ConVar token | Recipe |
| --- | --- | --- | --- | --- |
| `modes` | `MODE` | `Name` string, `Teams` number | `mode` | [Modes](extending/modes.md) |
| `modules` | `MODULE` | none | `module` | [Modules and settings](extending/modules-settings.md) |
| `perks` | `PERK` | `Name` string, `Group` number | `perk` | [Perks](extending/perks.md) |
| `streaks` | `STREAK` | `Name` string, `Kills` number, `OnEquip` function | `streak` | [Killstreaks](extending/streaks.md) |
| `wildcards` | `WILDCARD` | `Name` string, `ModifySlots` function | `wildcard` | [Wildcards](extending/wildcards.md) |
| `equipment` | `EQUIPMENT` | `Name` string, `Count` number, `OnUse` function | `equipment` | [Equipment](extending/equipment.md) |
| `bot_behaviors` | `BEHAVIOR` | `Rank`, `Weight`, `Update` functions | `behavior` | [Bot behaviours](extending/bots.md) |
| `bot_personalities` | `PERSONALITY` | `Name` string, `type` string | `personality` | [Bot behaviours](extending/bots.md) |
| `bot_difficulties` | `DIFFICULTY` | `Name` string | `difficulty` | [Bot behaviours](extending/bots.md) |
| `objective_actions` | `OBJECTIVEACTION` | `Update` function | `objectiveaction` | [Bot behaviours](extending/bots.md) |
| `weapon_adapters` | `ADAPTER` | `IsAvailable`, `Claims`, `ListWeapons` functions | `adapter` | [Weapon-base adapters](extending/weapon-adapters.md) |
| `weapons` | `WEAPON` | none; the id is the SWEP class | `weapon` | [Weapon-base adapters](extending/weapon-adapters.md) |
| `hud` | `HUDELEMENT` | `Draw` function | `hudelement` | [HUD and screens](extending/ui.md) |
| `screens` | `SCREEN` | `Build` function, `Tab` string | `screen` | [HUD and screens](extending/ui.md) |
| `maps` | `MAP` | none; the id is the normalised map name | `map` | [Map data](extending/maps.md) |
| `playlists` | `PLAYLIST` | `Name` string | `playlist` | [Playlists](extending/playlists.md) |
| `score_events` | `EVENT` | `Name` string, `Points` number | `event` | [Modes](extending/modes.md) |
| `classes` | `CLASS` | `Name` string, `Loadout` table | `class` | [Progression content](extending/progression.md) |
| `models` | `MODEL` | `Name` string, `Model` string | `model` | [Progression content](extending/progression.md) |
| `cards` | `CARD` | `Name` string, `Material` string | `card` | [Progression content](extending/progression.md) |
| `bundles` | `BUNDLE` | `Name` string, `Price` number, `Items` table | `bundle` | [Progression content](extending/progression.md) |
| `challenges` | `CHALLENGE` | `Name` string, `Description` string | `challenge` | No contract yet; read `lua/privatewar/challenges/` |
| `kinds` | `KIND` | `Folder` string, `Global` string | `kind` | [core.md](../api/core.md), "Kinds" |

The registry of a kind is always `PW.Registries.<folder>` (`Get(id)`, `GetList()`, `GetEnabledList()`). A
`PW.<Name>` accessor such as `PW.Modes` also exists unless a module library already took that name (`PW.Perks`,
`PW.Streaks` and `PW.Equipment` are module libraries).

## Testing your content

Tests use GLuaTest and run inside a real GMod server; there is no offline Lua substitute.

1. Write the test first. In this repository, tests live in `addons/privatewar/lua/tests/privatewar/`, one file per
   area and topic (`<area>_<topic>.lua`); the integration addons' tests are there too (`infection_*.lua`,
   `integration_arc9.lua`). In your own repository, ship them in `lua/tests/<your_pack>/` and exclude that folder from
   the Workshop upload in `addon.json`.
2. A test file returns a group: `return { groupName = "...", cases = { { name = "...", func = function() ... end } } }`.
   Use `expect(...)`, `stub(...)`, and `async = true` with `timeout` and `done()` for cases that wait for the engine.
   Restore every store, hook, timer, ConVar and the match phase you change, also when a case fails.
3. Test pure logic as plain function calls on the registered definition (`PW.Registries.<folder>.Get("<id>")`) with
   stand-in tables. Keep engine-dependent scenarios few and smoke-level.
4. In this repository run `nix develop --command make check` (lint, types, Markdown, rules) and, with permission and a
   free Steam Deck, `nix develop --command make test`. Both gates are needed before a merge.
5. In the game, `pw_reload`, then open the lobby: modes appear in Custom Game > MODE & MAP, perks, killstreaks,
   wildcards and equipment in the class editor, every entity in Settings > Enabled content. Check the actual effect
   and its cleanup, not only that the row exists.

Each recipe shows a test for its examples. Human checkpoints (visual, controller, multiplayer, feel, performance)
stay pending until a person has checked them in the game.
