# Recipe: a content pack addon

Back to [Extending Private War](../extending.md).

## When to use it

Always, for anything you ship yourself. Your modes, perks, maps and other content go in a separate GMod addon with
the same `lua/privatewar/` layout as the gamemode. The gamemode stays untouched, the host can install or remove your
pack, and the per-entity enable ConVars let the host switch single entries off.

The real reference is the Infection addon, `addons/privatewar-infection/`. It ships a mode, a module with server and
client parts, a HUD element, two bot behaviours, a weapon adapter and type annotations, and it is removable between
sessions.

## Layout

```text
addons/my_pack/
  addon.json
  lua/privatewar/
    modes/my_pack_uplink.lua
    modules/my_pack_rules/shared.lua
    modules/my_pack_rules/init.lua
    modules/my_pack_rules/cl_init.lua
    perks/my_pack_last_stand.lua
    hud/my_pack_uplink.lua
    maps/gm_construct.lua            -- careful: see "Ids and uniqueness"
    types/my_pack.lua                -- lua-language-server annotations only
  lua/tests/my_pack/my_pack_rules.lua
  materials/my_pack/cards/sharpshooter.png
```

| Infection file | Kind | What it shows |
| --- | --- | --- |
| `modes/pw_infection.lua` | mode | A `round_base` child that answers many `PW_*` questions (respawn, teams, loadout, overrides) |
| `modules/pw_infection_rules/` | module | `shared.lua`, `init.lua`, `cl_init.lua` plus extra `sh_*`/`sv_*` files; settings-free rules and net messages |
| `hud/pw_infection_status.lua` | HUD element | `Phases`, `ShouldDraw`, cached strings, `PW.HUD.S` scaling |
| `bot_behaviors/pw_infection_escape.lua`, `pw_infection_pursuit.lua` | bot behaviours | `Modes = { "pw_infection" }`, intent and goal use only |
| `weapon_adapters/pw_infection_fists.lua` | weapon adapter | A tiny adapter that only changes bot input rules for one SWEP |
| `types/pw_infection.lua` | none | `---@meta` annotations; no kind scans `types/`, so it never runs |

## `addon.json`

The Infection addon uses:

```json
{
    "title": "Private War: Infection",
    "type": "servercontent",
    "tags": ["fun"],
    "ignore": [
        ".*",
        "**/.*",
        "lua/tests/*",
        "*.md",
        "*.sh",
        "*.nix"
    ]
}
```

- `ignore` keeps tests, notes and scripts out of the Workshop upload. Keep `lua/tests/*` in it.
- The weapon integrations use `"type": "weapon"`; the gamemode itself is `"type": "gamemode"`.
- Players who join a host need the same version of your addon. Private War does not download materials or Lua of
  other addons to clients for you.

## How the merged tree picks your files up

- GMod mounts every addon's `lua/` into one tree. The loader lists `lua/privatewar/<folder>/*` of that tree, so your
  files sit next to the built-in ones. No registration call, manifest or `autorun` file is needed.
- Module files load before content files. Your mode, HUD element or behaviour may therefore read your module's
  library at load time, as the Infection mode does with `local lib = PW.Infection`.
- The loader sends your single files, `shared.lua` and `cl_init.lua` to clients. Extra files of a folder entity need
  `AddCSLuaFile` on the server and `include` on both realms, as `modules/pw_infection_rules/shared.lua` does:

```lua
-- lua/privatewar/modules/my_pack_rules/shared.lua
MODULE.Name = "My pack rules"
if SERVER then AddCSLuaFile("privatewar/modules/my_pack_rules/sh_rules.lua") end
include("privatewar/modules/my_pack_rules/sh_rules.lua")
```

## Ids and uniqueness

- The id is the file or folder name: lowercase letters, digits and `_`. An invalid name is skipped with one log line.
- Prefix every id with your pack name (`my_pack_uplink`, `my_pack_rules`). Infection uses `pw_infection`,
  `pw_infection_rules`, `pw_infection_pursuit`.
- Two addons with the same path (`lua/privatewar/perks/adrenaline.lua`) shadow each other in the merged tree; which
  one wins is not defined. Never ship a built-in path to replace built-in content. Instead:
  - inherit it under a new id with `Base = "<built-in id>"`;
  - patch it at registration with the question hook `PW_PreRegister(kind, id, tbl)`: edit `tbl` in place, or return
    `false` to veto;
  - for weapons, fill only missing fields with `reg.Register(tbl, class, { soft = true })`.
- Map data is the exception: its id is the map name, so only one `maps/<map>.lua` per map can exist. Ship map data
  for maps nobody else covers, or patch an existing entry through `PW_PreRegister`.
- Setting ids are `<owner id>.<key>` and their ConVars `pw_<owner id>_<key>`. Unique owner ids keep those unique.

```lua
-- Patch someone else's perk without replacing its file.
-- lua/privatewar/modules/my_pack_tuning/shared.lua
MODULE.Name = "My pack tuning"

-- A plain listener, added while this file runs. Module files load before every content kind, so it sees their
-- registrations. A MODULE:PW_PreRegister method would be subscribed only at the end of the boot, too late.
hook.Add("PW_PreRegister", "my_pack.tuning", function(kind, id, tbl)
    if kind == "perks" and id == "adrenaline" then tbl.HealPerTick = 4 end
end)
```

`PW_PreRegister(kind, id, tbl)` is a question asked before every registration, file or programmatic; `kind` is the
folder name. Return nothing to accept the edited table, `false` to veto the entry. Module subscriptions (`PW_*`
methods, `PW.HookFor`) are made when the registries resolve at the end of a boot, which is why the example uses a
plain `hook.Add`; it stays active even when your module is switched off.

## Battle passes

Copy the [example pass](../../../addons/privatewar/lua/privatewar_fixtures/examples/passes/example.lua) into your
pack's `lua/privatewar/passes/` directory. Use a pack-prefixed file name; its id and the individual tier ids are
permanent reward identifiers. Reordering tiers does not create new claims, but renaming a tier does. A pass has a
nonnegative integer `Price` in CR (`0` is free; the price is ignored when the economy is off). Set optional `Order`
to place it relative to other installed passes and use positive, per-tier `xp` costs in its ordered `Tiers` list.
A tier can pay at most 100,000 account XP before scaling (payable at the maximum supported 100× multiplier).
Another pass cannot be a tier reward.

A tier may also declare one `milestoneModel = { id = "my_pack_operator", name = "My Pack Operator" }`. The model
must have a unique milestone within the pass and use a grant-only `MODEL.Unlock`. A reached milestone on an owned
pass can grant its enabled model independently of ordinary receipts. The grant keeps storage available for
unclaimed ordinary item rewards across currently accessible passes, including future tiers on inactive passes,
and does not grant an overlapping item before its ordinary reward. It does not reserve slots for later purchases
or catalogue changes. Missing models or unavailable capacity defer the grant; a revoked item can be re-earned
if the player still meets the milestone.

List your [pass challenge templates](../../../addons/privatewar/lua/privatewar_fixtures/examples/challenges/example_pass_kills.lua)
by id in `PASS.Challenges`. Use `CHALLENGE.Pool = "none"` to keep them out of the general weekly rotation, set
`CHALLENGE.PassXP` for the pass that selected the challenge, and `CHALLENGE.Rewards.xp` separately for account XP.
The default draw is four templates per week when the pool has enough eligible templates. Challenges do not send
account reward XP back through the active pass; only match XP does that.

Server/client transport supports up to 16 enabled passes and 64 tiers per pass. The id `vanilla` is reserved for
Vanilla Pass: it joins normal `Order`/id sorting when there is room, but yields its slot when 16 or more eligible
pack passes are enabled. The permanent tier receipt ledger is shared across installed and removed passes; at
capacity it refuses new rewards without erasing old receipts.

## Optional dependency checks

| You depend on | How to check |
| --- | --- |
| Private War itself | Nothing to do: only the Private War loader reads `lua/privatewar/`. For an API break check `PW.API` (currently `1`) |
| Your own module, from your mode | Declare it in `MODE.Dependencies = { modules = { "my_pack_rules" } }`; a missing or disabled module aborts the match to the lobby before play. Also guard at runtime: the Infection mode calls `PW.Match.Abort("Infection requires its installed rules module")` when its library is missing |
| A built-in module | `IsValid(PW.Modules.Get("hardpoint"))` (the Hardpoint mode checks its module this way every tick) or a `nil` check of the library (`PW.Streaks ~= nil`) |
| Another addon's SWEP or entity | `weapons.GetStored("weapon_fists") ~= nil` (Infection's adapter `IsAvailable`) |
| Another addon's library | Check its global at the point of use, never at file load: load order between addons is not defined |

Clean up owned state when your content is switched off: a stable `hook.Add("PW_EntityDisabled", "<your id>", fn)`
listener survives the disable of your own module (its `PW_*` methods are already unsubscribed then). The Infection
module does this in `modules/pw_infection_rules/init.lua`. Such a listener only cleans up: it must not return a
value, error, or start gameplay.

## Pitfalls

- Defining a callback that uses the global `MODE`, `PERK` or `MODULE` after load: the global is gone. Capture a local
  (`local mode = MODE`) or use `self`.
- Indexing another addon's global at file load time. Read it when you need it.
- Hot unmount is not supported. Removing an addon is a between-session step: stop the game, remove it, start again.
- Changed client files reach a remote client only after a reconnect.
- Content that a host disables stays registered (`Get(id)` still returns it) but is invalid: check `IsValid()` or use
  `GetEnabledList()` for anything shown or picked in a match.

## Testing

- Put tests in `lua/tests/my_pack/*.lua` of your addon; GLuaTest runs them in a real server. In this repository the
  integration addons keep their tests in `addons/privatewar/lua/tests/privatewar/`.
- Make tests of an optional addon skip when it is not installed. The Infection suites use a case field
  `skip = absent` with:

```lua
---@return boolean
local function absent() return not file.Exists("privatewar/types/pw_infection.lua", "LUA") end
```

- A first smoke test of a pack checks that every entity registered and passed its required fields:

```lua
-- lua/tests/my_pack/my_pack_registry.lua
return {
    groupName = "My pack registers its content",
    cases = {
        {
            name = "Every entity of the pack is registered",
            func = function()
                expect(PW.Registries.modes.Get("my_pack_uplink")).to.exist()
                expect(PW.Registries.modules.Get("my_pack_rules")).to.exist()
                expect(PW.Registries.perks.Get("my_pack_last_stand")).to.exist()
            end
        }
    }
}
```

## Read next

- [core.md](../../api/core.md): "Entity files", "Registry", "Required fields", "Auto-subscription", "Enable
  ConVars", "Hot reload", "Hooks".
- [infection.md](../../api/infection.md): the contract of the reference addon.
- [packaging.md](../../packaging.md): how this repository builds its Workshop addons.
