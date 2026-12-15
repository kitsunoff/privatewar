# 06 — Progression

Status: decided.

## Goal and scope

XP, unlocks, persistence.

## Decisions

0. Progression is local per player, sent to the host on join, and forgeable (accepted; `../DESIGN.md`, Decided).

1. **MVP layers: player level, weapon level, unlock-all.**
   - Player level (XP) unlocks entities through their `Unlock` field; other sources (purchases, grants,
     `unlockall`, addons) follow d.8.
   - Weapon level (XP per weapon) unlocks attachments (decision 2).
   - `server` setting `progression.unlockall`: the host opens everything with one switch (friends on a fresh install should not grind to play). Progression still accumulates.
   - After MVP: per-weapon camo challenges. Prestige is rejected: progress is never reset (d.4). Weekly challenges are defined by d.9.

2. **Attachments and camos are curated inside the weapon entry; fallback by count.**

   ```lua
   function MODULE:PW_RegisterWeapons(reg)
       reg.Register({
           Category = "ar",
           Unlock   = 4,                                  -- player level for the weapon itself
           Attachments = {                                -- optional curation, keyed by option id
               optic_acog  = { Unlock = 5 },              -- weapon level
               muzzle_supp = { Unlock = 12, Cost = 2 },
               meme_scope  = { Hidden = true },           -- never offered
           },
           Camos = { gold = { Unlock = 30 } },            -- cosmetic options, weapon level
       }, "arc9_eft_ak74", { soft = true })
   end
   ```

   - Attachments do not become registry entities (no per-attachment ConVars; there are thousands). They stay adapter data (`04-weapons.md` decision 1); curation lives in the weapon entry, declarative (`weapons/<class>.lua`) or programmatic.
   - With curation: `Unlock` by weapon level (MW2019 style), `Cost` for Pick X (`05-loadout.md` decision 2), `Hidden` to never offer an option.
   - `Unlock` is an integer, `{ level = N }`, `false` (no level path), or a table with `level` (integer or
     `false`) and an optional `hint` (text or `#phrase` shown while locked). The same forms apply to attachment
     and camo curation.
   - Without curation: the weapon level unlocks the **number** of attachments that may be installed (level 1 → 1 attachment, level 5 → 5), any attachment allowed; capped by `loadout.maxattachments`. Any pack works without markup.
   - `PW_PreRegister` runs on the weapon entry, so another addon can patch the attachment curation of someone else's weapon.
   - `soft = true` merges nested tables per option: a curated file overrides automatic values option by option, not the whole `Attachments` table.

   **Revision 2026-11-07 (user decision): stat-based default unlock levels for integrations, starting with ARC9.** A pack with hundreds of weapons cannot be curated by hand, so the integration derives the default levels from stats:

   - Weapons: a power score from stats (damage and time-to-kill at close and mid range, rate of fire, recoil and spread, mobility: ADS time and sprint-to-fire). Weapons are ranked within their category and spread over player levels, so that 1-2 weapons per category are open at once (spread range revised 2026-11-28, below).
   - Attachments: ranked by stat gain and spread over weapon levels. Cosmetics unlock by weapon level as before (placement revised 2026-11-28, below).
   - The result is computed once per map and cached in a data file keyed by the weapon set.
   - It is registered `soft`, so hand curation always wins, option by option.
   - A host setting turns the automatic levels off (then the fallback by count applies).
   - Decided (confirmed by the user on 2026-11-07; the local manual checklist (not published) section 7, item 65): the formula weights and normalisation as implemented (`../docs/api/progression.md`, "Automatic unlock levels"; one table `PW.AutoUnlock.Weights`).
   - Decided on 2026-11-07 (added during implementation, confirmed by the user): weapons of the built-in starter classes (Assault, Close Quarters, Run and Gun) are always open at level 1 and count towards the 1-2 weapons open per category, so the ready-made classes stay usable for a new player with a large pack.
   - Camos are the bases' cosmetic attachment options (`cosmetic` flag). They unlock by weapon level or by an
     entitlement (d.8); the server enforces camo levels like attachment levels. An entitled option is not counted
     toward the weapon-level attachment count.
   **Revision 2026-11-28 (user decision, record `../changes/done/progression-rebalance.md`): weapons spread over the content-driven core, attachments spread across slots.** This replaces the spread ranges of the 2026-11-07 revision; the power score, the caching, `soft` registration, the host switch and the starter-class rule are unchanged.

   - Weapons: ranked within their category by the power score. Per category, 5 weapons (K = 5) go to the core, chosen evenly across the ranking (the weakest, the strongest, the rest evenly between), and are spread over the core levels (d.4) with a per-level cap; 1-2 weapons per category are open at the start. The other weapons of the category are spread over the tail. A category with 5 or fewer weapons puts all of them in the core. Perks, killstreaks and equipment are always in the core. `Unlock = level` and `PW_UnlockOverride` remain the only exceptions.
   - Attachments: all options of a weapon are ranked together by stat gain and opened round-robin across slots, about one option per weapon level, instead of per slot. One starter option opens at weapon level 1 or 2. Options without numeric stats are spread between the ranked options instead of the slot middle. Unlocks are front-loaded: dense in weapon levels 2 to 10, then smoothly sparser. The order is fixed (no choice or token system).
   - Weapon level cap: the number of attachment options of the weapon, bounded to 10..40; levels without a gameplay option are padded with cosmetics.
   - Every weapon has its own progression track.

   - Banning a single attachment for a match: `set` setting `loadout.bannedatts` with `"<adapter>:<option id>"` strings.

3. **One source for match score, XP and streak progress: score events, a kind `score_events/`.**

   ```lua
   -- score_events/kill.lua
   EVENT.Name   = "#pw.score.kill"
   EVENT.Points = 100            -- match score; also streak progress in "score" mode
   EVENT.XP     = nil            -- nil = same as Points
   EVENT.Medal  = false          -- true = popup with icon and sound

   -- score_events/headshot.lua
   EVENT.Points = 50
   EVENT.Medal  = true
   ```

   - Modes and modules award: `PW.Score.Award(ply, "kill", { weapon = wep })`.
   - `PW.Score.Award` accepts optional `opts.context`, a plain table of event facts (such as kill victim, headshot,
     distance, ADS and stance). The `score` module adds match score and fires
     `PW_ScoreEvent(ply, eventId, points, xp, weapon, context)`. The sixth argument is additive; old listeners are unchanged.
     Listeners include progression, killstreaks in `score` mode (`05-loadout.md` d.9), HUD popups and medals, announcer
     and weekly challenges (d.9).
   - Question hook `PW_ScoreValue(ply, eventId, points)` changes the value of any event (hardcore playlists, modes with other balance).
   - Medals are events with `Medal = true`. Their detectors (double kill, revenge, first blood, ...) are code in a medals module that calls `Award`. No separate `medals/` kind (replaces it in the draft kind list of `01-extensibility.md`).
   - Weapon XP comes only from events awarded with `weapon` (usually kills and headshots).
   - MVP events: kill, headshot, assist, point capture, tag confirmed and tag denied (Kill Confirmed), match win; medals: double kill, triple kill, revenge, first blood, 5-kill streak, saviour.

4. **Level curves and pacing** (rewritten 2026-11-28, approved by the maintainer; record `../changes/done/progression-rebalance.md`).

   The previous curves (`1000 × L^1.2`, max player level 55; `500 × L^1.1`, max weapon level 30) are replaced in
   steps 1-3 of that record; until step 3 lands the code keeps them. For the record, the old player formula gives
   about 1 000 XP to the next level at level 1 and about 122 600 at level 55 (the earlier text "about 12 000" was
   wrong).

   Curves are expressed in **match-equivalents**: one match-equivalent is the average XP of one match, measured by
   the local pacing log (below). A change of XP per match therefore does not change the pacing.

   | Parameter | Decision |
   | --- | --- |
   | Reference match length | about 10 minutes in every mode |
   | Player level counter | one visible counter, 1 to 500 |
   | Core | content-driven; total time fixed at about 120 matches (about 30 sessions); at least about 96 levels |
   | Core matches per level `m(L)` | from 0.5, rising smoothly to a cap of 2, no spikes; scaled so the core sum stays fixed |
   | Tail | levels after the core up to 500, flat 1.5 matches per level, a calling card every 10 tail levels |
   | Weapon level cap | the number of attachment options of the weapon, bounded 10..40 |
   | Weapon track | about 20 matches (about 5 sessions) to level a weapon fully; front-loaded: fast from level 2 to 10, then smoothly slower |
   | Prestige | none; progress is never reset |

   - **Core and tail.** The core holds all gameplay unlocks. They are placed by `autounlock` with a per-level cap;
     sparse core levels are filled with cosmetics. If content grows, the core gets more levels, not slower levels.
     Per weapon category, K = 5 weapons go to the core, chosen evenly across the stat-score ranking (the weakest,
     the strongest and the rest evenly between); the remaining weapons of the category are spread over the tail. A
     category with 5 or fewer weapons puts all of them in the core. Perks, killstreaks and equipment are always in
     the core. Exceptions go only through the existing `Unlock = level` and `PW_UnlockOverride`; integrations get
     no new flags.
   - **Existing players.** The level is recomputed from total XP and the new level is `max(old, recomputed)`;
     unlocks are never lost. Levels are computed conditions (d.8), so curve changes apply retroactively.
   - **Level calling cards.** `level_20`, `level_40` and `level_55` keep their ids and unlock at 20 % of the
     core, 40 % of the core and the end of the core.
   - **Rewards.** The best rewards are spread over the whole length, with one top reward at the very end. Tail
     milestones are calling cards; cosmetic addons declare their own unlock through the unlock-entitlements API
     (d.8); there is no auto-placement. Weekly challenge XP rewards (d.9) are re-tuned by hand after the pacing
     measurement. Camo challenges are per weapon only (a future separate record).
   - **Measurement first.** A local pacing log (XP per match, levels, unlocks, match length) and a pure
     simulation come before any curve change. The log exists in dev builds and as a player opt-in; it is a local
     file and is never sent anywhere.
   - The coefficients stay `server` settings, so a host can speed up progression (double XP) without `unlockall`.

5. **Storage and transfer: everything lives on the client.**
   - Client file `data/privatewar/progression.json` keeps its version 2 format, next to `classes.json`
     (`05-loadout.md` decision 12). Its `owned` field stores purchases only.
   - Granted entitlements live in a separate client file, `data/privatewar/unlocks.json`: grants with source,
     time and grant ID, plus claimed grant IDs. The client uploads this data in a separate message on join and
     applies server changes through the same delta batches. A separate file keeps grants safe when the player
     joins a server running an older version.
   - On join the client sends progression together with classes; the server only sanity-checks (no negatives, numbers in sane bounds). Forgery is not detected (accepted).
   - During the match the server accumulates earned XP and every 10 s sends the client a **delta**; the client adds it and saves. A crash loses at most 10 s of progress.
   - The server does not store anyone's progression.
   - At match end the client receives a summary (XP earned, levels gained, and weapon XP before and after with the
     XP needed for the next level) for the `POSTMATCH` screens. The current implementation reports weapons that
     earned XP, including those that did not level up. Attacks without a weapon XP award are not tracked across bases.

### Economy

6. **Meta currency and a shop (module `economy`; disabling it ignores purchases, not grants).**
   - Currency is earned through score events: optional `EVENT.Currency`, default 10 % of XP, plus an end-of-match bonus. Stored in `progression.json` next to XP; forgeable (accepted). No real money, ever.
   - Entities may have `Price` next to `Unlock`. An item is unlocked by any source of d.8; a purchase counts only
     while the economy module is active, a grant always counts. Purchases are stored in `progression.json`.
   - An item the player already owns or was granted cannot be bought (reason `owned`).
   - **Shop bundles: a kind `bundles/` (data), curated by addon authors.**

     ```lua
     -- bundles/neon_reaper.lua
     BUNDLE.Name   = "Neon Reaper"
     BUNDLE.Price  = 2400
     BUNDLE.Rarity = "legendary"
     BUNDLE.Items  = {
         { kind = "weapons", id = "arc9_eft_ak74" },                  -- early unlock
         { kind = "camo",    weapon = "arc9_eft_ak74", id = "neon" },
         { kind = "cards",   id = "neon_reaper" },
         { kind = "models",  id = "reaper_operator" },
     }
     ```

   - **Rotation without a backend:** "Featured" changes daily, "Weekly" weekly; the selection is deterministic from the current date, so every player sees the same shop. A permanent catalogue sells single unlocks by `Price`.
   - **Minimal cosmetics for MVP**, so bundles have something to sell: kinds `models/` (player models, "operators", visible in match and lobby) and `cards/` (calling cards); camos already exist (decision 2).
   - A player equips one calling card (client setting, validated by the server like the operator choice, d.7).
     When a player is killed by another human, only the killer sees a banner with the victim's name and calling
     card, centred above the XP bar during `LIVE`. Team kills do not show a banner. The card is also shown
     in the scoreboard and the lobby (approved 2026-11-28). Killfeed and killcam placements stay future work.
   - After MVP, as separate modules: supply drops (random rewards for currency). Battle passes: d.11.

7. **Operators and bot names** (decided with the user on 2026-11-07; module `operators`, `../docs/api/operators.md`).
   - One global operator skin per player, not per class: chosen once, used in every match and in the lobby operator
     panel. The list holds every valid stock player model (`player_manager.AllValidModels()`, Workshop playermodels
     included) and the economy `models` entries: unlocked ones (d.8) are selectable; locked ones show their
     requirement (price, level or reward).
   - Default: the player's own GMod `cl_playermodel` when it is valid, else a stock model. The choice is a client setting (`operators.model`, Personal settings); the picker with a model preview is LOADOUT > OPERATOR.
   - The client sends the choice on join and on change through one small validated net message; the server checks it
     (a valid player model; an economy model must be unlocked under d.8) and applies it in `PlayerSetModel` at spawn,
     with the player colour set to the team colour in team modes.
   - Bots get a random valid player model when they join (economy models included, ownership ignored) and keep it for the session; no team-based split. In team modes their player colour is the team colour too.
   - Bots have an editable built-in pool of about 100 original first names, surnames and callsigns as a fallback; never "Bot01". Names must be unique among the current players.
   - User-approved extension (2026-11-11): an optional Lambda integration may also use names from locally installed Lambda content and personal profiles, including joke names that do not meet the original human-like-only restriction. The original exclusion of real people and copyrighted characters applies to the built-in pool, not as a blanket restriction on externally installed lists. No redistribution and no semantic content filtering; keep safety validation, uniqueness and the built-in fallback. The approved installed-source inventory and independent stable voice/text choices are defined by `12-audio.md` d.1–3 and `docs/api/feature-contracts.md`; broader personal-profile imports are not implied.
   - Details taken by recommendation (economy model wins over a stock model with the same path, fallback order, FFA colours): the local manual checklist (not published) section 7, item 68.

8. **Unlock authority and entitlements** (approved 2026-11-22).
   - One authority answers whether an item is unlocked for a player and why: `PW.Unlocks` in the progression
     module. Items are registry entities (except shop bundles and preset classes) and weapon options
     (`attachments` and `camos`, keyed `<weapon>:<option>`).
   - The first applicable rule wins: unknown item (locked); `Hidden` option (never offered); `PW_UnlockOverride`
     question hook; `progression.unlockall`; grant; purchase (economy active only, d.6); `Unlock = false`
     (no level path, locked); price-only (d.6); player level for entities or weapon level for options.
     An undeclared `Unlock` is open if no earlier rule applies.
   - Entitlements are stored ownership records: purchases (d.6) and grants. Code can grant or revoke grants
     through the API, for example for challenges, events, battle passes or admin commands. Grants are idempotent
     by grant ID. Revocation removes grants only; purchases and claims remain.
   - Battle pass tier receipts (d.11) occupy a separate permanent index within the unlock authority. They do not
     consume rolling claim slots and are not evicted. A full receipt index refuses a new tier grant without paying
     any rewards. The client persists the receipt before applying its XP and currency (d.0 still applies).
   - Levels are computed conditions, never stored entitlements, so curve changes apply retroactively.
   - The authority supplies the requirement for locked items, such as "Unlocks at level 20",
     "Buy it in the STORE for 600 CR", or a reward hint.
   - Bots are not checked against unlocks (`05-loadout.md` d.14) and cannot receive grants.

9. **Weekly challenges** (approved 2026-11-22).
   - The `challenges/` kind holds templates (data and optional predicates). On Monday at 00:00 UTC a new
     week starts. Each host deterministically selects enabled, available templates with bound parameters and a
     difficulty mix, using the week and host seed. The default seed is 0; the default set is two easy,
     two medium and one hard. Dots separate components of the instance ID, never appear inside them, and the
     assembled ID is at most 40 bytes.
   - Server-authoritative score, match, round, death and streak notifications and `PW.Challenges.Report`
     drive progress for humans only. Victims may be bots, including recruit bots, and `progression.unlockall`
     does not turn off tracking. A live match retains the week it started in.
   - Progress travels with the client in versioned `data/privatewar/challenges.json`, separate from
     `progression.json`; client upload and server state, progress and delta messages synchronize it.
     Client counters are forgeable (d.0). Only matching active instances carry over to another host.
     Missed weeks expire; there are no rerolls or catch-up in the first version.
   - Completion automatically grants a reward once through the entitlement claim ledger (d.8).
     Completing four challenges grants the default weekly bonus. The whole reward waits for
     `PW.Unlocks.IsReady` before claim lookup or queuing XP/currency. An empty item list can record a claim;
     XP and currency queued before the grant flush with it, and the client persists the claim first.
   - Battle passes reuse the challenge engine through separate tracks (d.11). The weekly track retains its behavior,
     storage file and wire format.
10. **Catch-up and end-of-match summary** (approved 2026-11-28; record `../changes/done/progression-rebalance.md`).
    - **Rested XP.** A pool accrues 0.5 match-equivalent per day, up to 4 match-equivalents (d.4). While the pool
      lasts, XP gains are doubled and the pool is drained by the bonus. It is a local, forgeable client value
      (d.0). There is no descending first-matches-of-the-day bonus.
    - **No unannounced bonuses.** Every XP and reward source is visible in the summary.
    - **Summary.** The end-of-match `POSTMATCH` summary (d.5) shows the XP and levels gained and the progress
      towards the next unlocks, without near-miss framing such as "almost there" or "N left".

11. **Battle passes** (approved 2026-12-10).
    - The `passes/` kind holds pass definitions shipped by content packs. A pass has a name, a price in CR, an
      ordered list of tiers (each with a stable tier id, an XP cost and a reward in the d.9 reward schema) and a
      pool of challenge templates. The tier count is chosen by the pass author.
    - A pass never expires; it exists while its addon is installed. Several passes may be installed.
    - A pass is bought as a whole with currency through the d.6 purchase path; with the economy module off every
      pass is owned. A pass that is not owned gains no progress.
    - Match XP (rested bonus included) advances one active pass, chosen by the player among owned unfinished
      passes; when it completes, XP flows to the next owned unfinished pass in pass order.
    - Each pass selects 4 challenges per week from its own pool with the d.9 rotation (week, host seed and pass
      id). Completing a pass challenge grants its configured pass XP to that pass whether or not it is active and
      its separately configured account XP to the player, once each. Account reward XP is not match XP. Unfinished
      pass challenges expire with their week.
    - Tier rewards are granted once through the permanent tier receipt index in d.8: source `pass`, grant
      `pass:<pass>:<tier>`.
    - Progress travels with the client in `data/privatewar/passes.json` (forgeable, d.0), separate from
      `progression.json` and `challenges.json`.

## Interfaces

TBD.

## Performance budget

TBD.

## Security

TBD.

## Open questions

1. ~~XP sources~~ Closed: decision 3.
2. ~~Level curve~~ Closed: decision 4.
3. ~~Storage and transfer~~ Closed: decision 5.
4. ~~Currency~~ Closed: decision 6 (meta currency; in-match cash is a mode's business, `02-modes.md`).

## Research

- `../notes/17-lobby-and-join-flow.md` (trust model)
