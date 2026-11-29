# Stims into the `privatewar-stims` addon

Status: `in-progress`

Recorded: 2026-11-30

Branch `refactor/stims-into-addon` from `origin/main` at `9f5b56b`. Push, PR and merge need separate approval.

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
`addons/privatewar-stims/addon.json` is retitled "Private War: Stims (heal, speed, armor)"; its type (`tool`), tags
and `ignore` list are unchanged.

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

Evidence is added below as it is produced.
