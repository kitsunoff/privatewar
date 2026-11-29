# Recipe: a game mode

Back to [Extending Private War](../extending.md).

| | |
| --- | --- |
| Folder | `lua/privatewar/modes/` |
| Global table | `MODE` |
| Required | `Name` (string), `Teams` (number; `0` is free-for-all) |
| Enable ConVar | `pw_mode_<id>_enabled` |
| Contract | [modes.md](../../api/modes.md), "`MODE` class table"; [map.md](../../api/map.md) for map data |
| Agent skill | [privatewar-mode](../../../.opencode/skills/privatewar-mode/SKILL.md) |

## When to use it

- A different set of limits or a preset of an existing mode: inherit it, data only (example 1).
- A round mode with one life per round: inherit `round_base` (example 2).
- New rules with an objective on the map: a mode with `Start`, `Think`, `Cleanup`, map data, a score event and bot
  objectives (example 3).

A one-mode preset that only changes settings can also be a [playlist](playlists.md) instead of a new mode.

## The built-in modes to read

| Id | File | What to learn from it |
| --- | --- | --- |
| `tdm` | `modes/tdm.lua` | The kill-limit loop: `Start`, `Think`, `Cleanup`, `PW.MatchRules.Check`, `PW.Match.Finish` |
| `ffa` | `modes/ffa.lua` | A data-only child: `Base = "tdm"`, `Teams = 0`, one changed default |
| `kc` | `modes/kc.lua` | A TDM child with its own score (confirms), a module (`kc_tags`) and `BotObjectives` |
| `dom` | `modes/dom.lua` | Map data (`MapData`, `ValidateMapData`), flags owned by a module, `Dependencies` |
| `hardpoint` | `modes/hardpoint.lua` | A thin mode over a module (`PW.Hardpoint`), `HudScoreKey`, map data validation |
| `round_base` | `modes/round_base.lua` | The abstract round loop: `RoundsToWin`, `SwapSidesEvery`, `RoundWinner`, `PrepareRound`, `FinalizeRounds` |
| `snd` | `modes/snd.lua` | A full round mode with objectives, side swaps and map readiness |
| `pw_infection` | `addons/privatewar-infection/lua/privatewar/modes/pw_infection.lua` | A round mode that answers role questions (`PW_PlayerLoadout`, `PW_PlayerOverrides`, `PW_CanRespawn`, ...) |

## Example 1: inherit a built-in mode (data only)

```lua
-- lua/privatewar/modes/my_pack_quick_tdm.lua
MODE.Base = "tdm"
MODE.Name = "Quick Team Deathmatch"
MODE.Short = "QTDM"
MODE.Teams = 2
MODE.Description = "Two teams. First to 25 kills wins; the match lasts at most four minutes."
MODE.Settings = {
    scorelimit = { default = 25 },
    timelimit = { default = 240 }
}
```

- `Start`, `Think`, `Cleanup` and the `PW_*` answers come from `tdm`. `Settings` merge along the `Base` chain per
  field, so a child may re-declare only `default`.
- `Short` is the badge text in the lobby and the vote (fallback: the initials of `Name`).
- Mode settings always have the scope `match`; read one with `self:Setting("scorelimit")`. A mode can also change the
  default of a module's match setting for its matches: `MODE.SettingDefaults = { ["bots.fill"] = 8 }`.

## Example 2: a round mode

```lua
-- lua/privatewar/modes/my_pack_elimination.lua
MODE.Base = "round_base"
MODE.Name = "Elimination"
MODE.Short = "ELIM"
MODE.Teams = 2
MODE.Description = "One life per round. The last team standing wins the round; four rounds win the match."
MODE.RoundsToWin = 4
MODE.SwapSidesEvery = 2
MODE.BotQuotaPolicy = "rounds"
MODE.Settings = {
    roundtime = { default = 90 }
}
```

- `round_base` is abstract; `Abstract` is never inherited, so this child is listed. Its default
  `RoundWinner(timedOut)` returns the last team alive; a round that times out with two teams alive is a draw.
- Dead players stay dead until the next round (`PW_CanRespawn` answers `false`). Each round fires
  `PW_RoundStart(round, swapped)` and `PW_RoundEnd(round, winner, wins)`.
- `BotQuotaPolicy = "rounds"` freezes bot creation and kicks during a round; changes happen between rounds
  ([role-policy.md](../../api/role-policy.md)).
- Override `MODE:RoundWinner(timedOut)` to decide rounds by an objective (return a team index, `false` for a draw,
  `nil` while the round goes on). Use `MODE:PrepareRound(round, swapped)` for per-round roles: it runs before the
  playable respawn, unlike `PW_RoundStart`. Call the base with `assert(self.BaseClass).Start(self)` when you override
  `Start`, `Think` or `Cleanup`, as the Infection mode does.
- Check how a player who joins during a round is treated in your mode; S&D and Infection answer
  `PW_CanJoinInProgress` and the spectator policy for this ([modes.md](../../api/modes.md), "Join in progress").

## Example 3: an objective mode with map data

Uplink: one zone per map; a team that holds it alone scores one point per second.

```lua
-- lua/privatewar/modes/my_pack_uplink.lua
MODE.Base = "tdm"
MODE.Name = "Uplink"
MODE.Short = "UPL"
MODE.Teams = 2
MODE.MapData = true
MODE.Dependencies = { objective_actions = { "capture" }, modules = { "bots_objectives" } }
MODE.Description = "Hold the uplink alone as a team. Every second it is held scores a point."
MODE.HudScoreKey = "my_pack_uplink_"
MODE.HolderKey = "my_pack_uplink_holder"
MODE.Settings = {
    scorelimit = { default = 120, label = "Score limit (seconds held)" }
}

---Pure: the team that holds the zone alone; nil when nobody or both teams are inside.
---@param inside table<integer, boolean> team index -> a living player of that team is inside
---@return integer?
function MODE._Holder(inside)
    if inside[1] and not inside[2] then return 1 end
    if inside[2] and not inside[1] then return 2 end
    return nil
end

---Pure: the match result for the points, or nil while the match goes on.
---@param points integer[]
---@param limit number score limit, 0 = none
---@param timeUp boolean
---@return PW.MatchResult?
function MODE._Result(points, limit, timeUp)
    local leader = points[1] >= points[2] and 1 or 2
    local reached = limit > 0 and points[leader] >= limit
    if not reached and not timeUp then return nil end
    local draw = points[1] == points[2]
    return {
        reason = reached and "scorelimit" or "timelimit",
        teams = true,
        draw = draw,
        winner = not draw and leader or nil,
        standings = { { id = leader, score = points[leader] }, { id = 3 - leader, score = points[3 - leader] } }
    }
end

---@param data any MAP.Modes.my_pack_uplink of the map
---@return boolean, string?
function MODE:ValidateMapData(data)
    if not istable(data) or not isvector(data.pos) then return false, "Uplink needs a pos Vector" end
    if not isnumber(data.radius) or data.radius <= 0 then return false, "Uplink needs a positive radius" end
    return true
end

function MODE:Start()
    local zone = PW.Map.GetModeData(self.ClassName)
    if zone == nil then
        PW.Match.Abort("Uplink has no map data on this map")
        return
    end
    local now = CurTime()
    self._Zone, self._Points = zone, { 0, 0 }
    self._StartedAt, self._NextTick = now, now + 1
    local limit = tonumber(self:Setting("timelimit")) or 0
    SetGlobal2Float("pw_mode_ends", limit > 0 and now + limit or -1)
    SetGlobal2Int(self.HolderKey, 0)
    for team = 1, 2 do SetGlobal2Int(self.HudScoreKey .. team, 0) end
end

function MODE:Think()
    local zone, points = self._Zone, self._Points
    if zone == nil or points == nil then return end
    local now = CurTime()
    if now >= self._NextTick then
        self._NextTick = self._NextTick + 1
        local radiusSqr = zone.radius * zone.radius
        local inside, holders = {}, {}
        for _, ply in ipairs(player.GetAll()) do
            local team = ply:Team()
            if (team == 1 or team == 2) and ply:Alive() and ply:GetPos():DistToSqr(zone.pos) <= radiusSqr then
                inside[team] = true
                holders[#holders + 1] = ply
            end
        end
        local team = self._Holder(inside)
        SetGlobal2Int(self.HolderKey, team or 0)
        if team ~= nil then
            points[team] = points[team] + 1
            SetGlobal2Int(self.HudScoreKey .. team, points[team])
            for _, ply in ipairs(holders) do
                if PW.Score ~= nil and ply:Team() == team then PW.Score.Award(ply, "my_pack_uplink_hold") end
            end
        end
    end
    local timelimit = tonumber(self:Setting("timelimit")) or 0
    local result = self._Result(points, tonumber(self:Setting("scorelimit")) or 0,
        timelimit > 0 and now - self._StartedAt >= timelimit)
    if result ~= nil then PW.Match.Finish(result) end
end

function MODE:Cleanup()
    self._Zone, self._Points, self._StartedAt, self._NextTick = nil, nil, nil, nil
    SetGlobal2Float("pw_mode_ends", -1)
    SetGlobal2Int(self.HolderKey, 0)
    for team = 1, 2 do SetGlobal2Int(self.HudScoreKey .. team, 0) end
end

---@return PW.BotObjective[]
function MODE:BotObjectives()
    local zone = self._Zone
    if zone == nil then return {} end
    return { { id = "my_pack_uplink", pos = zone.pos, radius = zone.radius, action = "capture", weight = 1,
        want = 3 } }
end
```

The score event it awards (data only, kind `score_events`, required `Name` and `Points`; `XP` defaults to the
points, `Medal = true` turns it into a medal popup):

```lua
-- lua/privatewar/score_events/my_pack_uplink_hold.lua
EVENT.Name = "Uplink held"
EVENT.Points = 5
```

The map data: one entry per map under `MAP.Modes.my_pack_uplink`. `gm_construct` already has a built-in map file, so
add the entry with a `PW_PreRegister` listener instead of a second `maps/gm_construct.lua`
([map data recipe](maps.md)). The position below is the built-in Hardpoint zone "Courtyard" of that map:

```lua
-- lua/privatewar/modules/my_pack_maps/shared.lua
MODULE.Name = "My pack map data"

hook.Add("PW_PreRegister", "my_pack.maps", function(kind, id, tbl)
    if kind ~= "maps" or id ~= "gm_construct" then return end
    tbl.Modes = tbl.Modes or {}
    tbl.Modes.my_pack_uplink = { pos = Vector(-400, -1400, -143.96875), radius = 192 }
end)
```

What each part does:

- `MapData = true` offers the mode only on maps whose data passes `ValidateMapData` (`PW.Map.ModeFits`): in Custom
  Game, in the vote and in playlists. Invalid data hides the mode on that map with one log line.
- `Dependencies` is checked before PREMATCH: a missing, disabled or failed objective action or module aborts to the
  lobby, also in a match without bots. Declare every action `BotObjectives` can return.
- `Start` runs on entering LIVE, `Think` every tick of LIVE, `Cleanup` on leaving it; all through `PW.Call`, so an
  error aborts the match. The mode keeps its state on `self` (the resolved registry table) and clears it in
  `Cleanup`.
- `PW.Match.Finish(result)` ends the match; the result shape is `PW.MatchResult`: `reason`, `teams`, `draw`,
  `winner`, `standings` (best first).
- `pw_mode_ends` is the match end time the HUD timer reads. `HudScoreKey` is the NW2 prefix (`<key><team>`) the
  match status bars read; their limit is the `scorelimit` setting.
- Kills still score through the inherited `PW_PlayerKilled` (the `kill` and `headshot` events); they just do not
  count toward this mode's limit.
- `BotObjectives(team)` is asked once a second per team; `capture` makes bots enter and stay in the zone. See
  [bot behaviours](bots.md) for mode-specific bot logic.

## Hooks a mode answers most often

| Hook | Kind | Answer |
| --- | --- | --- |
| `PW_PlayerKilled(victim, attacker, dmg)` | notification | Score the kill (`PW.MatchRules.ScoreKill` is the default) |
| `PW_CanRespawn(ply)` | question | `false` forbids the respawn |
| `PW_RespawnDelay(ply)` | question | Seconds before the respawn |
| `PW_SelectSpawn(ply)` | question | An entity or `{ pos, yaw }`; `nil` keeps the spawns module's choice |
| `PW_IsEnemy(a, b)` | question | `true` or `false` overrides the team rule |
| `PW_PlayerLoadout(ply)` | question | A loadout table replaces the player's class (not validated) |
| `PW_CanUseLoadoutKind(ply, kind)` | question | `false` blocks `"perks"`, `"equipment"`, `"streaks"` or `"wildcards"` for that player |
| `PW_CanTakeDamage(victim, attacker, dmg)` | question | `false` cancels the damage during LIVE |
| `PW_ScoreValue(ply, eventId, points)` | question | A number replaces the points of a score event |

More in the [hook reference](hooks.md). Define them as `MODE:PW_<Name>(...)`: the active mode's method answers after
every `hook.Add` listener. Never `hook.Add` a `PW_*` hook from `Start`.

## Pitfalls

- A mode without `Start` and `Cleanup` runs a match that never ends. Inherit `tdm` or `round_base` unless you own the
  whole loop.
- Mode settings must have the scope `match`; a `server` or `client` setting on a mode is skipped.
- Do not keep match state in file locals: `pw_reload` keeps the running match on the old table, and the next match
  starts on a fresh one.
- Anything a mode starts (timers, entities, NW2 globals) must be undone in `Cleanup`; an abort from PREMATCH runs
  neither `Start` nor `Cleanup`.
- `BotObjectives` must return only actions declared in `Dependencies.objective_actions`; an undeclared action aborts
  the match when a bot reaches it.
- `ValidateMapData` runs through `PW.Call` in the lobby and the vote; an error there disables the mode until the next
  map.

## Testing

Test the pure parts on the registered definition; play the rest in the game.

```lua
-- lua/tests/my_pack/my_pack_uplink.lua
---@return table
local function uplink()
    local mode = PW.Registries.modes.Get("my_pack_uplink")
    assert(mode ~= nil, "my_pack_uplink is not registered")
    return mode
end

return {
    groupName = "My pack Uplink rules",
    cases = {
        {
            name = "One team inside holds the zone; empty or contested holds nothing",
            func = function()
                expect(uplink()._Holder({ [1] = true })).to.equal(1)
                expect(uplink()._Holder({ [1] = true, [2] = true })).to.beNil()
                expect(uplink()._Holder({})).to.beNil()
            end
        },
        {
            name = "The score limit wins; equal points at the time limit draw",
            func = function()
                expect(uplink()._Result({ 10, 3 }, 120, false)).to.beNil()
                local won = uplink()._Result({ 120, 3 }, 120, false)
                expect(won.winner).to.equal(1)
                expect(won.reason).to.equal("scorelimit")
                local draw = uplink()._Result({ 7, 7 }, 120, true)
                expect(draw.draw).to.beTrue()
                expect(draw.winner).to.beNil()
            end
        },
        {
            name = "Map data needs a position and a positive radius",
            func = function()
                expect(uplink():ValidateMapData({ pos = Vector(0, 0, 0) })).to.beFalse()
                expect(uplink():ValidateMapData({ pos = Vector(0, 0, 0), radius = 192 })).to.beTrue()
            end
        }
    }
}
```

In the game: `pw_reload`, open Custom Game > MODE & MAP, check that Uplink is offered on `gm_construct` and hidden on
a map without data, start a match with bots and watch the score bars, the timer and the bots entering the zone.

## Read next

- [modes.md](../../api/modes.md): fields, methods, `BotObjectives`, required dependencies, score module,
  `PW.MatchResult`, `round_base`.
- [map.md](../../api/map.md): `PW.Map.GetModeData`, `ModeFits`, map data file ids.
- [core.md](../../api/core.md), "Phases and match": `PW.Match.Finish`, `Abort`.
