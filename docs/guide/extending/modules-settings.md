# Recipe: a module with settings

Back to [Extending Private War](../extending.md).

| | |
| --- | --- |
| Folder | `lua/privatewar/modules/<id>/` (`shared.lua`, `init.lua`, `cl_init.lua`) or `lua/privatewar/modules/<id>.lua` |
| Global table | `MODULE` |
| Required | none (`Name` is shown as the settings group title) |
| Enable ConVar | `pw_module_<id>_enabled` |
| Contract | [core.md](../../api/core.md), "Settings", "Auto-subscription", "Client messages", "Privileges" |

## When to use it

A module is code that is always present: rules that apply in every mode, a library for your other content, net
messages, settings. Modes, perks and other content hold behaviour of one entity; a module holds the shared part.

## How a module lives

- Every `MODULE:PW_<Name>(...)` method is subscribed to that hook automatically while the module is enabled; `self`
  is the module. Engine hooks go through `PW.HookFor(MODULE, "<Hook>", function(self, ...) end)`, which also stops
  while the module is disabled.
- Module files load before every content kind: set your library (`PW.MyPack = PW.MyPack or {}`) at load time and your
  content can use it.
- Client to server messages go through `PW.Net.Receive(name, { who, phases?, rate, maxLen, owner = MODULE },
  handler)`: privilege, phase, rate and length are checked before the handler, and nothing runs while the module is
  disabled.
- Named permissions: `PW.Privilege("my_pack.reset", "superadmin")` declares one, `PW.Can(ply, "my_pack.reset")`
  checks it (CAMI admin mods are used when present).

## Settings

Declare `MODULE.Settings = { <key> = <declaration> }` in `shared.lua`, so both realms know the schema. The full id is
`<module id>.<key>`.

| Field | Meaning |
| --- | --- |
| `type` | `"int"`, `"float"`, `"bool"`, `"enum"` or `"set"` (required) |
| `scope` | `"match"` (default), `"server"` or `"client"` |
| `default` | Required; a valid value inside `min`/`max` |
| `min`, `max` | For `int` and `float` |
| `options` | List of strings, required for `enum`, optional for `set`; may be a function returning the list |
| `label` | Display text; defaults to the key |
| `description` | Text shown next to the field in the settings screens |

| Scope | Where it appears | Stored as | Read with |
| --- | --- | --- | --- |
| `match` | Custom Game > GAME SETUP, a group per enabled module after the mode's group, titled by `MODULE.Name`; edited by the host in the lobby; a playlist sets it through `Settings` | The host's pending value; fixed for the whole match from PREMATCH on (a snapshot) | `self:Setting(key)` on the server |
| `server` | Settings (F2) > Host settings | Server ConVar `pw_<module id>_<key>`, archived, replicated | Both realms |
| `client` | Settings (F2) > Personal settings | Client ConVar `pw_<module id>_<key>`, archived | The client |

`self:Setting(key)` on a module or mode is `PW.Setting("<id>.<key>")`. Changes of a `match` setting during a match
apply to the next match.

## Example 1: a minimal module

```lua
-- lua/privatewar/modules/my_pack_motd.lua
MODULE.Name = "My pack welcome"

---@param phase PW.PhaseName
function MODULE:PW_PhaseChange(phase)
    if phase == "LIVE" then PrintMessage(HUD_PRINTTALK, "My pack is installed. Good hunting.") end
end
```

`PW_PhaseChange(phase, oldPhase, endsAt)` is a server notification; the single file is shared, so guard engine calls
that exist only on the server when a hook fires on both realms.

## Example 2: a module with all three scopes

Kill reward: an enemy kill heals the killer. The host sets the amount per match, a host option prints a chat line,
and each player can turn a screen flash on or off.

```lua
-- lua/privatewar/modules/my_pack_killreward/shared.lua
MODULE.Name = "Kill reward"
MODULE.Settings = {
    heal = { type = "int", default = 25, min = 0, max = 100, label = "Health per kill",
        description = "Health an enemy kill restores, up to the maximum." },
    announce = { scope = "server", type = "bool", default = false, label = "Print kill rewards in chat" },
    flash = { scope = "client", type = "bool", default = true, label = "Flash the screen when your health goes up" }
}
```

```lua
-- lua/privatewar/modules/my_pack_killreward/init.lua
---@param victim Player
---@param attacker Entity
function MODULE:PW_PlayerKilled(victim, attacker)
    if not IsValid(attacker) or not attacker:IsPlayer() or attacker == victim or not attacker:Alive() then return end
    local killer = attacker --[[@as Player]]
    if PW.IsEnemy ~= nil and not PW.IsEnemy(killer, victim) then return end
    local base = tonumber(self:Setting("heal")) or 0
    local heal = PW.Stat ~= nil and PW.Stat(killer, "my_pack_kill_heal", base) or base
    if heal <= 0 then return end
    killer:SetHealth(math.min(killer:GetMaxHealth(), killer:Health() + math.floor(heal)))
    if self:Setting("announce") then killer:ChatPrint("Kill reward: +" .. math.floor(heal) .. " health") end
end
```

```lua
-- lua/privatewar/modules/my_pack_killreward/cl_init.lua
local last, flashUntil = 0, 0
local tint = Color(80, 220, 120, 40)

PW.HookFor(MODULE, "HUDPaint", function(self)
    local ply = LocalPlayer()
    if not IsValid(ply) or PW.Phase.GetPhase() ~= "LIVE" then return end
    local health = ply:Health()
    if health > last and self:Setting("flash") then flashUntil = CurTime() + 0.3 end
    last = health
    if CurTime() < flashUntil then
        surface.SetDrawColor(tint)
        surface.DrawRect(0, 0, ScrW(), ScrH())
    end
end)
```

- `PW_PlayerKilled(victim, attacker, dmg)` is a server notification fired during LIVE; return nothing from it.
- `PW.Stat(killer, "my_pack_kill_heal", base)` lets a perk scale the reward (see [perks](perks.md), "Field
  Dressing"). Guard it: the perks module may be disabled.
- The `match` value is read on the server. On a client, `PW.Setting` of a `match` setting returns the default, because
  the match snapshot is not replicated; send what clients need yourself.

Using the settings elsewhere:

```lua
-- A mode that wants a different default for its matches (lua/privatewar/modes/<id>.lua):
MODE.SettingDefaults = { ["my_pack_killreward.heal"] = 50 }

-- A playlist that sets the value for its matches (lua/privatewar/playlists/<id>.lua):
PLAYLIST.Settings = { ["bots.fill"] = 12, ["my_pack_killreward.heal"] = 0 }
```

## Pitfalls

- Declare settings in `shared.lua` (or the single file), never only in `init.lua`: the client builds the forms and
  the client ConVars from the schema.
- An invalid declaration is skipped with one log line; check the console after `pw_reload`.
- A `server` or `client` setting added after the boot gets its ConVar only on the next `pw_reload`.
- Keep owner ids unique: ConVar names `pw_<owner>_<key>` can collide between owners.
- A module's engine hooks added with plain `hook.Add` keep running while it is disabled; use `PW.HookFor`.
- A module disabled by the host loses its `PW_*` subscriptions; clean up its owned state with a stable
  `PW_EntityDisabled` listener ([content pack](content-pack.md)).

## Testing

Call the module method with a stand-in `self` that answers `Setting`:

```lua
-- lua/tests/my_pack/my_pack_killreward.lua
---@param health integer
---@return table
local function killer(health)
    local ply = { hp = health }
    function ply:IsValid() return true end
    function ply:IsPlayer() return true end
    function ply:Alive() return true end
    function ply:Health() return self.hp end
    function ply:GetMaxHealth() return 100 end
    function ply:SetHealth(value) self.hp = value end
    return ply
end

return {
    groupName = "My pack kill reward",
    cases = {
        {
            name = "An enemy kill heals by the match setting, capped at the maximum",
            func = function()
                stub(PW, "IsEnemy").returns(true)
                local module = PW.Registries.modules.Get("my_pack_killreward")
                local fakeSelf = { Setting = function(_, key) return ({ heal = 25, announce = false })[key] end }
                local ply = killer(60)
                module.PW_PlayerKilled(fakeSelf, {}, ply)
                expect(ply.hp).to.equal(85)
                module.PW_PlayerKilled(fakeSelf, {}, ply)
                expect(ply.hp).to.equal(100)
            end
        }
    }
}
```

The stand-in player has no perks, so `PW.Stat` returns the base value. In the game: change "Health per kill" in Game
Setup, play a match, and check the Host and Personal settings screens list the other two fields.

## Read next

- [core.md](../../api/core.md): "Settings", "Auto-subscription", "Client messages", "Privileges", "Hot reload".
- [ui.md](../../api/ui.md), "Settings screen (T-7.2)".
