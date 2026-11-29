# Recipe: a bot behaviour

Back to [Extending Private War](../extending.md).

| | |
| --- | --- |
| Folder | `lua/privatewar/bot_behaviors/` |
| Global table | `BEHAVIOR` |
| Required | `Rank(bot, ctx)`, `Weight(bot, ctx)`, `Update(bot, ctx)` |
| Optional | `Modes` (list of mode ids, default every mode), `Interval` (seconds, default 1, minimum 0.1), `MinRun`, `Cooldown`, `OnStart`, `OnEnd`, `OnSuspend`, `OnResume` |
| Enable ConVar | `pw_behavior_<id>_enabled` |
| Contract | [bots-blackboard.md](../../api/bots-blackboard.md), "`bot_behaviors`", "Intent", "Goal API" |

## When to use it

- Bots should do something new in a situation the built-in behaviours do not cover (example 1).
- Bots should play your mode better than the generic `objective` behaviour does (example 2).

For a new objective in a mode, first try `MODE:BotObjectives(team)` with a built-in action (`capture`, `defend`,
`collect`, `deny`, `hold`): the `objective` behaviour then does the work ([modes recipe](modes.md)).

## How the brain chooses

- The brain runs at 10 Hz per bot. Each candidate behaviour answers `Rank`: a bucket name (`"survival"` 40,
  `"combat"` 30, `"objective"` 20, `"roam"` 10) or a number above 0; `nil`, `false` or 0 means "not a candidate now".
  The highest bucket wins; inside it `Weight` decides, weighted-random among the options close to the best.
- The running behaviour gets a commitment bonus, `MinRun` seconds before it can be replaced and, after it ends,
  `Cooldown` seconds before it runs again.
- `Update` returns a transition: `PW.BotBrain.Continue()`, `PW.BotBrain.ChangeTo(id, reason?)`,
  `PW.BotBrain.SuspendFor(id, reason?)` or `PW.BotBrain.Done(reason?)`. Returning nothing counts as `Done`.
- `ctx` holds `bot`, `board`, `now`, `running`, `state` (a table for this run, inside the lifecycle methods),
  `order`, `contacts` (`PW.BotContact[]`: `ent`, `pos`, `visible`, `time`, `source`, ...), `memory`, `goal` and
  `target`, and the helpers `ctx:Intent()`, `ctx:SetGoal(point, radius, priority)`, `ctx:ClearGoal()`,
  `ctx:GoalStatus()`, `ctx:SetTarget(ent)`, `ctx:Contact(ent)`.
- A bot acts only through its intent and goal: `ctx:Intent()` (`stance`, `buttons`, `weapon`, `sprint`, `drive`, ...),
  `ctx:SetGoal` (priorities `"hunt"` < `"guard"` < `"objective"` < `"tactical"` < `"critical"`) and
  `ctx:SetTarget`. Never move, teleport, heal or damage a bot directly.
- A mode can forbid a behaviour for a bot with the question `PW_CanRunBotBehavior(bot, id)` (exactly `false`
  forbids), as Infection does per role.

## Example 1: a new situation

A badly hurt bot that sees no enemy crouches until it has recovered a little.

```lua
-- lua/privatewar/bot_behaviors/my_pack_catch_breath.lua
BEHAVIOR.Interval = 0.5
BEHAVIOR.MinRun = 1
BEHAVIOR.Cooldown = 5

---@param bot Player
---@param ctx PW.BotBrainCtx
---@return PW.BotRank
function BEHAVIOR:Rank(bot, ctx)
    if bot:Health() >= 30 then return false end
    for _, contact in ipairs(ctx.contacts) do
        if contact.visible then return false end
    end
    return "survival"
end

---@return number
function BEHAVIOR:Weight()
    return 0.5
end

---@param ctx PW.BotBrainCtx
function BEHAVIOR:OnStart(_, ctx)
    ctx:ClearGoal()
end

---@param ctx PW.BotBrainCtx
function BEHAVIOR:OnEnd(_, ctx)
    ctx:Intent().stance = "stand"
end

---@param bot Player
---@param ctx PW.BotBrainCtx
---@return PW.BotTransition
function BEHAVIOR:Update(bot, ctx)
    if bot:Health() >= 50 then return PW.BotBrain.Done("recovered") end
    ctx:Intent().stance = "crouch"
    return PW.BotBrain.Continue()
end
```

Something must heal the bot for it to recover (a perk, a killstreak); otherwise the behaviour simply holds the bot
crouched until it sees an enemy, when a combat behaviour outranks it.

## Example 2: a behaviour for your mode

For the [Uplink mode](modes.md): when the enemy team holds the uplink and the bot sees nobody, it moves to the zone.

```lua
-- lua/privatewar/bot_behaviors/my_pack_uplink_rally.lua
BEHAVIOR.Modes = { "my_pack_uplink" }
BEHAVIOR.Interval = 0.5
BEHAVIOR.MinRun = 2
BEHAVIOR.Cooldown = 4

---@param ctx PW.BotBrainCtx
---@return boolean
local function seesEnemy(ctx)
    for _, contact in ipairs(ctx.contacts) do
        if contact.visible then return true end
    end
    return false
end

---@param bot Player
---@param ctx PW.BotBrainCtx
---@return PW.BotRank
function BEHAVIOR:Rank(bot, ctx)
    local holder = GetGlobal2Int("my_pack_uplink_holder", 0)
    if holder == 0 or holder == bot:Team() or seesEnemy(ctx) then return false end
    return "objective"
end

---@return number
function BEHAVIOR:Weight()
    return 0.8
end

---@param ctx PW.BotBrainCtx
function BEHAVIOR:OnStart(_, ctx)
    local zone = PW.Map.GetModeData("my_pack_uplink")
    if zone ~= nil then ctx:SetGoal(zone.pos, zone.radius * 0.5, "objective") end
end

---@param ctx PW.BotBrainCtx
---@return PW.BotTransition
function BEHAVIOR:Update(_, ctx)
    if seesEnemy(ctx) then return PW.BotBrain.Done("contact") end
    local status = ctx:GoalStatus()
    if status == nil or status == "arrived" or status == "failed" or status == "unreachable" then
        return PW.BotBrain.Done(status or "no goal")
    end
    return PW.BotBrain.Continue()
end

---@param ctx PW.BotBrainCtx
function BEHAVIOR:OnEnd(_, ctx)
    ctx:ClearGoal()
end

---@param bot Player
---@param ctx PW.BotBrainCtx
function BEHAVIOR:OnSuspend(bot, ctx) self:OnEnd(bot, ctx) end
```

- `Modes` keeps it out of every other mode.
- It reads only public data: the NW2 global the mode publishes and the map data. Bot logic must not read hidden
  enemy positions; perception (`ctx.contacts`, `ctx.memory`) is the only source of enemy knowledge.
- A goal of a lower priority than the running one is refused; `"objective"` is above `"hunt"` and `"guard"`.
- `OnEnd` and `OnSuspend` release what the behaviour set (goal, stance, buttons). The brain clears `sprint`, `drive`
  and `slideAt` itself when another behaviour takes over.

## Other bot kinds

- `bot_personalities` (`PERSONALITY`, required `Name` and `type`, `"active"` or `"stationary"`): data read by the bot
  modules (`crouch_chance`, `aggression`, `engage_range`, `cover_chance`, `flank_radius`, `third_party_delay`,
  `mobility`, `class_weights`). Only those fields have an effect; copy a built-in file.
- `bot_difficulties` (`DIFFICULTY`): the tiers of the match setting `bots.difficulty`. Its option list is fixed
  (`recruit`, `regular`, `hardened`, `veteran`, `mix`), so a new tier file cannot be selected; change the existing
  tiers through `PW_PreRegister` if you must.
- `objective_actions` (`OBJECTIVEACTION`, required `Update`): how the `objective` behaviour performs one action id.
  Read the built-ins in `lua/privatewar/objective_actions/` and "Registered objective handlers" in the contract
  before adding one; a mode must list it in `Dependencies.objective_actions`.

## Pitfalls

- Writing `buttons`, `stance` or `weapon` and never clearing them: the intent persists after your behaviour ends.
- A `Rank` that is cheap is required: it runs for every bot at its `Interval`. Avoid traces and `ents.Find*` there.
- Do not use `math.random` for decisions that tests must reproduce; the built-ins use the bot modules' random
  helpers.
- Remember dead bots: the brain ends the whole stack on death, so `OnEnd` runs then.

## Testing

`Rank` and `Update` take plain tables, so a stand-in bot and context are enough for the decision logic:

```lua
-- lua/tests/my_pack/my_pack_catch_breath.lua
---@param health integer
---@param visible boolean
---@return table bot, table ctx
local function fixture(health, visible)
    local intent = { buttons = 0 }
    local bot = { Health = function() return health end }
    local ctx = { contacts = { { visible = visible } }, Intent = function() return intent end }
    return bot, ctx
end

return {
    groupName = "My pack catch breath",
    cases = {
        {
            name = "Only a hurt bot that sees nobody is a candidate",
            func = function()
                local def = PW.Registries.bot_behaviors.Get("my_pack_catch_breath")
                expect(def:Rank(fixture(20, false))).to.equal("survival")
                expect(def:Rank(fixture(20, true))).to.beFalse()
                expect(def:Rank(fixture(80, false))).to.beFalse()
            end
        },
        {
            name = "Crouches while hurt and is done once recovered",
            func = function()
                local def = PW.Registries.bot_behaviors.Get("my_pack_catch_breath")
                local bot, ctx = fixture(20, false)
                expect(def:Update(bot, ctx)).to.equal(PW.BotBrain.Continue())
                expect(ctx:Intent().stance).to.equal("crouch")
                local healed = fixture(60, false)
                expect(def:Update(healed, ctx)).toNot.equal(PW.BotBrain.Continue())
            end
        }
    }
}
```

Engine scenarios with real bots are slow; keep them few and with generous timeouts (the repository suites
`bots_behaviors_*.lua` show the pattern). In the game, `pw_bot_goto` and `pw_bot_intent` (privilege `pw.bots.debug`)
help to stage a situation.

## Read next

- [bots-blackboard.md](../../api/bots-blackboard.md): blackboard, intent, goal API, stimuli, kinds, mode objectives.
- [modes.md](../../api/modes.md), "`BotObjectives`".
