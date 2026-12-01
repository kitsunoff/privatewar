# Recipe: map data

Back to [Extending Private War](../extending.md).

| | |
| --- | --- |
| Folder | `lua/privatewar/maps/` |
| Global table | `MAP` |
| Required | none; map data is optional |
| Id | The map name lowercased, every character outside `[a-z0-9_]` replaced by `_` (`cs-office.v2` becomes `cs_office_v2`) |
| Enable ConVar | `pw_map_<id>_enabled` |
| Contract | [map.md](../../api/map.md); the mode data shapes in [modes.md](../../api/modes.md), [hardpoint.md](../../api/hardpoint.md) |

## When to use it

- Every map works without data: spawns are detected from the map's spawn entities (CS:S, HL2DM and TF2 team spawns,
  `info_player_deathmatch`), with random navmesh points as the last fallback.
- Write a map file when you want better spawns than the detected ones, or when a mode with `MapData = true`
  (Domination, Hardpoint, S&D, your own) should be offered on the map.
- Bots also need a navmesh on the map (`maps/<map>.nav`); without one the lobby offers NAVMESH generation (Custom Game
  > NAVMESH, or the server command `pw_navgen [fast] [force]`).

## The `MAP` table

| Field | Meaning |
| --- | --- |
| `Name` | The map name (written by `pw_mark header`; informative) |
| `Spawns` | `{ [team] = { { pos = Vector, yaw = number }, ... } }`; team `0` is any team. A non-empty valid list replaces the detected spawns completely |
| `Modes` | `{ [mode id] = data }`: data per mode, opaque to the map module. A mode reads it with `PW.Map.GetModeData(self.ClassName)`; a child mode without an entry gets its `Base` mode's entry |

Mode data of the built-in modes, as their validators check it:

| Mode | Shape |
| --- | --- |
| `dom` | `{ flags = { A = Vector(...), B = Vector(...), ... } }`: at least 2 flags, keyed by letter |
| `hardpoint` | `{ zones = { { id, pos, radius, above, below }, ... } }`: 2 to 16 zones in rotation order; `id` 1 to 32 bytes and unique, `0 < radius <= 4096`, `above > 0`, `below >= 0`, `above + below <= 2048` |
| `snd` | `{ sites = { two sites }, bomb = Vector(...), spawns = { [1] = {...}, [2] = {...} } }`: each site `{ id, pos, radius, above, below, approach }` with `approach` inside the site; side 1 attacks |

## Example 1: spawns and Domination flags for a map

Stand on each spot in the game and run `pw_mark` (privilege `pw.map.mark`, superadmin by default); it prints lines
you paste into the file:

```text
pw_mark header         prints the file path and MAP.Name for a new map file
pw_mark spawn [team]   prints { pos = Vector(...), yaw = ... } for MAP.Spawns[team] (team 0 to 16, default 1)
pw_mark dom <letter>   prints a Vector(...) for MAP.Modes.dom.flags.<letter>
```

```lua
-- lua/privatewar/maps/dm_my_arena.lua
MAP.Name = "dm_my_arena"

MAP.Spawns = {
    [1] = {
        { pos = Vector(-1200, 300, 64), yaw = 0 },
        { pos = Vector(-1200, 420, 64), yaw = 0 }
    },
    [2] = {
        { pos = Vector(1200, 300, 64), yaw = 180 },
        { pos = Vector(1200, 420, 64), yaw = 180 }
    }
}

MAP.Modes = {
    dom = {
        flags = {
            A = Vector(-700, 360, 64),
            B = Vector(0, 360, 96),
            C = Vector(700, 360, 64)
        }
    }
}
```

The coordinates are placeholders; take yours from `pw_mark`. Leave `Spawns` out to keep the detected spawns: the
built-in CS:S files do that, so the first spawn of a match stays in the team bases.

## Example 2: every objective mode on a map

```lua
-- lua/privatewar/maps/de_my_depot.lua
MAP.Name = "de_my_depot"

MAP.Modes = {
    dom = {
        flags = { A = Vector(-900, 0, 0), B = Vector(0, 0, 0), C = Vector(900, 0, 0) }
    },
    hardpoint = {
        zones = {
            { id = "Yard", pos = Vector(0, 0, 0), radius = 160, above = 96, below = 16 },
            { id = "Office", pos = Vector(-600, 800, 0), radius = 160, above = 96, below = 16 },
            { id = "Dock", pos = Vector(600, -800, 0), radius = 160, above = 96, below = 16 }
        }
    },
    snd = {
        sites = {
            { id = "A", pos = Vector(-1400, 600, 0), radius = 160, above = 96, below = 16,
                approach = Vector(-1400, 600, 0) },
            { id = "B", pos = Vector(1400, -600, 0), radius = 160, above = 96, below = 16,
                approach = Vector(1400, -600, 0) }
        },
        bomb = Vector(0, -1800, 0),
        spawns = {
            [1] = { { pos = Vector(-64, -1800, 0), yaw = 90 }, { pos = Vector(64, -1800, 0), yaw = 90 } },
            [2] = { { pos = Vector(-64, 1800, 0), yaw = 270 }, { pos = Vector(64, 1800, 0), yaw = 270 } }
        }
    }
}
```

Again placeholders: every point must be on a walkable floor with room for a player and reachable on the navmesh.
The structural validators accept any finite vectors; the world checks only run in the game (below).

## Adding data to a map that already has a file

The id is the map name, so only one `maps/<map>.lua` can exist per map. To add your mode's data to a map that the
gamemode or another pack already covers, patch the entry when it registers, from a module of your pack:

```lua
-- lua/privatewar/modules/my_pack_maps/shared.lua
MODULE.Name = "My pack map data"

hook.Add("PW_PreRegister", "my_pack.maps", function(kind, id, tbl)
    if kind ~= "maps" or id ~= "gm_construct" then return end
    tbl.Modes = tbl.Modes or {}
    tbl.Modes.my_pack_uplink = { pos = Vector(-400, -1400, -143.96875), radius = 192 }
end)
```

Use a plain `hook.Add` at load time, not a `MODULE:PW_PreRegister` method ([content pack](content-pack.md) explains
why).

## How the CS:S maps got their data

The gamemode ships authored files for `gm_construct` and the 18 stock Counter-Strike: Source maps (`cs_assault`,
`cs_compound`, `cs_havana`, `cs_italy`, `cs_militia`, `cs_office`, `de_aztec`, `de_cbble`, `de_chateau`, `de_dust`,
`de_dust2`, `de_inferno`, `de_nuke`, `de_piranesi`, `de_port`, `de_prodigy`, `de_tides`, `de_train`). They were made
this way:

1. Each map was loaded in the running game with its CS:S `.nav`, and candidate points were measured from the navmesh
   (travel distance between the two team spawns, openness, cover, number of exits).
2. The chosen points were written as static Lua files, with comments recording the measurements per point.
   `pw_mark` covers spawns and flags; zones and sites were written by hand in the same format.
3. Each entry had to pass its mode's validator, and in the loaded map the world checks: `PW.Hardpoint.CheckActivation`
   for Hardpoint zones, `PW.SND.Activate` for S&D layouts (floor, player hull, routes from every spawn).
4. Ordinary spawns stay auto-detected; only S&D carries its own side spawns. Not every mode fits every map:
   `cs_militia` has Domination only, `de_inferno` and `de_tides` have no Hardpoint.

The research and the numbers are in `notes/39-css-map-objectives.md`; the data checks are in the suite
`addons/privatewar/lua/tests/privatewar/maps_css_data.lua`. Human checks of fairness and flow on these maps remain
pending.

## Pitfalls

- Shipping a second file for a map that already has one: the two shadow each other. Patch instead.
- Invalid data hides the mode on that map with one log line (`map <map>: invalid data for mode <id>, the mode is
  hidden there: <reason>`); absent data is silent.
- A map name with dashes or dots: the file name uses the normalised id.
- `MAP.Spawns` replaces detection entirely; give every team enough points (the detected CS:S rooms have 32 to 41).
- Spawn entities of CS:S float above the floor; authored points should be on the floor (`pw_mark` uses your
  position).

## Testing

`PW.Map.ModeFits(mode, mapName)` works for any map that has a data file, loaded or not:

```lua
-- lua/tests/my_pack/my_pack_maps.lua
return {
    groupName = "My pack map data",
    cases = {
        {
            name = "Domination and Hardpoint fit de_my_depot; data validates without the map loaded",
            func = function()
                expect((PW.Map.ModeFits(PW.Modes.Get("dom"), "de_my_depot"))).to.beTrue()
                expect((PW.Map.ModeFits(PW.Modes.Get("hardpoint"), "de_my_depot"))).to.beTrue()
                local data = PW.Map.Get("de_my_depot")
                expect(data).to.exist()
                expect(#data.Modes.hardpoint.zones).to.equal(3)
            end
        }
    }
}
```

In the game: load the map, open Custom Game > MODE & MAP, check that the modes are offered, start each mode with bots
and walk every flag, zone and site.

## Read next

- [map.md](../../api/map.md): layers, `PW.Map`, `ModeFits`, spawn quality fallback, `pw_mark`, map list, navmesh
  generation.
- [hardpoint.md](../../api/hardpoint.md) and [modes.md](../../api/modes.md), "S&D map shape (authored and
  generated)".
