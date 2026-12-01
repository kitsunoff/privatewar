# Recipe: classes, operators, calling cards, store items and unlocks

Back to [Extending Private War](../extending.md).

| Kind | Folder | Global | Required | Enable ConVar |
| --- | --- | --- | --- | --- |
| Class presets | `lua/privatewar/classes/` | `CLASS` | `Name` string, `Loadout` table | `pw_class_<id>_enabled` |
| Operator models | `lua/privatewar/models/` | `MODEL` | `Name` string, `Model` string | `pw_model_<id>_enabled` |
| Calling cards | `lua/privatewar/cards/` | `CARD` | `Name` string, `Material` string | `pw_card_<id>_enabled` |
| Store bundles | `lua/privatewar/bundles/` | `BUNDLE` | `Name` string, `Price` number, `Items` table | `pw_bundle_<id>_enabled` |

Contracts: [loadout.md](../../api/loadout.md) "Classes", [operators.md](../../api/operators.md),
[calling-cards.md](../../api/calling-cards.md), [economy.md](../../api/economy.md),
[progression.md](../../api/progression.md) "Unlock authority and entitlements".

All four are data only. `Price`, `Unlock`, `Rarity` (`"common"`, `"rare"`, `"epic"`, `"legendary"`; display only)
and `Description` are optional where the kind allows them.

## When to use it

- A class preset: a ready loadout offered in the in-match class picker and used by bots (example 1).
- An operator model or a calling card players can unlock or buy (example 2).
- A store bundle that sells several items together (example 2).
- An item that is only given as a reward, granted from your code (example 3).

## Example 1: a class preset

```lua
-- lua/privatewar/classes/my_pack_breacher.lua
CLASS.Name = "Breacher"
CLASS.Description = "Shotgun entry with fast feet; scavenges ammo and marks attackers."
CLASS.Loadout = {
    primary = "weapon_shotgun", secondary = "weapon_pistol", melee = "weapon_crowbar",
    lethal = "frag", tactical = "flash",
    perk1 = "fleet_foot", perk2 = "scavenger", perk3 = "retaliation",
    streak1 = "uav", streak2 = "ammo_cache", streak3 = "airstrike"
}
```

- `Loadout` maps slot ids to entity ids (a list for a slot with `count > 1`, `builds` for attachment builds). Each
  perk must match its slot's group (`fleet_foot` 1, `scavenger` 2, `retaliation` 3).
- Pick X: three weapons, two equipment items and three perks at cost 1 each make 8 of the default budget of 10;
  killstreaks are free.
- A preset is repaired against the match settings like a player's class: removed items are listed, and a class over
  the budget is shown N/A with the reason. Locked items are removed for a player who has not unlocked them.
- Presets appear in the in-match class picker (after the player's own classes), not in the LOADOUT editor. Bots pick
  enabled presets when the match setting `bots.classes` includes `"preset"`.
- `CLASS.Hidden = true` removes a preset from every human picker; it stays available to code, for example a mode's
  `PW_PlayerLoadout` answer `PW.Classes.Get("my_pack_breacher").Loadout`.

## Example 2: an operator model, a calling card and a bundle

```lua
-- lua/privatewar/models/my_pack_arctic.lua
MODEL.Name = "Arctic Operator"
MODEL.Model = "models/player/arctic.mdl"
MODEL.Price = 800
MODEL.Rarity = "rare"
```

```lua
-- lua/privatewar/cards/my_pack_frontline.lua
CARD.Name = "Frontline"
CARD.Material = "my_pack/cards/frontline.png"
CARD.Rarity = "rare"
CARD.Unlock = 15
```

```lua
-- lua/privatewar/bundles/my_pack_arctic_kit.lua
BUNDLE.Name = "Arctic Kit"
BUNDLE.Price = 1000
BUNDLE.Rarity = "rare"
BUNDLE.Items = {
    { kind = "models", id = "my_pack_arctic" },
    { kind = "cards", id = "my_pack_frontline" }
}
```

- `MODEL.Model` is a player model path. An economy entry governs its model: the same path is no longer offered as a
  free stock choice in LOADOUT > OPERATOR. The built-in samples (`swat`, `urban`, `riot`, `combine_elite`) are stock
  models with a price.
- `CARD.Material` is a path under `materials/` of your addon; the built-in cards are 512 x 128 PNG files (4:1).
  Players need your addon installed to see the art; a missing material shows a plain rarity plate.
- An item with a `Price` and no `Unlock` is sold in the STORE only. An item with both can be unlocked by level or
  bought. A bundle is sold only while the daily or weekly rotation features it; an item of a bundle that does not
  resolve hides the bundle.

## Unlock fields

Every content kind with an `Unlock` field (weapons, perks, equipment, killstreaks, wildcards, models, cards) reads it
the same way:

| Value | Meaning |
| --- | --- |
| omitted | Open, unless the item has a `Price` (then STORE only) |
| `12` | Unlocks at player level 12 (weapon options: weapon level) |
| `{ core = 0.4 }` | Unlocks at 40% of the content-driven core of the level curve (the built-in Elite card) |
| `false` or `{ level = false }` | Never by level: only a grant (or a purchase, with a `Price`) opens it |
| `{ level = false, reward = "my_pack", hint = "Get 10 headshots in one match" }` | Grant only; `reward` lists it under that source in `PW.Unlocks.ListRewards`, `hint` is shown while locked (at most 128 bytes) |

Decision order (first match wins): unknown item, hidden option, the question `PW_UnlockOverride`, the Host setting
`progression.unlockall`, a grant, a purchase, `Unlock = false`, the price-only rule, then the level. Bots ignore
locks. Do not put grant-only items in a class preset.

## Example 3: a reward granted from code

A calling card for 10 headshots in one match, granted once per player.

```lua
-- lua/privatewar/cards/my_pack_sharpshooter.lua
CARD.Name = "Sharpshooter"
CARD.Material = "my_pack/cards/sharpshooter.png"
CARD.Rarity = "epic"
CARD.Unlock = { level = false, reward = "my_pack", hint = "Get 10 headshots in one match" }
```

```lua
-- lua/privatewar/modules/my_pack_rewards/shared.lua
MODULE.Name = "My pack rewards"
```

```lua
-- lua/privatewar/modules/my_pack_rewards/init.lua
local grantId = "my_pack:sharpshooter"
local counts = setmetatable({}, { __mode = "k" })

function MODULE:PW_MatchStart()
    counts = setmetatable({}, { __mode = "k" })
end

---@param ply Player
---@param eventId string
function MODULE:PW_ScoreEvent(ply, eventId)
    if eventId ~= "headshot" or ply:IsBot() then return end
    local unlocks = PW.Unlocks
    if unlocks == nil or not unlocks.IsReady(ply) or unlocks.HasClaim(ply, grantId) then return end
    counts[ply] = (counts[ply] or 0) + 1
    if counts[ply] < 10 then return end
    unlocks.Grant(ply, { { kind = "cards", id = "my_pack_sharpshooter" } }, { source = "my_pack", grant = grantId })
end
```

- `PW.Unlocks.IsReady(ply)` is true once the player's client uploaded its unlock data; before that `Grant` refuses
  with `notready` and changes nothing.
- `grant` makes the reward idempotent: a second `Grant` with the same id returns `0, "claimed"`. `HasClaim` checks it
  first; claims are stored on the player's computer with the rest of their progression.
- `source` is lowercase letters and `_`, at most 16 bytes; the grant id at most 64 bytes of letters, digits, `_`, `-`,
  `.` and `:`.
- To give XP or currency with the items, queue `PW.Progression.AddXP` and `PW.Progression.AddCurrency` first and call
  `Grant` last, after the same readiness and claim checks.
- The player sees the card unlocked in LOADOUT > CALLING CARD. Hosts can do the same by hand:
  `pw_unlock_grant <player> <key>`, `pw_unlock_revoke <player> <key>`, `pw_unlock_list <player>` (keys such as
  `cards:my_pack_sharpshooter`).

Opening items for everyone, for example during an event of your pack, is a question answer; it must give the same
answer on both realms:

```lua
-- in a shared module file
function MODULE:PW_UnlockOverride(_, kind)
    if kind == "models" and GetGlobal2Bool("my_pack_free_models", false) then return true end
end
```

## Pitfalls

- A preset that references a locked or grant-only item loses that item for players without it.
- Granting to bots: refused (`bot`). Granting before `IsReady`: refused (`notready`); defer the whole reward.
- Progression files are client-local and forgeable by design; do not build anything competitive on grants.
- Changing the `Model` path of a sold model changes what players who bought it see.

## Testing

```lua
-- lua/tests/my_pack/my_pack_progression.lua
return {
    groupName = "My pack progression content",
    cases = {
        {
            name = "The Sharpshooter card is a reward of the my_pack source",
            func = function()
                expect(PW.Unlocks.KeyOf({ kind = "cards", id = "my_pack_sharpshooter" }))
                    .to.equal("cards:my_pack_sharpshooter")
                local found = false
                for _, item in ipairs(PW.Unlocks.ListRewards("my_pack")) do
                    if item.kind == "cards" and item.id == "my_pack_sharpshooter" then found = true end
                end
                expect(found).to.beTrue()
            end
        },
        {
            name = "The Breacher preset is registered and visible",
            func = function()
                local preset = PW.Registries.classes.Get("my_pack_breacher")
                expect(preset).to.exist()
                expect(preset.Hidden).to.beNil()
            end
        }
    }
}
```

In the game: check the preset in the death class picker (N/A reasons included), the model in LOADOUT > OPERATOR and
in the STORE, the card lock text, and a real grant with a fresh profile (the repository suites `unlocks*.lua` show
the grant and claim cases).

## Read next

- [progression.md](../../api/progression.md): XP, levels, unlock decisions, grants, claims, hooks, storage.
- [economy.md](../../api/economy.md): prices, purchases, the rotation.
- [loadout.md](../../api/loadout.md), "Classes".
