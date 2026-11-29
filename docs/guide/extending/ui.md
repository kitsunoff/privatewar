# Recipe: a HUD element or a menu screen

Back to [Extending Private War](../extending.md).

| | HUD element | Screen |
| --- | --- | --- |
| Folder | `lua/privatewar/hud/` | `lua/privatewar/screens/` |
| Global table | `HUDELEMENT` | `SCREEN` |
| Required | `Draw(self)` | `Build(self, ctx)`, `Tab` (string) |
| Optional | `Order` (default 100), `Phases` (default every phase), `ShouldDraw(self)` | `Root`, `Order` (default 100), `Title`, `Hints`, `OwnsTabKeys` |
| Enable ConVar | `pw_hudelement_<id>_enabled` | `pw_screen_<id>_enabled` |
| Contract | [ui.md](../../api/ui.md), "HUD (`hud`)" | [ui.md](../../api/ui.md), "Kind `screens` and `SCREEN` (U-3)", "Router (U-3)" |

## When to use it

- A HUD element: information drawn every frame during a match (a mode's objective state, a timer, a status line).
- A screen: a page in the full-screen menu (PLAY, LOADOUT, PROGRESS, STORE tabs and the in-match menus).

Both files are shared (the loader also runs them on the server), but `Draw` and `Build` run only on the client. Keep
the top level of the file free of client-only calls.

## How a HUD element is drawn

- One `HUDPaint` listener of the `hud` module draws the enabled elements whose `Phases` contain the current phase,
  in `Order`, then by id. `ShouldDraw` can hide an element for a frame.
- Coordinates are in a 1920 x 1080 design space: `PW.HUD.X(x)`, `PW.HUD.Y(y)` stretch per axis, `PW.HUD.S(v)` scales
  uniformly. `PW.HUD.Font(id, size, weight?)` creates a font once and recreates it on a resolution change.
- `Draw` runs through `PW.Call` every frame: an error disables the element, and it must not allocate (cache strings,
  colours and fonts; rebuild a string only when its input changed).
- A client reads match state from NW2 values that the server publishes; it has no active mode. `pw_hud 0` hides the
  whole HUD.

## Example 1: a HUD element

For the [Uplink mode](modes.md), which publishes `my_pack_uplink_holder` (0, 1 or 2) and sets `HudScoreKey`.

```lua
-- lua/privatewar/hud/my_pack_uplink.lua
HUDELEMENT.Order = 40
HUDELEMENT.Phases = { "LIVE" }

local font
local text, colour = "", nil
local cachedHolder, cachedTeam = -1, -1

---Only while Uplink runs: the server publishes the running mode's score prefix in pw_hud_score.
---@return boolean
function HUDELEMENT:ShouldDraw()
    return GetGlobal2String("pw_hud_score", "") == "my_pack_uplink_"
end

function HUDELEMENT:Draw()
    local hud, ui = PW.HUD, PW.UI
    local ply = LocalPlayer()
    if hud == nil or ui == nil or not IsValid(ply) then return end
    font = font or hud.Font("my_pack_uplink", 28)
    local holder, mine = GetGlobal2Int("my_pack_uplink_holder", 0), ply:Team()
    if holder ~= cachedHolder or mine ~= cachedTeam then
        cachedHolder, cachedTeam = holder, mine
        if holder == 0 then
            text, colour = "UPLINK OPEN", ui.Style.text
        elseif holder == mine then
            text, colour = "WE HOLD THE UPLINK", ui.Style.team_friendly
        else
            text, colour = "ENEMY HOLDS THE UPLINK", ui.Style.team_enemy
        end
    end
    draw.SimpleText(text, font, hud.X(960), hud.Y(150), colour, TEXT_ALIGN_CENTER)
end
```

- The score bars and the timer need no element: the built-in `match_status` reads the mode's `HudScoreKey` and
  `pw_mode_ends`.
- `PW.UI.Style` holds the colour tokens (`text`, `text_muted`, `accent`, `team_friendly`, `team_enemy`, ...);
  `PW.UI.FontName(step)` names the kit fonts (`"h2"`, `"body"`, `"small"`, ...), as the Infection element uses them.
- `PW.Hud` (the registry of elements) and `PW.HUD` (the module's drawing library) are different tables.

## How screens are routed

- The menu has a stack of screens per tab. The tabs of the hub are `play`, `loadout`, `progress` and `store`; the
  in-match menus use `match` and `class`, and the postmatch summary uses `summary`.
- `Root = true` makes a screen the root of its tab; among roots the lowest `Order` wins (ties by id). The roots of the
  four hub tabs use `Order = 10`, the in-match roots the default 100, so a root of yours with a lower `Order` would
  replace a built-in tab. Do not do that by accident.
- Other screens are pushed on top: `PW.UI.Router.Push(root.model, "<screen id>")`, then `root:Rebuild()`. Back pops
  them.
- `Build(self, ctx)` gets `ctx.parent` (the content panel), `ctx.root` (the root panel), `ctx.router` (the model) and
  `ctx.SetFocus(model, id)`. Return the view panel; `nil` or an error skips the screen.
- Built-in screens have no extension slot for extra buttons. Open your screen from a command, a key or your own
  screen.

## Example 2: a screen and a command that opens it

```lua
-- lua/privatewar/screens/my_pack_stats.lua
SCREEN.Tab = "progress"
SCREEN.Title = "My pack stats"
SCREEN.Hints = { { action = "back", label = "Back" } }

---@param ctx table
---@return Panel
function SCREEN:Build(ctx)
    local view = vgui.Create("Panel", ctx.parent)
    view:Dock(FILL)
    local card = vgui.Create("PWInfoCard", view)
    card:Dock(TOP)
    card:SetTall(PW.UI.S(300))
    card:SetTitle("This session")
    local ply = LocalPlayer()
    local level = PW.Progression ~= nil and PW.Progression.GetLevel(ply) or 1
    local score = PW.Score ~= nil and PW.Score.Get(ply) or 0
    card:SetRows({ { "Level", tostring(level) }, { "Match score", tostring(score) } })
    return view
end
```

```lua
-- lua/privatewar/modules/my_pack_ui/shared.lua
MODULE.Name = "My pack menu"
```

```lua
-- lua/privatewar/modules/my_pack_ui/cl_init.lua
-- Opens the stats screen in the menu that is open (F1 in the lobby, Esc in a match opens one).
concommand.Add("my_pack_stats", function()
    local root = PW.UI ~= nil and PW.UI.CurrentRoot() or nil
    if root == nil then return end
    PW.UI.Router.SwitchTab(root.model, "progress")
    if PW.UI.Router.Push(root.model, "my_pack_stats") then root:Rebuild() end
end)
```

- `PWInfoCard` is a kit widget (title, key/value rows, text); the kit also has `PWButton`, `PWCardList`,
  `PWProgressBar` and others ([ui.md](../../api/ui.md), "Components (U-4)").
- `PW.UI.Focusable(panel, group, id)` makes a panel reachable with the gamepad and the arrow keys; the root collects
  focusable panels itself.
- `SwitchTab` returns `false` for a tab that the open root does not have (the in-match menu has only `match` and
  `loadout`); the push then lands on the active tab.

## Pitfalls

- Allocating in `Draw` (string concatenation, `Color(...)`, tables) every frame. Cache and rebuild on change.
- Reading match settings on the client: `match` settings are not replicated; publish what the HUD needs as NW2.
- Showing hidden enemy positions: the HUD may only show what the server published for this player (the radar uses
  `PW.Reveal` blips).
- A screen file that creates panels at load time: create them in `Build` only.

## Testing

Draw-independent logic belongs in shared pure functions that a test can call; the drawing itself is a human check.

```lua
-- lua/tests/my_pack/my_pack_ui.lua
return {
    groupName = "My pack UI",
    cases = {
        {
            name = "The Uplink element draws only in LIVE and the stats screen sits on the PROGRESS tab",
            func = function()
                local element = PW.Registries.hud.Get("my_pack_uplink")
                expect(element).to.exist()
                expect(element.Phases).to.deepEqual({ "LIVE" })
                local screen = PW.Registries.screens.Get("my_pack_stats")
                expect(screen.Tab).to.equal("progress")
                expect(screen.Root).to.beNil()
            end
        }
    }
}
```

In the game: take a screenshot at 1280 x 800 (the Steam Deck) and at 1920 x 1080, with keyboard and gamepad hints.

## Read next

- [ui.md](../../api/ui.md): style tokens and fonts, layout, focus, input, router, root panel, components, HUD, the
  built-in elements.
