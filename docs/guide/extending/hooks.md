# Reference: reacting to game events with `PW_*` hooks

Back to [Extending Private War](../extending.md).

Every `PW_*` hook goes through one dispatch (`hook.Call(name, PW.ActiveMode, ...)`): `hook.Add` listeners first, in
undefined order, then the active mode's method of the same name. Contract: [core.md](../../api/core.md), "Hook
dispatch" and "Hooks".

- **Notification** (`PW.Notify`): listeners must return nothing. Any returned value stops the remaining listeners
  and the mode's method.
- **Question** (`PW.Ask`): the first non-nil answer wins; the mode's method answers last, as the default.

## Where to listen from

| From | How | Lifetime |
| --- | --- | --- |
| A module | `function MODULE:PW_<Name>(...)` (`self` is the module) | Subscribed while the module is enabled, from the end of the boot |
| A mode | `function MODE:PW_<Name>(...)` | Called only while it is the active mode |
| A perk, killstreak or equipment instance | `self:Hook("PW_<Name>", function(inst, ...) end)` in `OnEquip` or `OnUse` | Until the instance ends |
| Anything, at file load | `hook.Add("PW_<Name>", "<unique id>", fn)` | Until removed; also while your content is disabled, and with plain GMod error behaviour |

For engine hooks (`PlayerSpawn`, `EntityTakeDamage`, ...) from a module or mode use
`PW.HookFor(MODULE, "<Hook>", function(self, ...) end)`, which follows the entity's enable state.

## Notifications

| Hook | Realm | Arguments | When |
| --- | --- | --- | --- |
| `PW_RegistriesLoaded` | both | none | After every boot (`pw_reload` included), once every registry is resolved |
| `PW_RegisterWeapons` | both | `reg` (the weapons registry) | After `InitPostEntity` and after each later boot; register weapons here |
| `PW_WeaponsLoaded` | both | none | Right after `PW_RegisterWeapons`; read `PW.Weapons` again |
| `PW_EntityDisabled` | both | `kind, id, definition, reason` | An entity went from enabled to disabled; for cleanup only |
| `PW_PhaseChange` | server | `phase, oldPhase, endsAt` | Every phase transition (`endsAt` is a `CurTime()`, `-1` for none) |
| `PW_PhaseChanged` | client | `phase, endsAt, seq` | The client saw a new phase (also once at the client's `InitPostEntity`) |
| `PW_MatchStart` | server | none | Entering LIVE, after `MODE:Start` |
| `PW_MatchEnd` | server | `result` (`PW.MatchResult`, `nil` on abort) | Leaving LIVE, after `MODE:Cleanup`; every instance ends here |
| `PW_PlayerSpawned` | server | `ply` | A match spawn or respawn through the match rules, after the loadout was given |
| `PW_PlayerKilled` | server | `victim, attacker, dmg` | A player died during LIVE; the mode scores here |
| `PW_LoadoutGiven` | server | `ply, loadout` | A loadout was given (spawn in LIVE, or a mode giving a new one) |
| `PW_ScoreEvent` | server | `ply, eventId, points, xp, weapon, context` | A score event was awarded (`weapon` and `context` may be `nil`) |
| `PW_ScoreChanged` | server | `ply, score, delta, team, teamScore` | Right after `PW_ScoreEvent`, with the new totals |
| `PW_RoundPreparing` | server | `round, swapped` | Round modes: before a round's roles and respawn (round 1 included) |
| `PW_RoundStart` | server | `round, swapped` | Round modes: the round began |
| `PW_RoundEnd` | server | `round, winner, wins` | Round modes: `winner` is a team index or `false` for a draw |
| `PW_PlayerTeamChanged` | server | `ply, from, to, reason` | The teams module moved a player |
| `PW_StreakEarned` | server | `ply, id` | A killstreak entered the inventory |
| `PW_StreakActivated` | server | `ply, id` | A killstreak was used successfully |
| `PW_Blinded` | server | `ply, strength, seconds` | A flash blinded a player (bots included) |
| `PW_KCTagCollected` | server | `collector, victim, verdict` | Kill Confirmed: a tag was picked up (`"confirm"` or `"deny"`) |
| `PW_UnlockGranted` | both | `ply, keys, source, grant` | New keys were granted (on the client, for the local player) |
| `PW_UnlockRevoked` | both | `ply, keys, source` | Keys were revoked |
| `PW_ScoreboardGathered` | client | `data, ownUserId` | The in-match scoreboard model was built; edit `data` in place |
| `PW_PostmatchGathered` | client | `data, ownUserId` | The postmatch screen model was built; edit `data` in place |

## Questions

| Hook | Realm | Arguments | Answer |
| --- | --- | --- | --- |
| `PW_PreRegister` | both | `kind, id, tbl` | Edit `tbl` to patch an entity before it registers; `false` vetoes it |
| `PW_CanRespawn` | server | `ply` | `false` forbids the respawn |
| `PW_RespawnDelay` | server | `ply` | Seconds; non-numbers mean 3 |
| `PW_SelectSpawn` | server | `ply` | An entity or `{ pos, yaw }`; `nil` keeps the default choice |
| `PW_CanTakeDamage` | server | `victim, attacker, dmg` | `false` cancels the damage (LIVE only) |
| `PW_IsEnemy` | both | `a, b` | `true` or `false` overrides the team rule (`PW.IsEnemy(a, b)` asks it) |
| `PW_CanJoinInProgress` | server | `ply` | `false` makes a player joining during LIVE spectate until the next match |
| `PW_PlayerLoadout` | server | `ply` | A loadout table replaces the player's class (trusted, not validated) |
| `PW_ValidateLoadout` | both | `ply, loadout` | `false` or a reason string rejects a class; the server's answer decides |
| `PW_LoadoutCost` | both | `item` | A number `>= 0` replaces the Pick X cost of one pick |
| `PW_CanUseLoadoutKind` | server | `ply, kind` | `false` blocks `"perks"`, `"equipment"`, `"streaks"` or `"wildcards"` for the player |
| `PW_EquipmentCount` | server | `ply, slot, itemId, count` | A number replaces the uses of an item for this life |
| `PW_StreaksPersist` | server | `ply` | `true` keeps the streak counter after death |
| `PW_ScoreValue` | server | `ply, eventId, points` | A number replaces the points of a score event |
| `PW_CanReveal` | server | `viewer, target, owner` | `false` hides the target from a reveal |
| `PW_PlayerOverrides` | server | `ply` | `{ maxHealth?, spawnHealth?, walkSpeedMult?, runSpeedMult? }` for this life |
| `PW_PlayerModelOverride` | server | `ply` | A registered player model path replaces the operator model |
| `PW_UnlockOverride` | both | `ply, kind, id` | `true` opens, `false` locks; must agree on both realms |
| `PW_CanRunBotBehavior` | server | `bot, id` | `false` forbids a bot behaviour for this bot |
| `PW_AfterMatch` | server | `mode` | `"rotation"` (vote) or `"lobby"` at the end of POSTMATCH |
| `PW_NextMatch` | server | `mode` | `{ mode = <mode entity>, map = <string?> }` for the next match |

## Example: a module that reacts to several events

```lua
-- lua/privatewar/modules/my_pack_announcer/init.lua
---@param ply Player
---@param id string
function MODULE:PW_StreakActivated(ply, id)
    local def = PW.Registries.streaks.Get(id)
    if def ~= nil then PrintMessage(HUD_PRINTTALK, ply:Nick() .. " used " .. def.Name) end
end

---@param round integer
---@param winner integer|false
function MODULE:PW_RoundEnd(round, winner)
    local text = winner == false and "Round " .. round .. " is a draw"
        or "Round " .. round .. " goes to " .. team.GetName(winner)
    PrintMessage(HUD_PRINTTALK, text)
end
```

Pair it with a `shared.lua` that sets `MODULE.Name`. The methods are in `init.lua`, so they exist only on the server,
where these notifications fire.

## Pitfalls

- Returning `true` (or anything) from a notification listener silently stops the mode's own handler.
- Questions answered by several listeners: the first non-nil answer wins and the order is undefined. Answer only
  when your content is involved, return `nil` otherwise.
- `PW_PreRegister` needs a plain `hook.Add` at load time to see the main boot; module methods are subscribed only at
  its end ([content pack](content-pack.md)).
- Client-side, `PW.ActiveMode` is `nil`: mode methods never answer client hooks.

## Read next

- [core.md](../../api/core.md), "Hooks"; [modes.md](../../api/modes.md), "Hooks"; [loadout.md](../../api/loadout.md),
  "Questions"; [progression.md](../../api/progression.md), "Requirements and hooks";
  [role-policy.md](../../api/role-policy.md).
