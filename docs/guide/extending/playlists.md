# Recipe: a playlist

Back to [Extending Private War](../extending.md).

| | |
| --- | --- |
| Folder | `lua/privatewar/playlists/` |
| Global table | `PLAYLIST` |
| Required | `Name` (string); the playlists module validates the rest |
| Optional | `Description`, `Modes`, `Maps`, `Settings`, `IsActive(now)` |
| Enable ConVar | `pw_playlist_<id>_enabled` |
| Contract | [feature-contracts.md](../../api/feature-contracts.md), "Lua playlists and availability"; [modes.md](../../api/modes.md), "Playlists" |
| Shipped rotations | [docs/playlists.md](../../playlists.md) |

## When to use it

- A ready-made match setup on the PLAY tab: a set of modes with weights, a map pool and match settings (example 1).
- A preset of one mode ("Hardcore-like TDM") without writing a mode: a playlist with one mode and settings.
- A limited-time event: a playlist that is active only in a UTC window (example 2).

## Fields

| Field | Type | Meaning |
| --- | --- | --- |
| `Name` | string | Display name, at most 64 characters |
| `Description` | string? | Card text, plain UTF-8, at most 256 bytes; without it the card shows a generated mode/map summary |
| `Modes` | `table<string, number>` or `function(self)` returning one | Mode id to weight (above 0); required after resolution |
| `Maps` | `string[]`, `function(self)`, or `nil` | Map pool; `nil` means every map of the curated map list that fits the modes |
| `Settings` | `table<string, any>`, `function(self)`, or `nil` | `match` settings by full id (`"tdm.scorelimit"`, `"bots.fill"`); `server` and `client` settings are rejected |
| `RequiredModules` | `string[]` or `nil` | Additional modules the playlist needs, for example `{ "match_rules" }`. Missing requirements prevent a start, even after calendar expiry |
| `IsActive(self, now)` | method, optional | `now` is the host's UTC Unix time in seconds. Return `active` (boolean) and optionally the next change time (end when active, start when inactive). Absent: always active |

- `Modes`, `Maps` and `Settings` functions run once per definition at startup on the server, in that order; the
  result is validated like a static table. An error or an invalid result rejects only that playlist, with a log line.
- Only enabled modes and installed maps are used; a mode with `MapData = true` only on maps where it fits. A playlist
  with no fitting mode/map pair is not listed.
- `Settings` applies only to the accepted match. It never edits the host's pending Custom Game values.
  Omit `bots.difficulty` for Veteran or set it explicitly to choose another difficulty. Other omitted fields use
  the normal host values or mode defaults.
- The vote after a playlist match samples the next mode and map from the same playlist.
- With a restricted weapon pool, only [explicitly opted-in match settings](../../api/modes.md#weapon-pools-and-scoped-presets)
  can be overridden. The module that declares each such field is automatically required when you use it.

## Example 1: a static playlist

```lua
-- lua/privatewar/playlists/my_pack_objective_mix.lua
PLAYLIST.Name = "Objective Mix"
PLAYLIST.Description = "Domination, Hardpoint and Uplink on maps that support them."
PLAYLIST.Modes = { dom = 1, hardpoint = 1, my_pack_uplink = 2 }
PLAYLIST.Settings = {
    ["bots.fill"] = 10,
    ["dom.scorelimit"] = 150
}
```

`Maps` is left out, so every curated map where at least one of the modes fits is in the pool. The fill target is
capped by the server's slots minus one; the lobby warns when the server has fewer slots.

## Example 2: a scheduled weekend event

```lua
-- lua/privatewar/playlists/my_pack_weekend_ffa.lua
PLAYLIST.Name = "Weekend Free-for-all"
PLAYLIST.Description = "Fast free-for-all, Saturday and Sunday (UTC) only."
PLAYLIST.Modes = { ffa = 1 }
PLAYLIST.Settings = { ["bots.fill"] = 8, ["ffa.scorelimit"] = 20, ["ffa.respawndelay"] = 1 }

local day = 86400

---Active from Saturday 00:00 to Monday 00:00 UTC. Day 0 of Unix time (1970-01-01) was a Thursday.
---@param now number host UTC Unix seconds
---@return boolean active
---@return number nextChange
function PLAYLIST:IsActive(now)
    local days = math.floor(now / day)
    local weekday = (days + 3) % 7 -- 0 = Monday ... 5 = Saturday, 6 = Sunday
    local midnight = (days + 1) * day -- the next 00:00 UTC
    if weekday == 5 then return true, midnight + day end
    if weekday == 6 then return true, midnight end
    return false, midnight + (4 - weekday) * day
end
```

- `IsActive` must be deterministic: the same `now` and the same installed content give the same answer. It is polled
  at least once a minute outside a running match, never during one.
- Return the next change only when you know it; a wrong or past boundary is ignored. The lobby shows "ends in" for an
  active card and "starts in" for a card that starts within 48 hours.
- A non-boolean first return or an error counts as inactive and is logged.
- A playlist selected while active can still be started once after it expires; a vote does not continue an expired
  playlist, the match returns to the lobby.
- The shipped rotations compute their windows in `modules/playlists/sh_content.lua`; those helpers are internal
  (`_` names), so write your own window function as above.

## Callable fields

Use functions when the pool depends on installed content, for example only maps whose file name contains a word:

```lua
-- lua/privatewar/playlists/my_pack_rust_maps.lua
PLAYLIST.Name = "Rust Maps"
PLAYLIST.Modes = { tdm = 1, kc = 1 }

---Runs once at startup on the server.
---@return string[]?
function PLAYLIST:Maps()
    local found = {}
    for _, name in ipairs(file.Find("maps/*rust*.bsp", "GAME")) do found[#found + 1] = string.StripExtension(name) end
    if #found == 0 then return nil end
    return found
end
```

Returning `nil` from `Maps` means "every curated map that fits"; an empty list is invalid. Keep functions cheap and
free of side effects; they are not re-run when content changes during the session.

## Pitfalls

- Setting ids must be full ids of `match` settings. A misspelled id rejects the whole playlist.
- Weights of 0 or below are ignored; a playlist whose modes are all disabled is not listed.
- Scheduled windows use the host's clock in UTC, not the players' local time.
- `Maps` entries are map names (1 to 64 letters, digits, `_` and `-`), not file paths.

## Testing

```lua
-- lua/tests/my_pack/my_pack_playlists.lua
---@param y integer
---@param m integer
---@param d integer
---@return number
local function utc(y, m, d)
    -- Days from the civil date (proleptic Gregorian), no os.time and no local time zone.
    local a = math.floor((14 - m) / 12)
    local yy, mm = y + 4800 - a, m + 12 * a - 3
    local jdn = d + math.floor((153 * mm + 2) / 5) + 365 * yy + math.floor(yy / 4) - math.floor(yy / 100)
        + math.floor(yy / 400) - 32045
    return (jdn - 2440588) * 86400
end

return {
    groupName = "My pack playlists",
    cases = {
        {
            name = "The weekend playlist is active on Saturday and Sunday UTC only",
            func = function()
                local def = PW.Registries.playlists.Get("my_pack_weekend_ffa")
                local saturday = utc(2026, 11, 28)
                local active, ends = def:IsActive(saturday + 3600)
                expect(active).to.beTrue()
                expect(ends).to.equal(saturday + 2 * 86400)
                local open, starts = def:IsActive(saturday - 3600)
                expect(open).to.beFalse()
                expect(starts).to.equal(saturday)
            end
        },
        {
            name = "The static playlist validates against the real schema",
            func = function()
                local entry = PW.Playlist.Get("my_pack_objective_mix")
                expect(entry).to.exist()
            end
        }
    }
}
```

`PW.Playlist.Get(id)` (server) returns only enabled playlists that passed validation. The repository suites
`playlists_content.lua` and `playlists_scheduled.lua` cover the shipped rotations, UTC boundaries and clock jumps.

## Read next

- [feature-contracts.md](../../api/feature-contracts.md), "Lua playlists and availability".
- [modes.md](../../api/modes.md), "Playlists", "Vote module".
- [docs/playlists.md](../../playlists.md): the shipped calendars.
