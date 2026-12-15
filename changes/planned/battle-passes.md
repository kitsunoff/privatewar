# Battle passes delivered by content packs

Status: `planned`  
Recorded: 2026-12-10

Approval (2026-12-10): the maintainer approved every design change proposed in this record and the recommended
default of every open question. This approves implementation; push, PR, merge to `main` and publication still need
separate approval.

This record is tracking, not authorization: the design changes in section 2 need the maintainer's approval before
implementation. Paths without a prefix are relative to `addons/privatewar/lua/privatewar/`. Line references were
taken at `c0c9502` (`origin/main`); re-check them before editing.

## 1. User request

- [ ] Recorded (translated, 2026-12-09): design a battle pass system. Passes live in a separate hub tab and are
  delivered by content packs; reuse the weekly challenge machinery for them.

## 2. Maintainer decisions (2026-12-09)

1. **Placement:** a separate hub tab PASSES (not a PROGRESS sub-screen).
2. **Several passes** can be installed at once, one per content pack or more. A pass **never expires**; it lives as
   long as its pack is installed.
3. **Two progress sources:** match XP and pass challenges.
4. **Active pass:** match XP goes to one active pass chosen by the player (default: the first unfinished owned
   pass); when it is complete, XP flows to the next unfinished owned pass. Pass challenges always advance their own
   pass, active or not. (Recommended by the agent and not objected to; confirm at approval.)
5. **Pass challenges:** each pass has its own challenge pool; **4 challenges per week** are selected from it like the
   weekly challenges (Monday 00:00 UTC, deterministic). Unfinished pass challenges rotate out with their week.
6. **New kind `passes/`.**
7. **Passes are bought** with in-game currency (CR) as a whole (no free/premium split). A pass gains no progress
   before it is bought, and only an owned pass can be active. With the economy module off, every pass is free.
8. **Rested XP** counts towards the pass (the agent's recommendation; the maintainer did not object).
9. **Tier count is set by the pass** (`PASS.Tiers`), not fixed at 100. The pilot pass has 20 to 30 tiers
   (agent's recommendation; confirm at approval).

## 3. Design changes requiring approval

- [ ] **D-BP1, `design/06-progression.md` d.6, the "After MVP" bullet:**

```diff
-   - After MVP, as separate modules: battle pass (100 reward tiers per season; season derived from the date, no backend), supply drops (random rewards for currency).
+   - After MVP, as separate modules: supply drops (random rewards for currency). Battle passes: d.11.
```

- [ ] **D-BP2, new `design/06-progression.md` d.11 "Battle passes"** (proposed text):

```text
11. **Battle passes** (approved <date>; record ../changes/planned/battle-passes.md).
    - The `passes/` kind holds pass definitions shipped by content packs. A pass has a name, a price in CR, an
      ordered list of tiers (each with a stable tier id, an XP cost and a reward in the d.9 reward schema) and a
      pool of challenge templates. The tier count is chosen by the pass author.
    - A pass never expires; it exists while its addon is installed. Several passes may be installed.
    - A pass is bought as a whole with currency through the d.6 purchase path; with the economy module off every
      pass is owned. A pass that is not owned gains no progress.
    - Match XP (rested bonus included) advances one active pass, chosen by the player among owned unfinished
      passes; when it completes, XP flows to the next owned unfinished pass in pass order.
    - Each pass selects 4 challenges per week from its own pool with the d.9 rotation (week, host seed and pass
      id). Pass challenge progress advances its own pass whether or not it is active; unfinished pass challenges
      expire with their week.
    - Tier rewards are granted once through the d.8 claim ledger: source `pass`, grant `pass:<pass>:<tier>`.
    - Progress travels with the client in `data/privatewar/passes.json` (forgeable, d.0), separate from
      `progression.json` and `challenges.json`.
```

- [ ] **D-BP3, `design/10-frontend.md` d.8 hub tabs:**

```diff
-8. **Hub tabs: PLAY / LOADOUT / PROGRESS / STORE** (decided with the user on 2026-11-07). ...
+8. **Hub tabs: PLAY / LOADOUT / PROGRESS / PASSES / STORE** (decided with the user on 2026-11-07; PASSES added
+   <date>, record ../changes/planned/battle-passes.md). ... PASSES is shown only when at least one pass is
+   installed.
```

  and the screen map of d.1 gains `PASSES  pass list → pass track (tiers, weekly pass challenges, buy, set active)`.

- [ ] **D-BP4, `design/06-progression.md` d.9 weekly challenges, refactor note:** the challenge engine is
  generalized into *tracks* (section 4.1). Weekly behaviour, storage file and wire format of the weekly track do not
  change. No wording change of d.9 is needed beyond a pointer to d.11.

## 4. Target architecture

### 4.1 Step A: challenge tracks (refactor, no behaviour change)

Findings from the code study (2026-12-09):

| Layer | File | Reusable as is? |
| --- | --- | --- |
| Template compiler, filters, params, multi-objective, scope resets | `modules/challenges/sh_template.lua`, `sh_filters.lua` | Yes. `CHALLENGE.Pool = "none"` already keeps a template out of the weekly pool |
| Event vocabulary, custom events | `sh_events.lua` (`RegisterEventType`), `sv_events.lua` (`Report`, score/match/round/streak hooks) | Yes |
| Progress engine | `sh_progress.lua` (`_ProgressPlan(week, templates, rounds)`, `_AdvanceProgress`, `_ResetProgress`) | Yes: pure over `{ index, items, bonus }` |
| Rotation | `sh_rotation.lua` (`_Select(index, pool, opts)`) | Yes: a pass passes its own pool and seed |
| Reward payout | `sv_rewards.lua` (`pay`, retry queue, duplicate-to-currency) | Mostly: the claim id is hard-coded `challenge:<week>:<id>` and `source = "challenge"` |
| Session | `sv_session.lua` (`server.week`, `server.plan`, one plan) | No: single week |
| Storage | `sh_storage.lua` (weeks keyed `YYYY-Www`, at most 4, older expire) | No: weekly-only file |
| Wire | `sh_wire.lua` (state carries one week label) | No: one week per state |
| Event dispatch | `sv_events.lua` `_ChallengeEvent` routes into `server.plan` only | No: one plan |

- [ ] Introduce a track: `{ key, label, index, items, bonus, source, claimPrefix }`. The weekly set becomes the track
  `weekly` (claim prefix `challenge:<week>`, unchanged). A track provider registers how to build its items for a week.
- [ ] `sv_session.lua`: hold `server.tracks[key] = { week, plan, templates, modes }`; `_ChallengeConnection` keeps one
  progress state per track.
- [ ] `sv_events.lua` `_ChallengeEvent` / `_ChallengeBoundary`: iterate over every track's plan; notifications gain
  the track key as a trailing argument (additive, `01-extensibility.md` d.14).
- [ ] `sv_rewards.lua`: take `source` and claim prefix from the track.
- [ ] Weekly storage, wire and UI stay as they are; tracks other than `weekly` are persisted by their owner module.
- [ ] All existing challenge tests stay green unchanged (this is the refactor's acceptance test).

### 4.2 Step B: kind `passes/` and module `passes`

```lua
-- lua/privatewar/passes/<id>.lua (shipped by a content pack addon)
PASS.Name        = "Field Kit"                 -- string, required
PASS.Description = "..."                       -- string, required
PASS.Price       = 1000                        -- integer >= 0, CR; ignored while the economy module is off
PASS.Icon        = "privatewar/passes/field_kit.png" -- string?, material
PASS.Order       = 10                          -- number?, sort order of passes (then id)
PASS.Tiers = {                                 -- ordered; ids stable across pack updates
    { id = "t01", xp = 2000, reward = { items = { { kind = "cards", id = "fk_badge" } } } },
    { id = "t02", xp = 2000, reward = { currency = 200 } },
    -- ...
}
PASS.Challenges = { "fk_kills_smg", "fk_captures", "fk_headshots", "fk_plants", "fk_wins" } -- CHALLENGE ids
PASS.ChallengesPerWeek = 4                     -- default 4
```

- [ ] `kinds/passes.lua`: `KIND.Folder = "passes"`, `KIND.Global = "PASS"`, `KIND.Subscribe = "never"`,
  `KIND.Required = { Name = "string", Description = "string" }`; enable ConVar `pw_pass_<id>_enabled`.
- [ ] Module `modules/passes/`: validation (pure, `sh_pass.lua`), XP routing (`PW_ProgressionXP(ply, amount,
  weapon)` already exists in `modules/progression/init.lua`), active pass choice (client setting, validated by the
  server like the operator choice), tier completion and rewards (d.8 `Grant`, source `pass`, grant
  `pass:<pass>:<tier>`), a `pass:<id>` challenge track (step A) over the pass pool with 4 per week.
- [ ] Ownership: a pass is an unlockable item of kind `passes` answered by `PW.Unlocks` (d.8); purchase through
  the economy (d.6). Economy off: owned.
- [ ] Storage `data/privatewar/passes.json` v1: `{ v, passes = { [id] = { xp, active?, weeks = { [label] = items } } } }`,
  bounded like `challenges.json` (at most 4 weeks of pass challenges per pass, counters clamped).
- [ ] Net: state on join and on change, progress deltas (bounded bit codec in the style of `sh_wire.lua`).
- [ ] Pass challenge templates use `CHALLENGE.Pool = "none"` so they never enter the global weekly pool.

### 4.3 Step C: UI

- [ ] Hub tab PASSES (`screens/passes_home.lua`): card list of installed passes (owned, price, progress, ACTIVE mark).
- [ ] Pass track screen (`screens/passes_track.lua`): horizontal tier strip (reward card, XP bar per tier, claimed
  marks), the 4 weekly pass challenges (reuse `sh_view.lua` row builder), BUY (economy on, not owned), SET ACTIVE.
- [ ] Postmatch: pass XP and tier rewards in the progression sequence (record `postmatch-progression-sequence.md`).
- [ ] Toasts: tier reached and pass challenge completed (reuse `hud/challenges.lua` style).
- [ ] No near-miss wording (`06-progression.md` d.10).

## 5. Files to create or modify

| File | Change |
| --- | --- |
| `modules/challenges/sv_session.lua`, `sv_events.lua`, `sv_rewards.lua`, `init.lua`, `shared.lua` | Step A tracks |
| `types/challenges*.lua` | Track types |
| `kinds/passes.lua` | New kind |
| `modules/passes/{shared,init,cl_init,sh_pass,sh_storage,sh_wire,sv_session}.lua` | New module |
| `types/passes.lua` | Annotations |
| `screens/passes_home.lua`, `screens/passes_track.lua` | New screens |
| `modules/lobby_ui/sh_hub.lua` | PASSES tab, hidden with no pass installed |
| `addons/privatewar/lua/privatewar_fixtures/examples/passes/example.lua` | Example pass for tests and docs |
| `docs/api/progression.md` (or new `docs/api/passes.md`), `docs/guide/extending/content-pack.md` | Contract and recipe |
| `design/06-progression.md`, `design/10-frontend.md` | After approval only (section 3) |

## 6. Implementation steps (TDD, one commit per step)

- [ ] A1: tests for tracks (two tracks advance independently from one event; weekly claim ids unchanged).
- [ ] A2: implement tracks; run the whole existing challenge suite unchanged.
- [ ] B1: tests for `sh_pass.lua` validation; B2: implement the kind and validation.
- [ ] B3: tests for XP routing (active, overflow to next, not-owned gets nothing, economy off owns all).
- [ ] B4: implement XP routing and tier rewards.
- [ ] B5: tests for the pass challenge track (4 per week, own pool, rotation determinism, expiry).
- [ ] B6: implement; storage and wire with bounds tests.
- [ ] C1: screens and hub tab; C2: toasts; C3: docs and example pass.

## 7. Mandatory test cases

- [ ] Weekly challenge suite passes unchanged after step A.
- [ ] One kill event advances the weekly track and a pass track; claims use their own prefixes.
- [ ] A pass with invalid tiers (duplicate tier id, non-positive XP, unknown reward kind) is rejected with one log line.
- [ ] Match XP goes only to the active owned pass; on completion the remainder goes to the next owned unfinished pass.
- [ ] A not-owned pass gains neither XP nor challenge progress.
- [ ] Economy off: every pass is owned; economy on: purchase through the d.6 path, refused when owned.
- [ ] Rested bonus XP counts towards the pass.
- [ ] Tier rewards are granted once (`pass:<pass>:<tier>` claim), also after reconnect and on another host.
- [ ] Pass challenges: 4 selected per week from the pass pool, deterministic for (week, seed, pass); templates with
  `Pool = "none"` never appear in the global weekly set.
- [ ] Removing a pass addon leaves the stored progress untouched and the pass invisible; reinstalling restores it.
- [ ] Changing a pass's tier order keeps rewards keyed by tier id (no double grant, no loss).
- [ ] Storage and wire reject oversized or malformed input (bounds as in `challenges.json`).
- [ ] Bots never gain pass progress.

## 8. Open questions

1. Order of XP overflow: pass `Order` then id (proposed), or the order the player owned them?
2. Should a completed pass still show its weekly challenges (for XP/CR only), or hide them?
3. Pass XP per tier: one flat value per pass (simpler authoring) or per tier (proposed, more control)?

## 9. Gates

`nix develop --command make check` and `nix develop --command make test`; human checkpoint on the Deck for the
PASSES tab, buying, active switching and the postmatch step.

## Related

- [Weekly challenges](../in-progress/weekly-challenges.md): the engine generalized in step A.
- [Programmatic unlocks and entitlements](../done/unlock-entitlements.md): grants and claims.
- [Content pack 1](content-pack-1.md): ships the pilot pass.
- [Postmatch progression sequence](postmatch-progression-sequence.md): pass step.
