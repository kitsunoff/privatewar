# Stims into the `privatewar-stims` addon

Status: `in-progress`

Recorded: 2026-11-30

Updated 2026-12-25: the move merged in `47e56fe` and the original title was restored in `f9be16e`.
All 49 stim cases passed on the branch. A clean full-suite rerun remains unconfirmed (section 5).

## 1. User request

- Request (2026-11-30, translated from the maintainer's message): move the stim-shot equipment from core into the
  stims addon. After the change the core gamemode addon contains no stim code; installing `privatewar-stims` adds
  the three stims and, when Arctic's Combat Stims is installed, their optional animations.
- The user explicitly approved the relocation. It is recorded as a dated revision in `design/05-loadout.md`
  decision 11, `design/07-bots.md` decision 13 and `design/09-hud.md` decision 2. No other decision changes:
  behaviour, numbers, item ids, settings ids (`stims.*`), ConVars, the `pw_stim_used` message, the NW2 keys and the
  HUD placement stay identical.

## 2. Scope

Moved with `git mv` from `addons/privatewar/lua/privatewar/` to the same path under
`addons/privatewar-stims/lua/privatewar/`, so GMod's merged `lua/` tree resolves them as before:

| Path under `lua/privatewar/` | Content |
| --- | --- |
| `equipment/stim_heal.lua`, `equipment/stim_speed.lua`, `equipment/stim_armor.lua` | The three items |
| `modules/stims/shared.lua`, `init.lua`, `cl_init.lua` | Settings, helpers, owner notification |
| `hud/stims.lua` | Active-effect HUD element |
| `bot_behaviors/use_stim.lua` | Heal-stim bot behaviour |
| `types/stims.lua` | LuaLS declarations (also `PW.StimsArcticLib`) |

The stim-specific bot rank rule `_StimWanted` moved from `PW.BotTactics` (`modules/bots_tactics/shared.lua`,
`types/bots_tactics.lua`) to `PW.Stims` in `modules/stims/shared.lua`; `use_stim` calls it there. The generic
`PW.BotTactics` pieces (`FactsOf`, `Visible`, `HealthFrac`, `UseEquipment`, the `tacticalItem` fact) stay in core.
`addons/privatewar-stims/addon.json` keeps its original title "Private War: Arctic's Combat Stims integration"
(a short-lived retitle was reverted on the maintainer's request on 2026-12-02); its type (`tool`), tags and `ignore`
list are unchanged.

Out of scope: the Steam Workshop page of item `3848143540` (title and description still describe only the Arctic
integration; the maintainer updates them manually), `docs/guide/*` and other `docs/api/*` pages.

## 3. Facts checked

- Loader: `core/sh_loader.lua` lists every kind folder with `file.Find("privatewar/<folder>/*", "LUA")`, which
  merges all mounted addons. Equipment is an ordinary kind (`kinds/equipment.lua`, folder `equipment`), loaded by
  the same path as Infection's `bot_behaviors/`, `hud/`, `modes/` and `modules/`.
- `types/*.lua` are `---@meta` files: LuaLS reads them (the `.luarc.json` workspace covers all of `addons/`);
  at runtime they are only shipped files, which the Infection suites use as an "addon mounted" probe.
- No core file references the stim ids, `PW.Stims`, the `stims` module, `use_stim` or the `pw_stim_*` NW2 keys after
  the move. The default loadout and the class presets already used `flash`. A case-insensitive search for `stim`
  in `addons/privatewar/lua/privatewar` and `addons/privatewar/gamemodes` finds only `SysTime`, `adsTime`,
  `estimate` and a local variable `stim` (a perception stimulus) in `modules/bots_perception/init.lua`.
- Packaging (`scripts/package/`), its self-test and `scripts/deck/deploy.sh` handle every `addons/<name>/` folder
  generically; nothing asserts the content or the type of `privatewar-stims`. `scripts/export/` has no stim entry.

## 4. Tests

- New case in `stims.lua`: "Stims addon: items, module, HUD element and bot behaviour register from
  privatewar-stims, not core". It checks that every moved Lua path exists on the `LUA` path but not under the
  deployed core folder `addons/privatewar/` (`GAME` path), that the items, module, HUD element and bot behaviour are
  registered, and that `_StimWanted` is on `PW.Stims`, not on `PW.BotTactics`.
- The stim suites stay in `addons/privatewar/lua/tests/privatewar/`. Following the Infection precedent, each case
  that needs the addon has `skip = absent` (probe `privatewar/modules/stims/shared.lua`), with one log line per
  suite. The generic weapon-less equipment input cases of `stims_equipment.lua` (key action, client use, wire
  message, refusal) still run without the addon. `stims_bots.lua` reads the rank rule from `PW.Stims`.
- Every T-11.20 test name is unchanged.

## 5. Verification

Branch verification on 2026-11-30 at `bd14a02`:

- `set -o pipefail; nix develop --command make check`: exit 0 (`[lint] ok`, `[types] ok`, `[markdown] ok`,
  `[rules] ok (686 files)`, `[agent-guides] ok`, gate, package, publish and export self-tests ok; the package
  self-test stages `privatewar-stims` with its `addon.json`, Lua and licence files and without `lua/tests`).
- `set -o pipefail; nix develop --command env PW_TEST_TIMEOUT=480 make test` on the Steam Deck: the first attempt
  ended with exit 124 because the running game had stopped processing commands (console log unchanged for about
  28 minutes, bridge command not consumed). After `scripts/deck/run.sh --restart` the retry reported
  `passed=2697 failed=1 skipped=1` (2699 tests in 268 groups).
  - All 49 stim cases ran and passed, none skipped: pure rules 11 (including the new addon-origin case), item
    effects 15, equipment input 11, HUD 3, bots 3, Arctic integration 6 (the Arctic session case ran because
    Arctic's addon is installed on the Deck).
  - The one skip is the TFA case "Apply with a conflicting build returns what stuck" (no installed TFA pack has
    a conflicting option), unrelated to this change.
  - The one failure is "Setting: bots.tickbudget is a server float, default 2" (`bots_scheduler.lua`). It reads
    the live server setting; the Deck's archived ConVar `pw_bots_tickbudget` is `2.48` (`cfg/server.vdf`), set
    outside this branch, which touches neither the `bots` module nor that test. It is an environment state, not
    a regression of this change; it needs the maintainer (reset the ConVar to 2) and was left as is.
- RED for the new addon-origin case was not observed: the two attempts on the test-only commit `d2e069d` failed
  on the environment (an SSH connection reset during deploy or polling), and the Deck was then in use by another
  run. The case is expected to fail on `d2e069d` because the deployed core folder still held the stim files.
