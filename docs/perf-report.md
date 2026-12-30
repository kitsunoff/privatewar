# Performance report (T-10.4)

Final load test and profiler pass, 2026-11-07. Steam Deck, Proton, listen server, `maxplayers 12`, `gm_construct`.
Targets: `DESIGN.md` "Performance rules", `design/07-bots.md` "Performance budget" (`bots.tickbudget` 2 ms per
tick), `design/09-hud.md` (no allocations in `HUDPaint`), `design/00-core.md` d.6 (profiler).

## Summary

- The server Lua cost is small on average: 0.5 to 0.9 ms of the 15.2 ms tick (66 tick), p99 2 to 3.5 ms. The bot
  scheduler stays inside its budget: 0.12 to 0.25 ms per tick on average, p99 below 1.9 ms; 0.1 to 0.7 % of the
  ticks go over 2 ms, always because one job alone is longer than the budget.
- The worst finding was a stall, not a steady cost: every bot death built the bot class pool, which took about
  200 ms (one frozen frame of a fifth of a second per death, and about 2.2 s at the start of every match when all 11
  bots get a class in one tick). Root cause: `PW.Setting` rebuilt the whole settings index on every call outside the
  match snapshot. Fixed in the core: the pool now takes 14 to 26 ms, `PW.Setting` about 14 µs instead of 260 to
  290 µs.
- The largest steady allocation of the server was the stat mods sweep (`GetWeapons` for every player every tick,
  about 1.5 MB/s). Fixed: 81 µs per tick to about 3 µs, about 0 KB/s.
- The host's client runs at 110 to 130 fps (7.8 to 9.1 ms per frame on average, p99 11 to 14 ms). Our Lua is 0.35 to
  0.6 ms of it: the HUD (0.25 to 0.30 ms) and, in Domination, the flag drawing (0.22 ms).
- Lua net traffic with an idle host is close to zero: the gamemode sends only event messages (popups, hitmarkers,
  reveals) and the idle host earns none. NW2 traffic is engine side and not measured.

## Method

### Scenario

- 11 bots and the host (12 of 12 slots): `bots.fill 12` and, for the test only, `PW.BotsManager._FreeSlots = 0` (the
  manager normally keeps one slot free, which caps the bots at 10 with one human).
- TDM and DOM on `gm_construct`, score limit 1000 and no time limit, so the match does not end during the run.
- Each mode: start, wait 60 s (PREMATCH, countdown, every bot spawned), profile 180 s of LIVE, then
  micro-benchmarks, then `pw_abort`.
- The host is idle (nobody plays on the Deck): it stands, dies and respawns; its client draws the HUD (radar, popups,
  match status, DOM flags in DOM). `pw_bot_debug 0`.
- Every Deck action goes through the repository scripts under the Deck lock: `snap.sh` (deploy and map reload so the
  client runs the deployed code) and `cmd.sh` (the dev bridge).

### Profiler (dev only, never shipped)

`addons/privatewar-dev/lua/autorun/pw_profile.lua` with the pure aggregation in
`addons/privatewar-dev/lua/privatewar_dev/profile_stats.lua` (tests: `lua/tests/privatewar/dev_profile.lua`).

- `pw_dev_profile start <tag>` / `pw_dev_profile stop` on the server (bridge, server console or listen host); it
  starts and stops the host's client too (`pw_dev_profile_cl`). Reports go to the console as
  `[PW] profile <tag> <realm> ...` lines (`scripts/deck/logs.sh --once`).
- Zero cost while stopped: nothing is wrapped, no hook exists.
- While running:
  - every `hook.Add` callback is wrapped with a `SysTime()` timer and a `collectgarbage("count")` delta, keyed
    `<owner>@<event>` (owner: the string id, or `<kind>:<ClassName>` for an entity); rescanned every second;
    times are inclusive (a hook that dispatches another hook includes it);
  - every bot scheduler entry (`PW._BotSchedulerState`) and FIFO job is wrapped the same way, keyed
    `sched:<id prefix>` (`brain`, `perception`, `tactics`, `job`; `table` is the `bots_goal` path follower, whose
    id is its state table);
  - `net.Start` and the send functions are wrapped: bytes (`net.BytesWritten`) times human recipients per message;
  - every frame: the interval between frames, the top-level Lua hook time of the frame, the heap growth, the
    scheduler's last tick (`lastTickMs`), and on the client `RealFrameTime()`;
  - `pw_profile 1` (the core's `PW.Call` timings, `00-core.md` d.6) and `PW.Profile.Get()` in the report.
- Report: per series n, average, p50, p95, p99, max; per hook ms per second, calls per second, µs per call, ms per
  frame, longest call, KB allocated per second; the top hooks, owners, allocators, `PW.Call` entities and net
  messages.

### Limits of the method

- A listen server has no Lua access to the engine's own frame cost: `engine.ServerFrameTime` does not exist there.
  The server "frame" numbers are the interval between server `Think` calls (it follows the host's render frames on a
  listen server) and the Lua time spent in hooks. Engine work (physics, bot movement, traces' C++ part) is only
  visible as interval spikes.
- The load is not deterministic: how many bots see an enemy changes the aim and perception cost by a factor of 10
  between runs (TDM `bots_aim` was 25 µs per tick in a quiet run and 345 µs in a busy one). Fixed costs are
  therefore also measured with micro-benchmarks in the same game (`SysTime()` over 200 to 2000 calls).
- Wrapping costs about 1 µs per hook call; the allocation probe was added after the baseline run (the baseline has
  heap growth per realm, not per hook).
- Bots rarely kill each other on `gm_construct` in 3 minutes (0 to a few deaths per run), so death-time costs come
  from the micro-benchmarks.

## Numbers

### Server, per tick (ms)

| Run | Lua hooks avg | p95 | p99 | max | Scheduler avg | p95 | p99 | Over budget | Heap growth |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TDM before | 0.737 | 1.448 | 2.514 | 20.6 | 0.146 | 0.561 | 0.982 | 24 of 12067 | 2603 KB/s |
| DOM before | 0.527 | 1.150 | 2.040 | 16.6 | 0.115 | 0.573 | 0.945 | 15 of 12000 | 2379 KB/s |
| TDM after 1 (quiet) | 0.495 | 1.045 | 1.629 | 222.8 | 0.127 | 0.502 | 0.895 | 7 of 12000 | 2254 KB/s |
| DOM after 1 | 0.916 | 2.008 | 3.665 | 38.7 | 0.249 | 1.026 | 1.891 | 82 of 12067 | 2929 KB/s |
| TDM after 2 (busy) | 0.886 | 1.813 | 3.435 | 35.2 | 0.242 | 1.023 | 1.845 | 73 of 12000 | 2220 KB/s |
| DOM after 2 | 0.741 | 1.456 | 2.813 | 35.8 | 0.184 | 0.784 | 1.577 | 49 of 12000 | 1708 KB/s |
| TDM final | 0.836 | 1.694 | 2.946 | 22.5 | 0.215 | 0.839 | 1.548 | 40 of 12000 | 2086 KB/s |
| DOM final | 0.483 | 0.980 | 1.608 | 15.7 | 0.148 | 0.493 | 0.879 | 13 of 12000 | 1098 KB/s |

"After 1": the aim, win check and input fixes. "After 2": plus the stat mods fix. "Final": plus the settings index
fix. The 222.8 ms maximum of "TDM after 1" is the one bot death of that run: `bots_loadouts@PostPlayerDeath` took
212 ms (the class pool, fixed in "final").

Server tick interval (66 tick, 15.15 ms): average 15.0 ms in every run; p99 19 to 21 ms; maxima 28 to 47 ms besides
the death stall (final runs: p99 19.5 and 21.0 ms, max 35.5 and 31.3 ms).

### Server, top hooks (µs per call; one call per tick unless noted)

| Hook | TDM before | DOM before | After (runs 2 and final) | Note |
| --- | --- | --- | --- | --- |
| `bots_aim@Tick` | 266 | 114 | 25 to 345 | scales with bots that see a target; the params cache is a fixed saving (below) |
| `bots_scheduler@Think` | 150 | 117 | 117 to 252 | includes every bot tick and job it runs |
| `weapons_statmods@Think` | 81 (1.5 MB/s) | 81 | 3 to 28 (0.1 KB/s) | fixed |
| `PW.Match@Think` (`MODE:Think`) | 82 (tdm 54) | 53 (dom 25) | 54 to 68 (tdm 26) | the win check no longer sorts players in team modes |
| `bots_nav@Think` | 61 | 60 | 55 to 88 | cost-layer baking every tick |
| `bots_input@StartCommand` (per bot) | 24 | 20 | 19 to 29 | 140 to 260 KB/s |
| `sched:brain` (per bot tick, 10 Hz) | 22 | 30 | 22 to 49 | max 19 ms |
| `sched:perception` (per bot tick, 10 Hz) | 23 | 10 | 8 to 36 | |
| `sched:job` (`A*` slices, cover search) | 158 | 173 | 168 to 509 | max 15 to 20 ms: a job longer than the budget |

### Micro-benchmarks (in game, LIVE, 12 players)

| Cost | Before | After |
| --- | --- | --- |
| `PW.Setting` of a server-scope setting | 260 to 293 µs | 14 µs |
| `PW.Setting` of a match setting outside the snapshot (lobby) | 262 µs | 14 µs |
| Bot class pool (`PW.BotLoadouts.PoolFor`, every bot death; 11 per match start) | 194 to 222 ms | 14 to 26 ms |
| `progression.IsUnlocked` (47 calls per pool) | 4.4 ms | (follows `PW.Setting`) |
| Aim difficulty params per bot per tick (`ParamsFor` vs cached) | 0.8 to 2.2 µs and one 15-field table | 0.04 to 0.08 µs, no table |
| Stat mods tick, 12 players | 81 µs (profiled) | 2.5 to 3 µs |
| Team-mode win check (`modes:tdm` `Think`) | 53.5 µs | 25.9 µs |

### Client (host, HUD on)

| Run | Frame avg (ms) | p95 | p99 | max | Lua hooks avg | p99 | `HUDPaint` | Heap growth |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TDM before | 7.76 | 9.95 | 11.31 | 31.0 | 0.338 | 0.488 | 0.248 | 1528 KB/s |
| DOM before | 8.43 | 10.36 | 12.12 | 27.0 | 0.599 | 0.865 | 0.294 | 1747 KB/s |
| TDM after 2 | 8.54 | 10.78 | 12.93 | 47.2 | 0.355 | 0.519 | 0.253 | 1459 KB/s |
| DOM after 2 | 8.71 | 10.84 | 12.88 | 49.2 | 0.612 | 0.902 | 0.301 | 1686 KB/s |
| TDM final | 8.29 | 10.54 | 12.40 | 37.2 | 0.351 | 0.510 | 0.250 | 1509 KB/s |
| DOM final | 8.01 | 9.92 | 11.78 | 29.8 | 0.585 | 0.859 | 0.293 | 1834 KB/s |

No client code was changed; the client differences are run-to-run noise (what the host's camera sees).

HUD elements per frame (`PW.Call` timings, µs): `match_status` 64 to 77, `radar` 66 to 68, `dom` 61 (two calls),
`equipment` 25, `progression` 20 to 24, `streaks` 12, `popups` 4, `spectating` 3, `hitmarker` 1. DOM flags in the
world (`dom_flags@PostDrawTranslucentRenderables`): 0.22 ms per frame, five calls per frame.

### Net

Server to clients, Lua messages, 180 s per mode: only `DeathNoticeEvent` (engine Lua, 20 B, 0.01 per s). The
gamemode's messages are event driven (score popups, hitmarkers, reveals, class state, vote, lobby) and go to humans
only; an idle host earns none. `pw_bot_debug 1` adds its overlay message at 4 Hz (not measured here). Engine NW2
traffic (phase, scores, stat mods, streak state) is not visible to the Lua wrapper.

## Fixes

| Fix | Files | Effect |
| --- | --- | --- |
| Settings index reused while the mode and module lists hold the same entities (identity compare; a re-registration, re-resolution, disable or reload changes the lists) | `gamemodes/privatewar/gamemode/core/sh_settings_store.lua`, `lua/privatewar/types/settings.lua` | `PW.Setting` 260 to 290 µs to 14 µs; bot class pool 200 ms to 14 to 26 ms per bot death (2.2 s to about 0.2 s at match start) |
| Stat mods: the server reads a player's weapons only after a revision change or a `WeaponEquip` (the client path is unchanged) | `lua/privatewar/modules/weapons_statmods/shared.lua` | 81 µs and about 1.5 MB/s per tick to about 3 µs and 0 KB/s |
| Aim: difficulty params cached per bot (rebuilt when its difficulty copy, tier or tier entity changes); the aim debug record reused | `lua/privatewar/modules/bots_aim/init.lua`, `lua/privatewar/types/bots_aim.lua` | one 15-field table per bot per tick less (about 730 tables/s) |
| Team-mode win check builds no sorted player list (the standings of a team mode are the team kills) | `lua/privatewar/modules/match_rules/init.lua` | `modes:tdm` `Think` 53.5 µs to 25.9 µs |
| Input writer: rules that `_Rules` already merged are not merged again | `lua/privatewar/modules/bots_input/shared.lua` | one rules table per bot per tick less |

Tests: `lua/tests/privatewar/perf_hotpaths.lua` pins each fix (same answers, without the per-tick work);
`lua/tests/privatewar/dev_profile.lua` covers the profiler aggregation.

## Remaining hot spots (ranked)

1. **Bot class pool on every bot death, 14 to 26 ms.** `PoolFor` harvests every human's class state on every call
   (`docs/api/bots-blackboard.md` item 13: "taken whenever a pool is built"), and `ClassState` re-validates every
   class with about 50 unlock checks. With a human killing bots every few seconds this is still a visible hitch on a
   weak CPU. Options (contract change, orchestrator): harvest on upload, pick and level-up instead of per pool; or
   cache the pool per tick and per human state revision. A further core step: a registry revision counter so that
   `PW.Setting` does not call `GetList` twice per lookup (the remaining 14 µs).
2. **Scheduler jobs longer than the budget.** `sched:job` (`A*` slices, cover search), `sched:brain` and
   `sched:perception` reach 15 to 20 ms in single calls; 0.1 to 0.7 % of the ticks exceed 2 ms. The `A*` slice limit (150 expansions or 1 ms) does not
   hold under load or a GC step lands inside it. Next step: log the job kind of every over-budget tick and slice the
   long ones; check whether the spikes coincide with GC steps.
3. **`bots_aim@Tick`: up to 345 µs per tick and about 1 MB/s** when many bots fight. Per aim step it allocates the
   knowledge table, the `Lead` and `Step` option tables, a line-of-fire closure with its trace tables, an `Angle` for
   the view and two `Vector`s for the chest point. Reuse per-bot scratch tables and cache the head bone id.
4. **Client `HUDPaint` 0.25 to 0.30 ms per frame and 50 to 95 KB/s** (the design rule is no allocation in
   `HUDPaint`). `match_status` and `radar` are 65 to 75 µs each. Find the allocating element with the profiler's
   alloc ranking per element (wrap `PW.Call` for `hud:*`), then cache.
5. **Client DOM flags 0.22 ms per frame and 250 KB/s** in Domination. `PostDrawTranslucentRenderables` runs five
   times per frame (water reflection and refraction passes included), and the colour lookup per flag per pass
   (`team.GetColor`, which returns a copy) is the likely allocator. Cache the team colours; consider skipping
   non-main views.
6. **Client stat mods `Think`: 240 KB/s** (`GetWeapons` of the local player every frame). The server fix needs
   `WeaponEquip`, which is server only; a client equivalent (weapon count or `HUDWeaponPickedUp`) is needed.
7. **`bots_input@StartCommand` 19 to 29 µs per bot per tick, 140 to 260 KB/s**: the adapter's input rules are
   rebuilt per bot per tick, plus the facts and output tables. Cache the rules per weapon and adapter.
8. **`bots_nav@Think` 55 to 88 µs per tick** even without path requests (cost-layer baking every tick). Bake only
   when a layer changed.
9. **`PW.Match@Think` 54 to 68 µs per tick**: `MODE:Think` reads two settings through `mode:Setting` and builds the
   standings tables every tick. A once-per-0.1 s check would change when a match ends, so it is left for the modes
   lane.

## ARC9 (T-3.6 follow-up, 2026-11-07)

Same scenario (TDM, `gm_construct`, 9 bots and the host, 180 s of LIVE). In the ARC9 run every bot got an ARC9 AR or
SMG (MW2019 and Modern Warfare Classic packs) with one attachment; the HL2 run used the preset classes.

| Run | Server interval avg / p99 / max (ms) | Server Lua hooks avg / p99 / max (ms) | Client frame avg / p99 / max (ms) |
| --- | --- | --- | --- |
| ARC9 | 15.0 / 56.0 / 673 | 3.49 / 27.1 / 628 | 51.2 / 165 / 691 |
| HL2 | 15.0 / 25.3 / 107 | 2.39 / 5.9 / 87 | 17.5 / 33.5 / 121 |

- The long stalls are ARC9's first `Give` of a weapon class: 281 ms on average for the first copy of a class, 3.5 ms
  for the next one (micro-benchmark, 6 AR classes). `modules:loadout@PlayerLoadout` reached 622 ms. The adapter's
  `Apply` is 1.8 ms of it.
- The client frame is mostly engine rendering of the ARC9 world models: our client Lua is 2.7 ms of 51 ms;
  `ARC9_TranslucentDraw` 0.23 ms and `ARC9_TPIK` 0.19 ms per call are the largest Lua parts.
- Server-side ARC9 Lua: `ARC9.SetupMove` 58 µs per player tick, `ARC9_DoPhysBullets` up to 69 ms in one tick.
- Fixed in the integration: the loadout checks asked the adapter for the same slot and option lists for every class
  and option, and every answer copied the SWEP table and walked all ARC9 attachments. With the host's four classes in
  the bot pool, `PoolFor` took 84 to 114 ms (every bot death); with the memo it takes 19 to 21 ms, the same as with HL2
  classes.

ARC9 settings that reduce the cost (the precache pair is always set; the rest, except penetration, is the `deck`
performance profile below):

| ConVar | Realm | Value | Effect |
| --- | --- | --- | --- |
| `arc9_precache_wepmodels_onstartup`, `arc9_precache_attsmodels_onstartup` | server | 1 | moves the first-`Give` model loads to the map load; set by the gamemode (below) |
| `arc9_tpik_others` | client | 0 | no hand IK on other players (bots) |
| `arc9_lod_distance` | client | 0.3 to 0.5 | simpler world models at a distance |
| `arc9_cheapscopes`, `arc9_fx_rtvm` | client | 1, 0 | cheaper scopes, no render-target viewmodel |
| `arc9_muzzle_others`, `arc9_eject_fx` | client | 0 | fewer effects from other players' shots |
| `arc9_bullet_physics` | server | 0 | hitscan bullets instead of simulated ones (changes gameplay) |
| `arc9_ricochet`, `arc9_mod_penetration` | server | 0 | fewer traces per shot (changes gameplay) |

The integration sets the precache pair (`PW.Arc9.PrecacheConVars`). They are server ConVars (archived and replicated),
not client ones; ARC9 reads them once, about 1 s after its Lua loads on every map load, and then precaches the weapon
view models and the attachment models on the server. The integration sets them when its module loads and again on
`PW_WeaponsLoaded`; when ARC9 had not created them yet at that point, they take effect from the next map load (ARC9
archives them). They are not restored on `ShutDown`: a precache only moves load time to the map start.

## ARC9 performance profile (T-11.8, 2026-11-07)

`DESIGN.md` global rule 7 (optimisation first) and `design/04-weapons.md` d.7: the host setting `arc9.perf`,
`deck` by default, `off` restores the player's own ARC9 values. The ConVars, their realms and the crash-safe backup
are in `docs/api/adapter.md`, "ARC9 session ConVars".

| ConVar | Realm | `deck` value |
| --- | --- | --- |
| `arc9_tpik_others` | client | 0 |
| `arc9_lod_distance` | client | 0.4 |
| `arc9_cheapscopes` | client (unreplicated ConVar of each realm; the client's scope code reads it) | 1 |
| `arc9_fx_rtvm` | client | 0 |
| `arc9_muzzle_others` | client | 0 |
| `arc9_eject_fx` | client | 0 |
| `arc9_bullet_physics` | server (replicated) | 0 |
| `arc9_ricochet` | server (replicated) | 0 |
| `arc9_mod_penetration` | server (replicated) | not touched (stays on, measured below) |

### Penetration cost

Steam Deck, Proton, listen server, `gm_construct`, TDM, 9 bots and the idle host, the `deck` profile on (hitscan,
no ricochets). A dev-bridge timer gave every living bot an ARC9 AR or SMG (MW2019 and Modern Warfare Classic packs)
once a second whenever it held anything else (its probe line was filtered out of the log, so the share per moment
was not recorded); the bots fired about 13 to 17 bullets per second in total (`bots_perception@EntityFireBullets`
calls). Four 120 s profiles
in one match, alternating `arc9_mod_penetration` 1, 0, 1, 0 so that drift in the fight does not favour one side.

| Run | Penetration | Server Lua hooks avg / p95 / p99 / max (ms) | Server interval p99 / max (ms) | Client frame avg / p99 (ms) |
| --- | --- | --- | --- | --- |
| on 1 | 1 | 2.921 / 4.673 / 6.173 / 90.1 | 38.4 / 116.4 | 37.5 / 89.2 |
| off 1 | 0 | 2.955 / 4.746 / 6.435 / 48.8 | 37.5 / 73.4 | 38.8 / 81.8 |
| on 2 | 1 | 2.898 / 4.522 / 6.203 / 78.6 | 31.5 / 88.8 | 30.6 / 65.7 |
| off 2 | 0 | 2.868 / 4.636 / 6.341 / 38.6 | 36.4 / 222.1 | 35.0 / 75.0 |

- Average server Lua time: 2.910 ms with penetration, 2.912 ms without: no difference (threshold: 0.5 ms).
- p99: 6.17 and 6.20 ms with penetration, 6.44 and 6.34 ms without: not higher with penetration.
- The maxima of the "on" runs (90.1 and 78.6 ms) are `bots_loadouts@PostPlayerDeath` (84.7 and 73.7 ms in one call:
  the bot class pool on a bot death, hot spot 1 above), not the fire path. The server interval (which also covers
  engine work and Lua outside hooks, such as the weapon's bullet callback) shows no rise with penetration either.
- **Decision: penetration stays on in the `deck` profile.**

Side notes from the same runs (not penetration):

- ARC9's own `ARC9.SetupMove` costs about 37 ms per second on the server (60 µs per player tick, 10 players), the
  largest single server hook; the bot scheduler is about 53 ms per second.
- The host's client ran at 30.6 to 38.8 ms per frame with the `deck` profile. The ARC9 run above (before the profile)
  was 51.2 ms; the runs are not an A/B pair (other camera, other fights), so this is a hint, not a measurement of the
  profile. A profile A/B with a fixed camera is the manual check in the local manual checklist (not published) section 40 item 11.7.

## TFA performance profile (T-3.7, 2026-11-28)

`design/04-weapons.md` d.7 and `changes/done/tfa-integration.md` section 6: the host setting `tfa.perf`, `deck`
by default, `off` restores the player's own TFA values, through the shared helper `PW.WeaponConVars` (same apply,
restore and crash-safe backup as `arc9.perf`). The `deck` values are the must-cut table of the change record
(section 6.1); the levers below are measure-then-decide (section 6.2).

### TFA scenario

Steam Deck, Proton, listen server, `gm_construct`, TDM (score limit 1000, no time limit), `bots.fill 9` (8 bots and
the idle host in this run), `tfa.perf = deck` (checked in game: module loaded, lock and profile on). TFA Base 4.7.9.8
with a Call of Duty 4 style TFA pack (`iw3_*`), not the recommended `[TFA][AT]` packs (see `notes/33` section 13);
ARC9 and its packs stayed installed. A dev-bridge timer gave every living bot one of the pack's 12 AR or SMG classes
with `PW.WeaponAmmo.Give` and selected it once a second whenever it held anything else; its probe line every 10 s
counted 5 to 8 of 5 to 8 living bots holding a TFA gun. The bots fired about 28 bullets per second in total
(`bots_perception@EntityFireBullets` calls, first penetration run).

### TFA baseline (`tfa_base`, 120 s of LIVE)

| Series | avg | p50 | p95 | p99 | max |
| --- | --- | --- | --- | --- | --- |
| Server interval (ms) | 14.99 | 10.88 | 27.40 | 39.78 | 301.0 |
| Server Lua hooks (ms) | 5.05 | 4.50 | 7.31 | 11.69 | 268.5 |
| Client frame (ms, the profiler caps samples at 100) | 35.05 | 30.25 | 68.42 | 100.0 | 100.0 |

- TFA's own server hooks, per player tick (553 calls per second): `PlayerTickTFA@FinishMove` 110 µs (61 ms per
  second), `TFAFinishMove@FinishMove` 52 µs, `TFA_NPCDispositionSync@PlayerPostThink` 47 µs, `tfa_setupmove` 11 µs.
- `TFA_GetStat`: about 15 500 calls per second on the server; the integration's handler (`modules:tfa@TFA_GetStat`,
  one table lookup) costs 0.3 µs per call, 5.1 ms per second, the same as TFA's own handler (0.4 µs). On the client
  it is 0.4 µs per call, 0.7 ms per second.
- Client: `TFAMuzzleUpdate@PreDrawEffects` 124 µs per frame and `tfaweaponspredrawopaque` 23 µs are the largest TFA
  Lua parts; `TFASCREENS` did not appear (no RT scope in use).
- The largest server maximum is `bots_loadouts@PostPlayerDeath` (157 ms in one call: the bot class pool on a bot
  death, hot spot 1 of this report), not TFA.

Micro-benchmarks in the same match:

| Measure | Result |
| --- | --- |
| First `Give` of a class, 6 AR classes (first copy / second copy) | `iw3_ak47` 175.6 / 3.1 ms, `iw3_g3` 161.7 / 3.3 ms, `iw3_m14` 167.2 / 2.5 ms, `iw3_m16a4` 112.5 / 2.2 ms; `iw3_ak74u` 2.3 / 3.4 ms and `iw3_g36c` 3.2 / 2.7 ms were already loaded in this game session |
| `Apply` per call (`iw3_m4a1`, slot 1, 6 options, 50 calls) | 0.374 ms |

### TFA penetration (`sv_tfa_bullet_penetration`)

Four 120 s profiles in the same match, alternating 1, 0, 1, 0.

| Run | Penetration | Server Lua hooks avg / p95 / p99 / max (ms) | Server interval p99 / max (ms) | Client frame avg / p99 (ms) |
| --- | --- | --- | --- | --- |
| `tfa_pen_on_1` | 1 | 5.043 / 7.408 / 11.878 / 154.0 | 44.2 / 181.9 | 42.9 / 100 |
| `tfa_pen_off_1` | 0 | 4.892 / 7.151 / 11.304 / 140.4 | 36.5 / 151.8 | 30.6 / 100 |
| `tfa_pen_on_2` | 1 | 4.752 / 6.816 / 10.365 / 192.6 | 31.3 / 202.1 | 25.8 / 73.2 |
| `tfa_pen_off_2` | 0 | 4.709 / 6.928 / 10.068 / 81.3 | 30.6 / 107.0 | 25.1 / 71.3 |

- Average server Lua time: 4.898 ms with penetration, 4.801 ms without: 0.10 ms apart (threshold 0.5 ms).
- p99: the second "on" run (10.37 ms) is below the first "off" run (11.30 ms), so p99 is not higher in both "on"
  runs than in both "off" runs.
- Every run's maximum is `bots_loadouts@PostPlayerDeath` (142.7, 132.5, 180.9 and 75.7 ms), not the bullet path.
- **Decision: penetration stays on in the `deck` profile.** `sv_tfa_penetration_hardlimit` was therefore not
  measured (the change record measures it only when penetration fails the rule).

### TFA client levers

`cl_tfa_fx_impact_enabled` (custom impact effects), four 60 s runs alternating 1, 0, 1, 0, same match. The host was
idle where it spawned, not at a fixed position facing the fight (the section 9.3 protocol asks for one), so the
camera differed between runs.

| Run | Impact effects | Client frame avg / p95 / p99 (ms) | Client Lua hooks avg (ms) |
| --- | --- | --- | --- |
| `tfa_impact_on_1` | 1 | 26.20 / 44.70 / 84.42 | 1.880 |
| `tfa_impact_off_1` | 0 | 24.77 / 42.53 / 68.93 | 1.733 |
| `tfa_impact_on_2` | 1 | 20.51 / 31.37 / 48.71 | 1.494 |
| `tfa_impact_off_2` | 0 | 24.71 / 43.71 / 88.48 | 1.729 |

- Average: 23.36 ms with the effects, 24.74 ms without; p99 did not drop by 3 ms in both pairs.
- **Decision: `cl_tfa_fx_impact_enabled` is not cut** (the rule asks for 1 ms on the average or 3 ms on p99).

Not measured in this run:

- `cl_tfa_3dscope_quality 2`: no installed gun offers an RT sight (the registered RT sights `si_acog` and
  `si_rt_base` belong to the base and no `iw3_*` gun lists them), so there was nothing to aim. `deck` keeps 1.
- The `TFA_MakeShell` trim of other players' shells: not measured; `deck` keeps `cl_tfa_fx_ejectionlife 2`.
- Precache of TFA models: the first `Give` stalls 112 to 176 ms per class, above the 100 ms of the decision rule, so
  the lever qualifies; it is not implemented in this change because the gain of `util.PrecacheModel` on that stall
  was not measured (the second copy takes 2 to 3 ms, so most of the first-copy time is loading). Left for a follow-up
  with its own before/after micro-benchmark.

**Levers that joined `deck` after measurement: none.** The `deck` values stay those of the change record section 6.1.

## MW Base (T-3.8, 2026-11-28)

`design/04-weapons.md` d.7 and `changes/done/mwbase-integration.md` section 6: the host setting `mwbase.perf`,
`deck` by default, `off` restores the player's own MW Base values, through the shared helper `PW.WeaponConVars`; the
per-weapon cuts (reverb, ricochet, other players' shells) are set on every build from the `OnBuildCustomizedGun`
listener `PW.MwBase.Perf`. Penetration and bot tracers were the measure-then-decide levers (section 9.3).

### MW Base scenario

Steam Deck, Proton, listen server, `gm_construct`, TDM (score limit 1000, no time limit), `bots.fill 10` (9 bots and
the idle host), `mwbase.perf = deck`. MW Base with all eight MW2019 packs installed (`notes/29` section 10); ARC9, TFA
and their packs stayed installed. Each session started with `snap.sh` (deploy of this branch and a map reload without
the test run). A dev-bridge timer gave every living bot one of the 24 MW AR or SMG classes with `PW.WeaponAmmo.Give`
and selected it once a second whenever it held anything else; its probe line every 10 s counted 6 to 9 of 6 to 9
living bots holding an MW gun. For each A/B run the bots' MW weapons were stripped after the toggle, so every run
used weapons built (on the server and on the host's client) under the toggled values. The bots fired 10 to 20
bullets per second in total (`bots_perception@EntityFireBullets` calls).

The profiler times `hook.Add` callbacks only: MW Base's own per-weapon work (`SWEP:Think` with the reverb job, the
bullet callback with penetration and ricochet) is not a hook, so it shows only in the server interval, which on a
listen server follows the host's frames (its average is pinned at the 15 ms tick).

### MW Base baseline (`mw_base` and `hl2_base`, 180 s of LIVE)

| Run | Server interval avg / p99 / max (ms) | Server Lua hooks avg / p95 / p99 / max (ms) | Client frame avg / p99 / max (ms) |
| --- | --- | --- | --- |
| MW (`mw_base`) | 14.99 / 37.6 / 336 | 3.38 / 5.40 / 7.55 / 331 | 29.2 / 86.9 / 100 |
| HL2 classes (`hl2_base`) | 15.00 / 35.5 / 250 | 4.19 / 6.19 / 9.09 / 203 | 27.6 / 93.4 / 100 |

- The largest server maxima are the core's own spikes (`modules:match_rules@Tick` 324 ms once at the match start,
  `modules:loadout@PlayerLoadout` 312 ms, `bots_loadouts@PostPlayerDeath` 175 ms, hot spot 1 of this report), not
  MW Base.
- No MW Base hook appears in the server's top 25. On the client, MW Base's per-frame `mw_utilsFullUpdatePreRender`
  (`PreRender`, it walks every MW clientside model) costs 0.14 to 0.21 ms per frame, the only MW Base Lua above
  0.1 ms per frame; it cannot be cut without detouring MW Base (`notes/29` section 6).
- Net, per second to the one human client: `mgbase_viewmodelanim` 12 to 24 messages, 159 to 318 B;
  `mgbase_fire_tracer` 9 to 15 messages, 126 to 211 B (reliable); `mgbase_tpanim` 11 to 19 messages, 79 to 135 B.

Micro-benchmarks in the same match (`SysTime()` through the dev bridge):

| Measure | Result |
| --- | --- |
| First `Give` of a class, 6 AR classes (first copy / second copy) | `mg_akilo47` 19.8 / 3.8 ms, `mg_anovember94` 13.6 / 4.2 ms, `mg_asierra12` 11.4 / 3.3 ms, `mg_falima` 19.9 / 4.2 ms, `mg_falpha` 21.2 / 4.1 ms, `mg_galima` 16.1 / 3.9 ms |
| `Apply` on a bot's `mg_akilo47` from the default build (average of 5) | 1 attachment 4.9 ms, 3 attachments 13.4 ms, 5 attachments 22.4 ms |
| One `wep:BuildCustomizedGun()` on the server (average of 20) | 2.75 ms with 5 attachments, 3.44 ms without |
| Cold `GetOptionStats` of every option of one class (`mg_victor`, 65 options) | 36.7 ms (0.56 ms per option: a copy of the class table and the attachment's `Stats` per option, then memoized) |
| One full reverb cycle (36 hull traces of 32768 units from a player spawn, the loop of `mw_reverbimpl.lua`) | 0.78 ms average over 33 spawn points (0.022 ms per trace); MW Base runs one cycle per armed weapon about every 0.1 s plus four frames, on each realm whose `Think` runs it |

- The first `Give` stall (11 to 21 ms) is an order of magnitude below ARC9's (281 ms) and TFA's (112 to 176 ms), so
  a weapon precache gains little on the server.
- `Apply` costs one full build per attachment on the server (MW Base attaches one entity at a time), and every
  client repeats each build when the attachment entity arrives: a 5-attachment bot build is about 22 ms on the server
  at spawn. Fewer bot attachments (`changes/done/mwbase-integration.md` section 10 question 6) would cut it
  linearly; that belongs to the generated-loadout change.
- Reverb, estimated from the cycle cost: about 7 ms per second of server time per armed bot indoors (outdoors the
  loop ends early), so up to about 60 ms per second (0.9 ms per tick) with 9 armed bots; `deck` removes it on both
  realms. It does not appear in the hook numbers below because `SWEP:Think` is not a hook.

### MW Base penetration (`PerfWeaponCuts.deck.penetration`)

Four 120 s profiles in one match, alternating the cut on (no penetration), off, on, off.

| Run | Penetration cut | Server Lua hooks avg / p95 / p99 / max (ms) | Server interval p99 / max (ms) | Client frame avg / p99 (ms) |
| --- | --- | --- | --- | --- |
| `mw_penetration_on1` | on | 3.442 / 5.380 / 8.803 / 171.5 | 40.2 / 200.0 | 31.5 / 93.8 |
| `mw_penetration_off1` | off | 3.546 / 5.864 / 9.253 / 187.8 | 47.8 / 194.9 | 40.9 / 100 |
| `mw_penetration_on2` | on | 3.429 / 5.360 / 9.268 / 183.8 | 44.2 / 191.0 | 36.9 / 100 |
| `mw_penetration_off2` | off | 3.345 / 5.281 / 7.372 / 199.6 | 41.0 / 212.7 | 39.6 / 100 |

- Without the cut the average is 0.10 ms higher in the first pair and 0.08 ms lower in the second (threshold 0.5 ms
  in both pairs); p99 is 0.45 ms higher and 1.90 ms lower (threshold 1.0 ms in both pairs).
- **Decision: penetration is not cut; `deck` keeps `penetration = false`.**

### MW Base bot tracers (`PerfWeaponCuts.deck.bot_tracers`)

Four 120 s profiles in a second match, alternating the cut on (no tracers from bot-owned weapons), off, on, off.

| Run | Bot tracer cut | Server Lua hooks avg / p95 / p99 / max (ms) | Server interval p99 / max (ms) | Client frame avg / p99 (ms) |
| --- | --- | --- | --- | --- |
| `mw_bot_tracers_on1` | on | 3.383 / 5.298 / 8.765 / 257.5 | 40.7 / 327.1 | 31.7 / 100 |
| `mw_bot_tracers_off1` | off | 3.351 / 5.306 / 8.024 / 158.7 | 35.7 / 169.4 | 28.4 / 73.2 |
| `mw_bot_tracers_on2` | on | 3.447 / 5.490 / 8.993 / 150.6 | 44.3 / 195.4 | 32.0 / 100 |
| `mw_bot_tracers_off2` | off | 3.513 / 5.624 / 9.050 / 152.0 | 37.7 / 156.8 | 30.2 / 89.3 |

- Without the cut the average is 0.03 ms lower and 0.07 ms higher; p99 0.74 ms lower and 0.06 ms higher: below both
  thresholds in both pairs. The client frame was not better with the cut either.
- With the cut `mgbase_fire_tracer` disappears from the net table (131 to 175 B/s without it), so the cut works; it
  only saves bandwidth, which is not a Deck bottleneck on a listen server.
- **Decision: bot tracers are not cut; `deck` keeps `bot_tracers = false`.** The visual check of section 9.4 item 5
  is therefore not needed for the default.

### MW Base profile A/B (`deck` against `off`)

Four 120 s profiles in the second match, alternating `mwbase.perf` `deck`, `off`, `deck`, `off` (weapons rebuilt).

| Run | Profile | Server Lua hooks avg / p95 / p99 / max (ms) | Server interval p99 / max (ms) | Client frame avg / p99 (ms) |
| --- | --- | --- | --- | --- |
| `mw_profile_deck1` | deck | 3.394 / 5.419 / 8.414 / 89.0 | 35.5 / 105.7 | 29.4 / 86.4 |
| `mw_profile_off1` | off | 3.339 / 5.295 / 8.529 / 189.7 | 38.5 / 230.2 | 28.4 / 98.3 |
| `mw_profile_deck2` | deck | 3.526 / 5.633 / 13.051 / 182.5 | 41.0 / 191.8 | 33.4 / 100 |
| `mw_profile_off2` | off | 3.323 / 5.324 / 7.867 / 230.3 | 35.5 / 257.1 | 30.9 / 95.0 |

- The hook numbers and the host's frame do not separate the two profiles: what `deck` removes runs outside hooks
  (the reverb job in `SWEP:Think`, ricochet bullets in the bullet callback) or only in situations this idle-host
  scenario rarely shows (explosion debris, blur while aiming or reloading, other players' shells on screen, debug
  overlays). The reverb estimate above is the largest steady saving. A fixed-camera client A/B stays a manual
  check (section 9.4 item 6).

### MW Base attachment precache (`mgbase_precacheatts`)

Two map reloads of `gm_construct` through `snap.sh` (deploy without changes, map reload without the test run, wait
until the host's client has loaded), the first with the host's value 0, the second with 1; the host's value 0 was
restored afterwards (log line `mwprecache restored 0`).

| `mgbase_precacheatts` | Map reload until the host's client loaded | Precache lines in the console |
| --- | --- | --- |
| 0 | 111 s | 50, all "precache unknown particle system" (pack particles not shipped) |
| 1 | 193 s | the same 50; no model precache warning |

- Precaching every attachment model of the eight packs adds about 80 s to every map load on the Deck, while the
  first `Give` it would shorten costs 11 to 21 ms on the server. **Recommendation for section 10 question 3: do not
  set it** (the change record leaves it unset; no change).

**Levers that joined `deck` after measurement: none.** The `deck` values stay those of the change record sections
6.2 and 6.3.

## Infection cover-search opt-out (2026-11-10)

The generic `PW_CanSearchBotCover` veto changes search admission only; Infection returns false only for
infected. Goals, paths, intents, behavior eligibility and FIFO/A* scheduling are unchanged.
This is a bounded diagnostic, **not evidence of a causal pursuit-speed improvement**.

### Method and retained control

- Steam Deck, Proton, `gm_construct`, one human survivor and 1/2/5/10 infected bots. Initial world-death
  conversions and fixed navmesh-projected placement are fixture setup, before capture. Both arms have identical
  measured starting positions. Measured actors receive no forced contact, target, goal, behavior, aim, input,
  difficulty or teleport; human inputs are untouched. Capture stops at round completion or 20 seconds.
- Sight-only control: `5e12641`, whose production addon code is identical to `9896b49` (on `05df8c1`).
  Candidate: `ee9b4ea`. No unresolved tracking implementation is included. Passive dev instrumentation was
  committed before deployment (`de22b90`, `77e151a`, corrected at `090df21` and retained in the control).
- FIFO source classification and enqueue/dequeue timing are sampled without wrappers or extra traces.
  Completed observed jobs reconcile exactly with scheduler `jobsRun` deltas in all six accepted captures.
  Counts are **callbacks**, not proof each callback performed a search. FIFO waits are frame-sampled estimates,
  not exact enqueue timestamps; low job counts make percentile comparisons particularly weak.
- Zero movement is summed **bot-seconds**, from alive initial infected only: neutral movement commands in
  `SetupMove`, and horizontal physical speed at most 1 unit/s, respectively. Path cancellations are navigation
  service counter deltas. Native melee is the first observed positive native-fist enemy hit, not a range proxy.
  Native-hit `CurTime` timestamps are consistently 0.045 s beyond the last Think-domain elapsed timestamp;
  retain that hook-domain timing limitation. Other bots' time-to-hit is censored at round completion.
- An earlier four-count control (`sight_only`) is retained but discarded for comparison: a post-placement pause
  allowed bots to move before capture. The corrected captures start at the placement boundary. Personalities,
  existing memory, phase offsets and random decisions are not paired, and there is one accepted capture per cell.

### Accepted observations

`A` is sight-only; `B` adds the opt-out. Durations are Think-domain simulation seconds. FIFO statistics cover
all completed jobs; the one-job B sample at N=1 is not a latency distribution.

| Infected / arm | Duration (s) | Cover / path callbacks | FIFO mean / p95 / max (ms) | Zero command / velocity (bot-s) | Path cancels | First native hit (s) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 / A | 9.030 | 14 / 1 | 14.700 / 16.940 / 29.387 | 0 / 0.015 | 0 | 9.075 |
| 1 / B | 8.235 | 0 / 1 | 16.533 / 16.533 / 16.533 | 0 / 0.030 | 0 | 8.280 |
| 2 / A | 8.010 | 33 / 4 | 16.870 / 17.483 / 32.717 | 0.135 / 0.030 | 0 | 8.055 |
| 2 / B | 7.935 | 0 / 3 | 17.008 / 16.822 / 17.532 | 0.045 / 0.015 | 0 | 7.980 |
| 5 / A | 7.830 | 82 / 56 | 30.213 / 65.767 / 82.734 | 2.580 / 0.030 | 2 | 7.875 |
| 10 / A | 7.710 | 95 / 170 | 29.274 / 66.275 / 84.116 | 8.445 / 0.330 | 2 | 7.755 |

B at N=2 required one retry because the human was selected as initial infected. At N=5 both permitted
attempts selected the human, so the fixture rejected them **before measurement**. The matrix stopped at
the two-attempt boundary: **B at N=5 is unavailable; B at N=10 was not attempted**. No seed, role or behavior
was forced to bypass that stop. The earlier discarded N=1 control also needed one seed-selection retry.

The accepted small-count runs show zero infected cover callbacks with the veto, versus 14 and 33 without it.
They do not establish lower FIFO wait, less immobility or faster pursuit: the samples are small, durations and
behavior histories differ, and the requested large-count A/B cells remain incomplete. No trace-time, CPU-time,
framerate or gameplay-acceptance benefit is claimed. The remaining matrix is an incomplete verification item,
not a passed checkpoint.

### Regression evidence

The tests-first full installed-game run was RED **1912/4/0** (passed/failed/skipped): exactly the new
opt-out, execution, lifecycle and Infection-provider assertions failed. The first implementation run was
**1915/1/0**: its only failure was the new equipment-count fixture using a callable-table stub where the
runtime intentionally requires `isfunction`. The corrected fixture proves that a stale lethal count is
refreshed to its real zero inventory; no production guard or inherited assertion was weakened.

The completed unfiltered `gm_construct` regression passed **1916/0/0**, 187 groups, **191.431 seconds**;
`make check` also passed. Generic enqueue/execution veto, absent/nil/true fallback, non-cover fact refresh,
conversion/reset token ownership and failure isolation are covered by `bots_cover_policy.lua`; the
Infection-only provider is covered by `infection_rush_policy.lua`. Existing tactics-reset, scheduler and
actual A* slicing/cancellation/FIFO assertions remain intact. Temporary explicit-only capture probes are
removed after measurement; their committed history and the sight-only control retain reproducibility.

## Deck frame spikes while shooting with bots (2026-11-29)

[Change record](../changes/done/deck-perf-frame-drops.md). Maintainer report: strong frame drops and freezes
while shooting in a match with bots; bad with ARC9 in hand, smaller with MW Base, fine with HL2 weapons.

### Spike scene and method

- Steam Deck, Proton, listen server, `gm_construct`, TDM (score limit 1000, no time limit), `bots.fill 12`: 10 bots
  and the host. Packs installed: ARC9 (FA:S 2 `arc9_fas_*`, CS:GO `arc9_go_*`), MW Base (MW2019 packs), TFA
  (`iw3_*`).
- Dev scene `PWDev.Scene.Start` (`addons/privatewar-dev/lua/autorun/server/pw_perfscene.lua`): the host is invulnerable,
  holds one weapon with its ammo refilled, fires in bursts through its own console (2 s `+attack`, 0.7 s pause, so
  the client predicts its own shots and draws their effects) and turns to the nearest visible enemy 10 times a
  second; once a second every living bot that holds something else gets one of the listed classes. Classes:
  HL2 `weapon_smg1`/`weapon_ar2`; ARC9 host `arc9_go_m4a4`, ARC9 bots `arc9_go_ak47`, `arc9_go_m4a4`, `arc9_go_mp7`,
  `arc9_fas_ak47`, `arc9_fas_m4a1`, `arc9_fas_mp5`; MW host `mg_mike4`, MW bots `mg_akilo47`, `mg_mike4`, `mg_mpapa7`,
  `mg_falpha`, `mg_galima`, `mg_victor`. "Natural" runs leave the bots their generated loadouts (a mix of ARC9, MW
  Base, TFA and HL2).
- Frame sampler `pw_dev_frames` (`addons/privatewar-dev/lua/autorun/pw_frames.lua`): one `Think` hook per realm, the
  interval between frames (`SysTime`), p99, p99.9 and the count of frames over 33, 50, 100 and 200 ms, and for every
  frame over 50 ms what happened since the previous frame (entities created by kind, a ragdoll, a weapon, `util.Effect`
  names, a shrinking Lua heap). It wraps nothing else, so it does not change what it measures. On a listen server the
  server realm's interval follows the host's frames.
- Attribution: `pw_dev_profile` (hooks), the weapon method probe `pw_dev_swepprobe` / `pw_dev_swepprobe_cl`
  (`addons/privatewar-dev/lua/autorun/pw_swep_probe.lua`: `Think`, `PrimaryAttack`, `DrawWorldModel` and other methods
  the engine calls directly, per base and owner) and micro-benchmarks through the dev bridge.
- Runs are 60 s (matrix) or 30 s (A/B pairs) of LIVE after a 15 s or 10 s warm-up. Run-to-run noise is large: two
  identical 30 s ARC9 runs differed by up to 20 ms in the average client frame, so a lever counts only when it wins
  in every pair.

### Root cause 1: every bot death stalled the frame (fixed)

Every frame in which a player ragdoll was created (a death) was a server spike: 24 of 24 in the HL2 scene. The
profiler put `bots_loadouts@PostPlayerDeath` at 71 ms per call on average, 189 ms at most (0.5 deaths per second).
The bot class pool harvests the host's classes on every death (`PW.Loadout.ClassState`), which read about 2000
settings per call (1984 counted). `PW.Setting` outside the match snapshot compared the cached settings index with the
mode and module lists, and `GetList` sorts the registry on every call: 23 us per lookup with 65 modules.

Fix: registries count their Base resolutions (`registry._Revision`) and the settings index is reused without reading
the lists while both registries and revisions are the same (`sh_registry.lua`, `sh_settings_store.lua`; tests
`perf_deck_spikes.lua`).

| Measure (in game) | Before | After |
| --- | --- | --- |
| `PW.Setting` of a server setting | 22.8 us | 1.09 us |
| `PW.BotLoadouts.Harvest` (host's classes, every death) | 54.7 ms | 5.7 ms |
| `PW.BotLoadouts.PoolFor` (every death) | 52.3 ms | 9.8 ms |

HL2 host and HL2 bots, 60 s (before: `hh`; after: `hh2`, `hh3`):

| Run | Client avg / p99 / p99.9 (ms) | Client frames > 50 / > 100 ms | Server frames > 50 / > 100 ms | Death frames that spiked (server) |
| --- | --- | --- | --- | --- |
| before | 18.7 / 74.6 / 199.5 | 57 / 16 | 34 / 14 | 24 of 24 |
| after (`hh2`) | 18.9 / 47.0 / 129.1 | 29 / 4 | 12 / 2 | 5 of 24 |
| after (`hh3`) | 18.5 / 52.6 / 152.8 | 34 / 6 | 15 / 3 | not recorded |

Natural loadouts, HL2 in the host's hands, 60 s:

| Run | `arc9.perf` | Client avg / p99 / p99.9 (ms) | Client frames > 50 / > 100 / > 200 ms |
| --- | --- | --- | --- |
| before the fix (`hl2_off_a`) | off | 41.5 / 172.1 / 298.2 | 275 / 60 / 10 |
| after (`nat_off`) | off | 39.4 / 134.8 / 214.0 | 332 / 43 / 3 |
| after (`nat_deck`) | deck | 32.1 / 97.8 / 173.2 | 173 / 18 / 0 |

The bots' weapon mix differs between natural runs, so this table is a hint, not an A/B. The Deck's host setting
`arc9.perf` was `off` when this session started (the default is `deck`); the natural pair above shows what that
costs.

### Root cause 2: ARC9 weapons are expensive every frame (not fixed; measured)

After the fix, 60 s per run, profiles `deck` unless named:

| Host / bots | Client avg / p99 / p99.9 (ms) | Client frames > 50 / > 100 / > 200 ms | Server frames > 50 ms |
| --- | --- | --- | --- |
| HL2 / HL2 (`hh3`) | 18.5 / 52.6 / 152.8 | 34 / 6 / 0 | 15 |
| HL2 / ARC9, first minute of the classes (`cold_ha`) | 44.2 / 125.7 / 228.3 | 332 / 32 / 3 | 17 |
| HL2 / ARC9 (`ha_deck`) | 41.2 / 134.9 / 211.9 | 310 / 40 / 3 | 27 |
| HL2 / ARC9, `arc9.perf off` (`ha_off`) | 45.4 / 174.3 / 227.9 | 377 / 61 / 8 | 46 |
| ARC9 / HL2, `off` (`ah_off`) | 33.8 / 94.4 / 190.8 | 188 / 15 / 1 | 35 |
| ARC9 / HL2 (`ah_deck`) | 36.4 / 95.2 / 137.5 | 225 / 12 / 0 | 38 |
| ARC9 / ARC9 (`aa_deck`) | 79.4 / 248.9 / 357.6 | 575 / 170 / 21 | 116 |
| ARC9 / ARC9, `off` (`aa_off`) | 94.9 / 272.1 / 335.7 | 540 / 200 / 37 | 175 |
| HL2 / MW, first minute (`cold_hm`) | 28.9 / 74.3 / 135.7 | 106 / 7 / 0 | 18 |
| HL2 / MW (`hm_deck`) | 28.1 / 70.3 / 139.7 | 73 / 7 / 0 | 18 |
| MW / HL2 (`mh_deck`) | 22.5 / 45.5 / 90.2 | 17 / 0 / 0 | 3 |
| MW / MW (`mm_deck`) | 41.2 / 107.6 / 202.3 | 259 / 19 / 2 | 30 |
| MW / MW, `mwbase.perf off` (`mm_off`) | 40.0 / 106.0 / 168.9 | 192 / 20 / 0 | 18 |

- ARC9 in the host's hands adds about 16 ms to the average frame, ARC9 in the bots' hands about 23 to 27 ms, both
  together 60 to 76 ms (10 to 12 fps). The long frames are not isolated spikes: the whole distribution moves (p50 66 to
  80 ms with ARC9 on both sides). MW Base costs much less: 4 ms in the host's hands, 10 ms in the bots' hands.
- The first minute of new ARC9 or MW classes is only slightly worse than the following minutes (44.2 against 41.2 ms,
  28.9 against 28.1 ms): first-use loading is not what the player sees here (the gamemode already sets the ARC9 model precache, see "ARC9" above).
- Lua the hook profiler does not see (weapon methods, `aa` scene, per second): on the server the bots' ARC9 `Think`
  76 ms (155 to 183 us per call), the host's `PrimaryAttack` 30 to 42 ms (3.6 to 5.0 ms per shot, up to 84 ms), the
  bots' `PrimaryAttack` 21 to 30 ms; on the client the host's `PrimaryAttack` 40 ms (4.8 ms per shot, prediction),
  `GetViewModelPosition` 12 to 14 ms, `Think` 10 to 11 ms, the other players' `DrawWorldModel` 11 ms. The hooks add
  about 5 ms per frame on the client (`ARC9_StartCommand` 120 us per command, `ARC9_TranslucentDraw` 276 us per
  call).
- Lua allocation: server 11.1 MB/s with ARC9 against 8.3 MB/s with HL2 (the gamemode's bots allocate most of the
  8.3), client 11.3 MB/s against 2.9 MB/s. A full collection takes 114 ms (client) and 124 ms (server) for about
  60 MB live; few spike frames had a shrinking heap (3 to 7 of 29 to 57), so the garbage collector is not the main
  cause.
- The rest of the frame is engine work that Lua cannot see (rendering, networking of ARC9's many weapon network
  variables, server simulation inside the host's frame; on a listen server a long frame makes the next frame
  simulate more server ticks).

### Levers measured and not added to `deck`

A/B in the scenes above, alternating, 30 s per run (none won in every pair, so none joins `deck`):

| Lever | Scene | Runs (client avg ms / frames > 50 ms) | Result |
| --- | --- | --- | --- |
| `arc9_mod_penetration 0` | ARC9 / ARC9 | off 80.3/281, on 100.0/238, off 84.1/274, on 83.3/282; host `PrimaryAttack` 3.6 and 5.0 ms per shot without, 4.0 and 4.5 ms with | no effect |
| other players' weapons not drawn (dev `SetNoDraw`) | ARC9 / ARC9 | base 95.0/332, hidden 106.0/318, base 110.3/249, hidden 95.8/290, base 107.4/281 | no effect: drawing the bots' ARC9 models is not the cost |
| bots' sounds dropped on the server (dev hook) | ARC9 / ARC9 | muted 96.2/298, base 83.5/308, muted 95.3/297, base 102.4/272 | no effect |
| `r_shadows 0` | ARC9 / ARC9 | 98.3/283 against 64.8/304 with shadows | no effect |
| `r_drawparticles 0` | ARC9 / ARC9 | 81.1/296 against 71.2/304 | no effect |
| `arc9_muzzle_light 0` (own shots) | ARC9 / HL2 | on 42.0/176, off 38.1/136, on 42.5/175, off 37.7/140, on 38.2/132 | 3 to 5 ms and 35 to 40 fewer long frames per pair, inside the spread of identical runs (38.2/132 with the light on); p99 and p99.9 not better: not added |
| `arc9_fx_adsblur_new 0` (aiming down sights) | ARC9 / HL2, `+attack2` | on 40.2/142, off 44.2/164, on 48.4/223, off 40.3/150, on 34.4/98 | no effect |

**Levers that joined `deck` after measurement: none.** `design/04-weapons.md` d.7 is unchanged. At the time, the
remaining levers needed a maintainer decision: fewer ARC9 weapons in the bots' hands (see the later
[bot-only simplified weapons](../changes/in-progress/potato-bot-weapons.md) follow-up; the bots' ARC9 weapons cost 23 to
27 ms per frame, about 76 ms per second of server `Think` alone) and the host setting `arc9.perf` back to `deck`.

### Other spikes left

- Respawns: frames in which a bot gets a weapon with an MW Base viewmodel and attachments (`mg_viewmodel`,
  `mg_attachment`) spiked in 4 of 7 frames after the fix (up to 295 ms before it); the server's
  `modules:loadout@PlayerLoadout` is 11.5 ms on average and 36 ms at most per spawn. MW Base builds the gun once per
  attachment on the server and again on the client (see "MW Base" above).
- Deaths after the fix: 5 of 24 death frames still spiked (the 9.8 ms pool plus the ragdoll and death effects).

## Manual checks

For the local manual checklist (not published) (owned by the docs lane):

1. Play 10 minutes of TDM on the Deck with `bots.fill 12` (10 bots and the host; the manager keeps one slot free) and
   kill bots often: no hitch when a bot dies, no hitch at the start of the match.
2. Same in Domination: the flags draw smoothly, the frame rate holds while capturing.
3. Perks that change stat mods (for example Sleight of Hand): pick up a weapon from the ground and reload it; the
   modifier applies to the picked-up weapon at once.
4. Change `bots.difficulty` in the lobby between matches: the bots' aim follows the new tier in the next match.
5. Profiler: `scripts/deck/cmd.sh "pw_dev_profile start t1"`, play, `scripts/deck/cmd.sh "pw_dev_profile stop"`,
   then `scripts/deck/logs.sh --once | grep "profile t1"` shows the server and client reports.
