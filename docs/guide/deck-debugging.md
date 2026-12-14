# Debug a live match on Steam Deck

Use this loop to start a match, run Lua probes without restarting the game, and save bot state locally. The Deck must
be free and the owner must explicitly authorize access. Use the repository's locked Deck commands through Nix. The
Private War and dev bridge addons must already be deployed, with `pw_dev` enabled. Configure `DECK_HOST` and
`DECK_USER` through the environment or a git-ignored `.deck.env`; never put connection details in the guide or probes.

## Start on the target map

From the repository root, start GMod on the built-in `gm_construct` before selecting a Workshop map. Starting directly
on a Workshop map can fail if Steam has not mounted it yet. The example uses `dm_deconstruct`; substitute an installed
map. The launch target expects GMod to be stopped. If GMod is already running a dev session, skip the first line and
wait for the current map with `make deck-ready` before switching.

```sh
nix develop --command env PW_MAP=gm_construct PW_GAMEMODE=privatewar PW_MAXPLAYERS=12 make deck-run &&
  nix develop --command env PW_DECK_READY_TIMEOUT=300 make deck-ready MAP=gm_construct MODE=privatewar &&
  nix develop --command env PW_DECK_READY_TIMEOUT=300 make deck-map MAP=dm_deconstruct MODE=privatewar
```

`deck-map` waits for both the server and the listen host's client on the target map; it does not reload if they are
already there. Keep `MODE=privatewar`: this is the engine gamemode, not the match mode. Do not send your Lua probe
until the readiness check succeeds. For a one-off probe that should close its own session afterward, see
[`run-game-with-lua`](../../TASKS.md#fresh-session-with-lua) instead.

## Start a match and iterate

Use **PLAY → Custom Game → START MATCH** in the lobby, or run this server-side Lua file while the match is in `LOBBY`.
The example starts Team Deathmatch on the current map. To get bots, the map needs a navmesh and **Fill with bots up to
N** in Game Setup must exceed the human player count. See the [playing guide](playing.md#start-solo-with-bots).

```sh
scratch=$(mktemp -d)
cat >"$scratch/start-match.lua" <<'LUA'
assert(PW.Match.GetPhase() == "LOBBY", "expected the lobby")
local mode = assert(PW.Modes.Get("tdm"), "Team Deathmatch is unavailable")
assert(PW.Match.Start(mode), "match start rejected; check the Deck console")
print("start accepted", game.GetMap(), PW.Match.GetPhase())
LUA
nix develop --command make deck-assert LUA="$scratch/start-match.lua" REALM=server
```

An accepted start does not mean the match is live yet. Check `PW.Match.GetPhase()` from the server and wait for `LIVE`
before measuring play. Edit your probe file and rerun `make lua-eval LUA=... REALM=server` as often as needed. Use
`REALM=client` for the listen host's client, not for the server-side bot state. Every call runs a new Lua chunk in the
same game: `local` variables do not carry over, but changes to globals, timers and hooks can persist until removed or
the map changes. Keep probes read-only where possible, and clean up any temporary hooks or timers you add.

## Save bot snapshots

Build a small JSON record rather than serializing the entire [bot blackboard](../api/bots-blackboard.md#blackboard).
The example uses entity indexes to identify bots within the current map, not as permanent IDs. It includes map time,
match phase, bot position, current behaviour and commander order when available, without collecting player names.

```sh
cat >"$scratch/bot-state.lua" <<'LUA'
local sample = { map = game.GetMap(), time = CurTime(), phase = PW.Match.GetPhase(), bots = {} }
for _, bot in ipairs(player.GetBots()) do
    local board = PW.Bot.Get(bot)
    local pos = bot:GetPos()
    sample.bots[#sample.bots + 1] = {
        id = bot:EntIndex(),
        team = bot:Team(),
        alive = bot:Alive(),
        pos = { x = pos.x, y = pos.y, z = pos.z },
        managed = board ~= nil,
        behavior = board and board.behavior and board.behavior.id or nil,
        order = board and board.order and board.order.id or nil,
    }
end
print(assert(util.TableToJSON(sample), "could not encode bot snapshot"))
LUA
nix develop --command bash -c '
  make --no-print-directory lua-eval LUA="$1/bot-state.lua" REALM=server >>"$1/bots.jsonl"
' bash "$scratch"
```

Repeat the last command to append snapshots at the moments you want to compare. Check the command exit status before
using a sample; diagnostics go to stderr. `lua-eval` captures synchronous `print` only, not later timer output. The
snapshot file stays local; do not commit or publish it. When done, stop the game if you started it and still have
permission to use the Deck: `nix develop --command bash scripts/deck/stop.sh`.
