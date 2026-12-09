# Party modes addon: Gun Game, One in the Chamber, Sticks and Stones, Juggernaut, Infection

Status: `planned`  
Recorded: 2026-12-10

Approval (2026-12-10): the maintainer approved every design change proposed in this record and the recommended
default of every open question. This approves implementation; push, PR, merge to `main` and publication still need
separate approval.

Tracking, not authorization: each mode needs its own research note and design approval before implementation.
Paths without a prefix are relative to the new addon's `lua/privatewar/`.

## 1. User request

- [ ] Recorded (translated, 2026-12-09): a separate addon with a set of fun modes from Call of Duty: Gun Game, move
  Infection there, One in the Chamber, and other fun modes.

## 2. Maintainer decisions (2026-12-09)

1. First wave: **Gun Game, One in the Chamber, Sticks and Stones, Juggernaut**, plus **moving Infection** into the
   addon.
2. Deep design per mode is done by subagents after planning: one research note per mode in `notes/`, then a design
   record or section with rules, settings, bot behaviour and the adapter APIs needed.
3. Mode names: "One in the Chamber" and "Sticks and Stones" are Call of Duty feature names; `notes/16` §"identity"
   says we do not take a specific game's feature names. Working titles stay until the design step; final names are
   an open question for the maintainer (section 7).

## 3. Addon

- [ ] New addon `addons/privatewar-party/` (`"type": "servercontent"`, tags `fun`), layout per
  `docs/guide/extending/content-pack.md`.
- [ ] Move `addons/privatewar-infection/` content into it (`modes/pw_infection.lua`, `modules/pw_infection_rules/`,
  `hud/pw_infection_status.lua`, bot behaviours, `weapon_adapters/pw_infection_fists.lua`, types, tests). Infection is
  not published on the Workshop (`docs/packaging.md` lists no item), so no subscription breaks. Keep entity ids
  (`pw_infection`, ConVars) unchanged so host settings survive.
- [ ] Update `docs/playlists.md` (Infected requires `privatewar-party`), `scripts/package/build.sh` and
  `scripts/deck/deploy.sh` addon lists, `docs/packaging.md`, `AGENTS.md`/`CLAUDE.md` addon list mention.

## 4. Modes (first wave, design inputs for the research notes)

| Mode | Core rules (working) | Engine/API needs | Bot needs |
| --- | --- | --- | --- |
| Gun Game | Weapon ladder; a kill advances, a melee kill on you demotes one step; first to finish the ladder wins | Ladder built deterministically from installed bases by PW category (pistol → SMG → AR → SG → LMG → sniper → … → knife), per-life forced loadout (`PW_PlayerLoadout`-style override), no class picker | Weapon-agnostic combat already exists; knife finisher behaviour |
| One in the Chamber | Pistol with 1 round, a kill gives +1 round, melee always available, 3 lives, last alive wins | Adapter call to set magazine/reserve exactly (check `docs/api/adapter.md`; add `SetClipAmmo` if missing), lives and elimination (reuse round/elimination parts of Infection or SnD) | Ammo-aware engagement: melee when empty |
| Sticks and Stones | Crossbow (HL2 `weapon_crossbow`), a throwable or ballistic-knife substitute, melee; a melee or special kill resets the victim's score ("bankrupt") | Score reset event in the score module, custom challenge events | Prefer melee chase on weakened targets |
| Juggernaut | One juggernaut (high HP via `player_overrides`, slow, heavy weapon); whoever kills the juggernaut becomes the next; score while juggernaut | `player_overrides` health/speed (exists), forced loadout, marker on HUD and radar | Hunt behaviour for everyone vs the juggernaut, juggernaut push behaviour |

## 5. Steps

- [ ] P0: create the addon and move Infection; all Infection tests pass from the new location.
- [ ] P1 per mode: research note `notes/NN-<mode>-research.md` (genre references, rules, settings, bots, APIs).
- [ ] P2 per mode: design approval (new decisions in `design/02-modes.md` or an addon design section).
- [ ] P3 per mode: TDD implementation, bot behaviours, HUD part, playlist entry.

## 6. Mandatory test cases (per mode, refined in P2)

- [ ] Moved Infection: the existing Infection suite passes unchanged from `addons/privatewar-party/lua/tests/`.
- [ ] Gun Game ladder is identical for identical installed content; a melee kill demotes, never below step 1.
- [ ] One in the Chamber: magazine is exactly 1 at spawn, +1 per kill, lives decrement and elimination ends the match.
- [ ] Sticks and Stones: the bankrupt kill sets the victim's score to 0 and notifies.
- [ ] Juggernaut: exactly one juggernaut; the killer becomes the next; overrides released on transfer.
- [ ] Each mode runs a smoke match with bots without Lua errors.

## 7. Open questions

1. Final names for One in the Chamber and Sticks and Stones (proposed alternatives: "Last Round", "Bolts and Blades").
2. Addon name: `privatewar-party` (proposed) or another.
3. Gun Game ladder length and demotion rule settings defaults.

## 8. Gates

`make check`, `make test`; human playtest per mode with bots on the Deck.

## Related

- `notes/23-infection-mode-research.md`, `docs/infection-contract-draft.md`.
- [Lambda bot behaviour research](lambda-bot-behaviour-research.md): bot aggression relevant to these modes.
