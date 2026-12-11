# Progression API

Module `progression` (T-4.9, `design/06-progression.md` d.1, d.2, d.4, d.8). Player XP comes from score events;
weapon XP comes from the weapon of an event. `PW.Unlocks` decides unlocks by level and other sources. Persistence and the 10 s
deltas are T-4.10 (section "Storage and deltas (T-4.10)"), the wallet (currency, purchases) is T-4.12 (section "Wallet (T-4.12)", sold by `economy.md`). Files: `lua/privatewar/modules/progression/` (`shared.lua`, `sh_curves.lua`,
`sh_rested.lua`, `sh_unlock_spec.lua`, `sh_unlocks.lua`, `sh_entitlements.lua`, `sv_entitlements.lua`,
`cl_entitlements.lua`, `sh_wallet.lua`, `sv_wallet.lua`, `sh_storage.lua`, `sv_storage.lua`, `sh_simulate.lua`,
`sh_simulate_plan.lua`, `sh_simulate_run.lua`, `sh_pacing.lua`, `sv_pacing.lua`, `cl_pacing.lua`, `cl_init.lua`,
`init.lua`), HUD `lua/privatewar/hud/progression.lua`, types `lua/privatewar/types/progression.lua`.

## State

| Function | Contract |
| --- | --- |
| `PW.Progression.GetState(ply) -> PW.ProgressionState` | Server. A copy of the session state `{ xp = <total player XP>, weapons = { [weaponClass] = <total XP> } }`. A player without a state gets an empty one |
| `PW.Progression.SetState(ply, state)` | Server. Replaces progression state while preserving session grants and claims. Bad values (non-numbers, negatives, NaN, infinity) become 0, XP is floored, weapons with 0 XP are dropped; republishes the NW2 values. Sends no notification |
| `PW.Progression.AddXP(ply, amount, weaponClass?)` | Server. Adds `floor(amount * progression.xpscale)` XP to the player and, with a class, the same amount to the weapon; a scaled amount of 0 or less does nothing. Sends the notifications below |
| `PW.Progression.GetLevel(ply) -> integer` | Shared. Server: computed from the XP. Client: the NW2 value `pw_level` (default 1) |
| `PW.Progression.GetProgress(ply) -> into, need` | Shared; reads the NW2 values: XP into the current level and XP for the next one (`need` is 0 at the cap; defaults 0 and 1000) |
| `PW.Progression.GetWeaponLevel(ply, weaponClass) -> integer` | Server, and the local player on a client (see "Storage and deltas"). Level of the weapon from its XP (1 without XP) |

The XP keeps counting past the level cap; the bar stays full. A reload of the module keeps the sessions.

Only humans earn: the listener of `PW_ScoreEvent` ignores bots. The weapon class comes from the `weapon` argument of the
event (an invalid entity gives no weapon XP).

## Unlock authority and entitlements

`PW.Unlocks` lives in the progression module, not in a separate module or registry kind. An unlock is a decision; an
entitlement is a stored grant or purchase. Level conditions are computed, never stored as ownership, so curve changes
apply retroactively. The server is authoritative; shared queries on a client are for the local player.

### References and curation

Items use `PW.UnlockItem` (`{ kind, id, weapon? }`, the bundle item shape) or, where noted below, a key string.
Entity kinds are registry kinds except `bundles` and `classes`; examples are `weapons`, `perks`, `equipment`,
`streaks`, `wildcards`, `models` and `cards`. For `attachments` and `camos`, the item table requires `weapon` and its
`id` is the option id. Queries taking `kind, id` use `<weapon>:<option>` as the option id argument.
Canonical keys are `<kind>:<id>`, `attachments:<weapon>:<option>` and `camos:<weapon>:<option>`.
Keys match `^%l[%l_]*:[%w_%-%.:]+$` and are at most `PW.Progression.MaxKeyLength` (96) bytes.
`KeyOf` and `ParseKey` accept `camo` as an alias; stored and transmitted grant keys are canonical.
For live `Grant` and `Describe` resolution, use `camos` for entries in the weapon's `Camos`, and `attachments`
for all other offered or curated options, even when the adapter marks them cosmetic. The wrong namespace
does not resolve. Upload validation still retains well-formed keys independently of installed content.

`PW.UnlockField` is an integer, `false`, or a table `{ level?, hint?, reward? }` or `{ core = share, hint?, reward? }`,
with an integer or `false` for `level`. `core` is a share `0 < share <= 1` of the content-driven core ("Curves"): the
authority resolves it with `PW.Progression._CoreLevelOf(share)` against the core of its realm (`level` wins when both are
given; a bad share normalizes to 0). Weapon options use the same forms in `Attachments[option].Unlock` and `Camos[id].Unlock`, with weapon levels.
Omitted `Unlock` is open unless the price-only rule applies. Numeric levels are floored; nonpositive levels,
a table with no level and unsupported types normalize to 0 (open). An invalid level on a registry definition logs
once per entity with `pw_debug` enabled. `false` and `{ level = false }` give no level
path; higher-priority sources still apply. `hint` is nonempty text or `#phrase` (at most 128 bytes), only used
while locked. `reward` is a valid source id for `ListRewards`, not an unlock condition. Soft registration
fills only `nil`, preserves explicit `false` and merges nested tables per key. Preset classes must not reference
`Unlock = false` items: players without the entitlement can lose access to the preset.

### Decision order

The first applicable rule wins:

| Order | Condition | Result | `PW.UnlockReason` |
| --- | --- | --- | --- |
| 1 | Malformed id, unknown kind or entity (or unknown weapon for an option) | Locked | `unknown` |
| 2 | Option has `Hidden = true` | Locked, never offered | `hidden` |
| 3 | `PW_UnlockOverride` answers a boolean | The returned boolean | `override` |
| 4 | `progression.unlockall` | Open | `unlockall` |
| 5 | Granted key | Open | `grant` |
| 6 | Purchased key, only while economy is active | Open | `purchase` |
| 7 | `Unlock = false` or `{ level = false }` | Locked | `grant_only` |
| 8 | Entity has `Price >= 1`, no declared `Unlock`, economy active | Locked | `price` |
| 9 | Compare the required level against the player level (entities) or weapon level (options) | Open if met, locked otherwise; level 0 is open | `level` / `weapon_level`, or `default` at 0 |

An uncurated attachment queried on its own is open by default. The level-based count is a property of a build.
Bot loadouts and operator choices do not call the authority, and bots cannot receive grants.

### Public API

All functions below are on `PW.Unlocks`. Shared queries use the human player's view; non-human or invalid players
retain the progression view's fallback. Only the server mutates grants and claims.

| Function | Contract |
| --- | --- |
| `IsUnlocked(ply, kind, id) -> boolean, PW.UnlockReason` | Shared. Decision and first applicable reason |
| `Requirement(ply, kind, id) -> PW.UnlockRequirement` | Shared. Decision and lock presentation |
| `LockText(req) -> string?, string?` | Shared, pure. Short badge and sentence, or `nil, nil` when unlocked or hidden |
| `IsEntitled(ply, kind, id) -> boolean` | Shared. Granted, or purchased while economy is active, independent of the decision |
| `ListEntitled(ply) -> table<string, PW.UnlockGrantMeta>` | Shared. Stored entitlements by key. Purchases have `source = "purchase"`, `at = 0`. Uploaded grants on the server have `source = "grant"`, `at = 0`; grants made in the current session retain their metadata |
| `ListUnlocked(ply, kind) -> string[]` | Shared. Sorted unlocked ids of enabled definitions; options use `<weapon>:<option>` and are enumerated from curation |
| `HasClaim(ply, grant) -> boolean` | Shared. Checks rolling claims and pass tier receipts. On the server, `IsReady` is required; a false result for a tier id is not conclusive before the separate receipt upload |
| `IsReady(ply) -> boolean` | Server. True only for a human whose ordinary unlock upload was accepted. Does not report pass receipt readiness |
| `Grant(ply, items, opts) -> integer, string?` | Server. Takes an array of `PW.UnlockItem` or key strings and `PW.UnlockGrantOptions`; returns newly added key count and refusal, if any |
| `Revoke(ply, items, opts) -> integer, string?` | Server. Same inputs; returns removed grant count and refusal, if any. Never removes purchases or claims |
| `LockedOptions(ply, weaponId, build) -> table<string, boolean>`, `AttachmentLimit(ply, weaponId) -> integer` | Shared. See the `PW.Progression` wrappers of the same name |
| `KeyOf(item) -> string?` | Shared, pure. Normalizes a `PW.UnlockItem` or key string; `nil` when malformed |
| `ParseKey(key) -> string?, string?, string?, string?` | Shared, pure. `kind, id` and, for options, `weapon, option`; `nil` when malformed |
| `Describe(item) -> PW.UnlockItemView` | Shared. `{ key, kind, id, weapon?, name, valid }` for a `PW.UnlockItem` or key string; `valid` means it resolves on this host. Name comes from the definition, camo entry or option id |
| `ListRewards(source) -> PW.UnlockItem[]` | Shared. Enabled entities, curated attachments and camos with matching `Unlock.reward`, sorted by key; excludes hidden options |

`PW.UnlockGrantOptions` requires a `source` matching `^%l[%l_]*$` (at most 16 bytes; for example `challenge`,
`event` or `admin`). Its optional `grant` id must match `^[%w_%-%.:]+$` (at most 64 bytes); `Grant` uses it
for idempotency; `Revoke` uses only `source`. Optional `xp` and `currency` (finite, nonnegative; both require
`grant`) are a reward booked with the claim: `xp` uses the normal XP scaling and is booked under the source
`@rewards`; `currency` is skipped while economy is inactive. An empty array with a grant id records a claim without adding items
(`0, nil` on first claim; `0, "claimed"` on repeat). Existing keys keep their metadata. A new grant must resolve on
the host; upload and revocation can retain or remove well-formed keys for absent content.

`Grant` refusals: `bot`, `badplayer`, `notready`, `badsource`, `badgrant`, `badkey`, `unknown`, `toomany`,
`full`, `claimed`, `badreward` (an invalid reward, or reward XP above the delta limit), `balancefull` (the pending
delta has no room for the reward XP) and `claimfull` (no room to retain the claim). `Revoke` refusals: `bot`, `badplayer`, `notready`, `badsource`, `badkey`.
Before the accepted upload, both return `0, "notready"` for a valid human without mutating, flushing,
refreshing or notifying. A successful grant flushes the pending delta at once. A grant or revoke that changes
keys refreshes classes and notifies; a claim-only grant does not send an item notification.

For an ordinary reward (including weekly and pass challenges), defer the **entire** award until `IsReady`.
Then check the claim and call `Grant` with the items and `xp`/`currency` in its options. On success, the items,
rolling claim and balances travel in one delta; the client persists the claim first. For a balance-only reward,
use an empty item array and a grant id. Queuing XP with `PW.Progression.AddXP` and currency with
`PW.Progression.AddCurrency` before a `Grant` still works, but books that XP under `@other`.

The `pass:<pass>:<tier>` id format is reserved for tier rewards with source `pass`. This path also requires the
separate receipt upload. It offers a permanent receipt instead of a rolling claim. An offer returns
`0, "receiptpending"`; nothing is paid until the owner acknowledges the saved receipt. A full receipt index
refuses new tiers (`receiptfull`) without evicting old receipts. An expired offer cannot be retried on the same
connection (`receipttimeout`). See [Pass tier receipts](#pass-tier-receipts). All claims and receipts are forgeable
by design, like progression.

```lua
-- Server: after PW.Unlocks.IsReady(ply) and the claim check.
local added, refusal = PW.Unlocks.Grant(ply, {
    { kind = "camos", weapon = "arc9_eft_ak74", id = "gold" },
    { kind = "models", id = "reaper_operator" }
}, { source = "challenge", grant = "weekly:2026-W47:headshots_50" })
```

### Requirements and hooks

`PW.UnlockRequirement` has `unlocked`, `reason`, optional `level` or `weaponLevel` for the corresponding level reason,
`price` when the item can be bought now, `hint` (question answer, otherwise the spec hint), and `lockText` and `text`.
The view-free static fallback uses the definition for pure UI inputs without a live requirement function.

| Locked reason | `lockText` | `text` |
| --- | --- | --- |
| `level` | `LV <n>` | `Unlocks at level <n>` |
| `weapon_level` | `LV <n>` | `Unlocks at weapon level <n>` |
| `price`, or `grant_only` with `price` | `<n> CR` | `Buy it in the STORE for <n> CR` |
| `grant_only` without `price` | `REWARD` | The hint (a `#phrase` resolved by the UI), or `Earned as a reward` |
| `override` | `LOCKED` | `Locked on this server` |
| `unknown` | `LOCKED` | `Not available` |
| `hidden`, or any unlocked result | `nil` | `nil` |

| Hook | Dispatch | Arguments | Contract |
| --- | --- | --- | --- |
| `PW_UnlockOverride` | Shared question (`PW.Ask`) | `ply, kind, id` | `true` opens, `false` locks, `nil` continues. Called after the unknown and Hidden checks. Providers must agree across realms |
| `PW_UnlockHint` | Shared question (`PW.Ask`) | `kind, id` | Optional hint for locked requirements; nonempty text or `#phrase`, at most 128 bytes |
| `PW_UnlockGranted` | Server and client notification (`PW.Notify`) | `ply, keys, source, grant?` | Newly added keys only. Client groups by source and grant id |
| `PW_UnlockRevoked` | Server and client notification (`PW.Notify`) | `ply, keys, source` | Removed keys only. Both realms report the revoking operation's source, not the original grant's. Client groups by revoking source |

Client notifications run after applying the delta for the local player. Server commands `pw_unlock_grant <player> <key>`,
`pw_unlock_revoke <player> <key>` and `pw_unlock_list <player>` use `pw_unlocks_admin` (default `superadmin`).
The target is a user id or exact name; command grants and revocations use source `admin`.

## Unlock checks

| Function | Contract |
| --- | --- |
| `PW.Progression.IsUnlocked(ply, kind, id) -> boolean` | Shared compatibility wrapper. Returns only the first result of `PW.Unlocks.IsUnlocked` |
| `PW.Progression.LockedOptions(ply, weaponId, build) -> table<string, boolean>` | Shared wrapper for `PW.Unlocks.LockedOptions`. Set of locked option ids in `build` (`slot -> option\|false`) |
| `PW.Progression.AttachmentLimit(ply, weaponId) -> integer` | Shared wrapper for `PW.Unlocks.AttachmentLimit`. Weapon level capped by `loadout.maxattachments` (the cap itself with `unlockall`) |

Rules (`sh_unlocks.lua`):

1. Evaluate hidden options, attachments with explicit `Unlock`, listed camos and entitled options through the
   authority. The server enforces camo levels and honours grants and active purchases on options. Hidden never opens.
2. Otherwise uncurated attachments unlock by count. The weapon level is the number allowed (level 1 allows 1), capped
   by `loadout.maxattachments`; count in slot-name order. Entitled and cosmetic options are not counted.
3. With `unlockall`, the count limit becomes the cap. The server applies build legality, progression and the separate
   match cap through `PW.LoadoutContext` ([loadout API](loadout.md)).

Wrappers look up `PW.Unlocks` at call time. Consumers keep their no-progression fallback: no progression lock.

## Automatic unlock levels (T-11.7)

Source: `design/06-progression.md` d.2 revision 2026-11-07 (the weights are pending confirmation, the local manual checklist (not published)
section 7). Module `autounlock` (`lua/privatewar/modules/autounlock/`: `shared.lua` glue, `sh_rules.lua` pure rules,
`sh_place.lua` option levels and core/tail placement),
namespace `PW.AutoUnlock`, types `lua/privatewar/types/autounlock.lua`. Generic: it works on any weapon adapter that
gives stats; the adapter methods it uses are `GetBaseStats`, `GetSlots`, `GetOptions` and the optional
`GetOptionStats`, `GetOptionSetKey` (`adapter.md`, "Option stats").

It fills the unlock fields the rules above read, with a `soft` registration, so hand curation always wins, field by
field and option by option:

- `Unlock` of a weapon: a player level in `1..progression.levelcap` (core weapons in the core, the others in the tail);
- `Attachments[option].Unlock`: a weapon level in `1..<the weapon's cap>`, at most `progression.weaponlevelcap` (the
  authority then applies instead of the count rule). Only `nil` is filled; explicit `false` and table forms are preserved.

### When and what

1. On `PW_WeaponsLoaded` of each realm (both realms compute, because the checks answer on the client too). Not in
   `PW_RegisterWeapons`: the order of its listeners is undefined, and only after the phase are the catalogue fills and
   every hand curation in the registry.
2. Candidates: the entries of the weapons registry with a `Category` and a `Kind` other than `melee`, `throwable` and
   `other`. A weapon with a `Price` gets nothing (an undeclared `Unlock` keeps the price-only rule). Cosmetic slots and options get nothing
   (unchanged rule). Only the slots of `GetSlots(class, nil)` are covered; options of nested slots opened by a build
   stay under the count rule.
3. Setting `progression.autounlock` (server, bool, default on). Off: nothing is registered, attachments unlock by count
   as before. It is read once per run: a change takes effect at the next map or `pw_reload`.

### Formula (`sh_rules.lua`)

1. Weapon features, higher is better: minus the time to kill near and at the mid range, rate of fire, minus recoil,
   minus spread, minus ADS time, minus sprint-to-fire time, move speed. Time to kill is
   `(max(1, health / damage) - 1) * 60 / rpm` with continuous shots to kill, so more damage always helps; the mid-range
   damage is interpolated between `damageNear` at `rangeNear` and `damageFar` at `rangeFar`.
2. Each feature is normalised within the category to `0..1` (min-max); a missing value, or a category where all values
   are equal, counts as `0.5`. The power score is the weighted sum (`PW.AutoUnlock.Weights.weapon`).
3. Weapons are ranked weakest first, ties by class. The first 1 (fewer than `openTwoFrom` = 4 weapons in the category)
   or 2 open at the start. Where the other weapons go is the core and tail placement (rule 7).
4. Option stat gain: `sum(weight * sign * ln(multiplier))` (`Weights.option`; sign +1 for damage, range, rate of fire,
   move speed, -1 for recoil, spread, ADS, sprint-to-fire and reload time) plus `weight * ln((mag + add) / mag)` for
   `magazineAdd`.
5. Cross-slot spread (rebalance step 2; `06-progression.md` d.2 revision, record Q14, Q15, Q17, Q18, Q20). All options
   of a weapon are ordered together by `PW.AutoUnlock._OptionOrder(slots)` and open one per weapon level across
   slots, without a per-slot middle:
   - each slot orders its options weakest first by gain; round `r` takes the `r`-th option of every slot, ranked
     together by gain (ties by slot, then id); when a round would start with the slot that ended the previous one,
     the first option of another slot moves to the front;
   - an option without numeric stats is spread between the ranked options (evenly between them in its slot, then in
     the round order), not given the slot middle; it is counted in the report;
   - an option in several slots keeps its first (lowest) place;
   - the ordered options open one per level from `optionStart` (2, the starter: nothing opens at level 1) to
     `optionDense` (10), then evenly up to the weapon's cap; more options than levels share levels evenly, at most
     `ceil(options / (cap - 1))` per level (`Weights.optionStart`, `Weights.optionDense`).
6. Weapon cap: the number of non-cosmetic options of the weapon, bounded to 10 to `progression.weaponlevelcap` (40).
   `PW.Progression.GetWeaponCap(weaponClass)` returns it (10 for a weapon without a result).
7. Core and tail (rebalance step 3; `06-progression.md` d.4): with the progression module the weapons are placed by
   `PW.Progression.SimulatePlan` (the pacing simulation's rebalance placement, one set of functions for runtime and
   simulation):
   - per category, K = 5 weapons go to the core, chosen evenly across the ranking (the weakest and the strongest
     included); the starters count within K; a category with 5 or fewer puts all of them in the core;
   - the other weapons are spread over the tail (levels after the core, up to `levelcap`);
   - per-level core cap 1: at most one placed unlock per core level; placed core unlocks are interleaved across
     groups; perks, streaks and equipment with a level above 1 take core places and keep their declared levels;
   - the core is at least 96 levels (`PW.Progression.GetCoreLevels()` gives its length) and grows with the content.
   Without a placement plan (no progression module) the 2026-11-07 spread of the weapons over `1..levelcap` applies.

Default weights (recommendation, pending confirmation):

| Group | Weights |
| --- | --- |
| `weapon` | `ttkNear` 0.30, `ttkMid` 0.25, `rpm` 0.05, `recoil` 0.15, `spread` 0.05, `adsTime` 0.10, `sprintToFire` 0.05, `moveSpeed` 0.05 |
| `option` | `damage` 1.0, `range` 0.4, `rpm` 0.6, `recoil` 0.8, `spread` 0.5, `adsTime` 0.6, `sprintToFire` 0.4, `moveSpeed` 0.5, `reloadTime` 0.3, `magazine` 0.3 |
| other | `health` 100, `midRange` 20 m, `defaultRpm` 600, `defaultMagazine` 30, `openTwoFrom` 4 |

### Cache

`data/privatewar/unlocks_cache.json` (`PW.AutoUnlock.CachePath`): `{ key, version, result }`, `result` being
`{ weapons = { [class] = level }, attachments = { [class] = { [option] = level } }, report }`. The key is a SHA-256 of
a canonical text of: `PW.AutoUnlock.Version` (3), the weights, the two caps, the sorted `class|category` list (with
`|starter` appended for a starter weapon), `<adapter id>:<GetOptionSetKey()>` of every adapter of those weapons and
the placement plan. A matching key skips the computation (no stat,
slot or option is read); a mismatch recomputes and overwrites the file. Each run logs one line:
`[PW] autounlock: <n> weapons in <k> categories, <m> options (<x> without numeric stats: spread between ranked options),
<r> entries registered softly, core <c> levels; cache hit|miss, <t> ms` (the `core <c> levels` part only with the
progression module). Version 3 invalidates the results of the per-slot spread. `result` also carries `coreLevels` and
the per-weapon caps, which both realms hand to `PW.Progression._SetCore`.

| Function | Contract |
| --- | --- |
| `PW.AutoUnlock.Run(reg, env?) -> PW.AutoUnlockRun` | Computes or loads the levels and registers them softly in `reg`; `env` (settings, adapter lookup and call, file read and write, hash, clock, log) defaults to the engine. Returns `{ enabled, cacheHit, registered, ms, result? }`; the last run is `PW._AutoUnlock.last` |
| `PW.AutoUnlock.Weights` | The weights table above (one table, clear names) |

## Networking

NW2 Ints on the player, written by the server for the owner's HUD (the storage messages are listed in the next section):

| Key | Value |
| --- | --- |
| `pw_level` | Player level |
| `pw_xpin` | XP into the current level |
| `pw_xpneed` | XP for the next level, 0 at the cap |

They are published on every XP change, on `SetState` and on the player's first spawn.

## Notifications

No return value (`PW.Notify`).

| Hook | Arguments | When |
| --- | --- | --- |
| `PW_ProgressionXP` | `ply, xp, weaponClass?, matchAward?` | After a positive scaled account gain, including any rested bonus (the weapon gets only the scaled amount). `matchAward` is `true` for `PW_ScoreEvent` XP, `false` for direct `AddXP`, and absent for claimed rewards. Passes route only score-event XP earned during `LIVE` |
| `PW_ProgressionLevelUp` | `ply, level, oldLevel` | The player level grew (a gain can skip levels) |
| `PW_ProgressionWeaponLevelUp` | `ply, weaponClass, level, oldLevel` | The weapon level grew |

## Storage and deltas (T-4.10)

Source: `design/06-progression.md` d.5. The player's progression lives on the client; the server stores nothing between
sessions. Code: `sh_storage.lua` (pure: checks, delta apply, file shape, wire encoding), `sv_storage.lua`, `cl_init.lua`.

### Files

`data/privatewar/progression.json` on the client (`PW.Progression.FilePath = "privatewar/progression.json"`):

```json
{ "v": 2, "xp": 12345, "weapons": { "weapon_smg1": 4000 }, "currency": 250, "owned": ["models:swat"],
  "floor": { "level": 12, "weapons": { "weapon_smg1": 5 } }, "rested": { "pool": 2500, "seen": 1764300000 },
  "batch": { "session": 123, "seq": 7 } }
```

- `xp` is the total player XP, `weapons` the total XP per weapon class, `currency` the meta currency and `owned` the
  sorted list of purchased keys (T-4.12, "Wallet (T-4.12)"). The file version is `PW.Progression.FileVersion` (2); a v1
  file has neither field and loads with 0 currency and nothing owned.
- `floor` is the migration marker of the rebalance (the file stays version 2): `level` is the account level and
  `weapons` the weapon levels (above 1) the player had under the legacy curve. A file without `floor` was earned
  under the legacy curve, so loading it computes the floor from its XP with the legacy curve settings and keeps it; a
  file with `floor` keeps it. A level is the maximum of the level of the XP on the new curve and the floor, so no
  level is ever lost.
- `rested` is the rested XP state, see "Rested XP": `pool` in units of 1/1000 match (`PW.Progression.RestedUnit`) and
  `seen`, the Unix time of the last applied delta. A file without it starts with an empty pool.
- `batch` is the id of the last delta applied: a delta with the same `session` and a `seq` not above it is a duplicate
  and is ignored. A missing or bad file reads as an empty one; bad values (negative, NaN, too large, non-numbers) become
  0 or are dropped, so a hand-edited file never causes an error.
- The file is written after every applied delta.

Grants and ordinary rolling claims are kept separately in `data/privatewar/unlocks.json`
(`PW.Unlocks.FilePath = "privatewar/unlocks.json"`, `PW.Unlocks.FileVersion = 1`):

```json
{ "v": 1,
  "grants": { "camos:arc9_eft_ak74:gold": { "source": "challenge", "at": 1763700000, "grant": "weekly:2026-W47:3" } },
  "claims": { "weekly:2026-W47:3": 1763700000 },
  "batch": { "session": 123, "seq": 7 } }
```

- `grants` maps keys to `PW.UnlockGrantMeta` (`source`, Unix time `at` with 0 for unknown, optional `grant` id).
  `claims` maps grant ids to Unix claim times. Times are unsigned 32-bit integers. Source, grant id and key
  validation use the patterns and byte limits in [Unlock authority and entitlements](#unlock-authority-and-entitlements).
- Missing, empty, non-JSON or wrong-shaped files read as empty. Bad entries are dropped. Over `MaxGrants` (384), keep
  the first valid keys in key order. Over `MaxClaims` (256), keep the newest claims, ties by ascending id.
  `PW.Unlocks.MaxSourceLength` is 16, `MaxGrantIdLength` 64, `MaxHintLength` 128 and `MaxGrantPerCall` 32.
- `unlocks.json` has its own batch check. An applied unlock delta keeps existing grant metadata, removes revoked
  keys, adds and prunes claims, and writes once before the progression file is written. If a crash occurs
  between writes, the claim is already persisted: the reward's XP or currency can be lost, not paid twice.
- No `progression.json` migration or version bump: v1 starts without purchases; v2 retains its purchases. A player
  without `unlocks.json` starts with no grants or claims. The first applied unlock delta creates the file.
  Older servers neither use nor discard the separate file.

### Net messages

The wallet fields (currency, owned keys, the delta's `earned` and `spent`) are added to the upload and the delta by T-4.12, see
"Wallet (T-4.12)"; the existing progression rows below show the T-4.10 fields. All use explicit `net.Write*`
(no `net.WriteTable`).

| Message | Direction | When | Fields |
| --- | --- | --- | --- |
| `pw_progression_upload` | client to server | `InitPostEntity`, once | `xp` UInt(32), `count` UInt(16), `count` x (`class` string, `xp` UInt(32)); the top 256 weapons by XP; after the wallet fields: floor level UInt(16), floor weapon map (`count` UInt(16), `count` x (`class` string, `level` UInt(16))) and the rested pool UInt(16) |
| `pw_unlocks_upload` | client to server | `InitPostEntity`, after `pw_progression_upload`; accepted once per connection | `version` UInt(8) (1), grant count UInt(16) then key strings, claim count UInt(16) then grant id strings. No grant metadata |
| `pw_progression_delta` | server to the owner | every 10 s, on every phase change (never empty) | `session` UInt(32), `seq` UInt(32), `xp` UInt(32), `count` UInt(16), `count` x (`class` string, `xp` UInt(32)); after the wallet's `owned` list: the rested drain UInt(16) |
| `pw_progression_levels` | server to the owner | after the upload, on every level change (player or weapon), on entering `PREMATCH` (one frame after, when the settings snapshot is taken) | `level` UInt(16), `unlockAll` bool, `maxAttachments` UInt(8), `count` UInt(16), `count` x (`class` string, `level` UInt(16)); only weapons above level 1 |
| `pw_progression_summary` | server to the owner | at `POSTMATCH`, after the last flush | `xp` UInt(32), `levelBefore` UInt(16), `levelAfter` UInt(16), `count` UInt(16), `count` x (`class` string, `before` UInt(16), `after` UInt(16)), `medals` UInt(8), `medals` x (`id` string, `count` UInt(16)), `mode` string (the running mode's id, `""` without one), `rested` UInt(32), `sources` UInt(8), `sources` x (`id` string, `count` UInt(16), `xp` UInt(32)) |

The `mode`, `rested` and `sources` fields are trailing wire extensions of `pw_progression_summary` (the first by the
pacing-log change, pending maintainer confirmation; the others by rested XP). Sender and receiver change together, so no
version byte is used. `sources` is capped at `PW.Progression.MaxSources` (32) on both sides.

`pw_progression_delta` appends the following fields after the wallet's `owned` list, in order. They count toward
the nonempty check (a claim alone can flush); counts are capped on both sides and the full delta stays below 64 KB.

| List | Count | Entry |
| --- | --- | --- |
| `granted` | UInt(8), `MaxDeltaGrants` (32) | `key` string, `source` string, `grant` string (empty when absent), `at` UInt(32) |
| `revoked` | UInt(8), `MaxDeltaRevokes` (32) | `key` string, revoking `source` string |
| `claims` | UInt(8), `MaxDeltaClaims` (8) | grant id string, `at` UInt(32) |

The unlock upload uses `PW.Net.Receive`, `who = "any"`, `rate = 0.5`, owner the progression module,
`maxLen = PW.Unlocks.UploadMaxBytes` (`1 + 2 + 384 * (96 + 1) + 2 + 256 * (64 + 1)` = 53,893 bytes).
The receiver rejects invalid versions and out-of-bounds counts without reading past the bound, validates each key
and id, collapses duplicates and retains valid keys for content not installed on this host. An accepted upload
installs the validated sets as the initial state, marks `IsReady` true and refreshes classes. There is no union
with early grants or claims: operations before readiness are refused. New keys at capacity return `full`, without
evicting uploaded keys.

### Pass tier receipts

The client stores up to `MaxPassReceipts` (768) permanent tier ids in `data/privatewar/pass_receipts.json`
(`{ "v": 1, "receipts": { "pass:example:first": true } }`). These ids do not occupy rolling claim slots.
A missing receipt file starts empty; an invalid file or unverified write blocks tier payouts rather than resetting it.

| Message | Direction | Contract |
| --- | --- | --- |
| `pw_unlocks_pass_receipts_upload` | Client to server | Sent after the ordinary unlock upload. Up to six ordered parts of up to 128 ids, accepted only as a complete batch. Each part has a 1-based index and total (UInt(8) each), version UInt(8) (1), count UInt(16), then ids with UInt(8) byte lengths |
| `pw_unlocks_pass_receipt_offer` | Server to owner | At most one outstanding offer per connection, valid for 10 seconds: nonzero nonce UInt(32), then tier id string |
| `pw_unlocks_pass_receipt_ack` | Owner to server | Echoes the nonce and tier id only after saving and reading back the receipt |

A matching, timely acknowledgment consumes the receipt before the server revalidates eligibility and the reward.
A successful payout sends a separate `pw_progression_delta` for the tier, with no rolling claim or unrelated pending
progress. If revalidation fails or the client disconnects after saving but before payout, a retained receipt can
prevent retry on this or another host even though the reward was not delivered.

### Server rules

1. The upload is accepted once per connection (a second one is ignored). The receiver is rate limited (0.5 s) and bounded
   by `PW.Progression.UploadMaxBytes`.
2. Clamping (`sh_storage.lua`): total XP at most `MaxXP` = 1e9 (and 0 or more, not NaN); an XP in a delta at most
   `MaxDeltaXP` = 1e7; at most `MaxWeapons` = 256 weapons (the highest XP are kept); a class name of 1 to
   `MaxClassLength` = 64 bytes; at most `MaxMedals` = 64 medal kinds in a summary. A value out of range counts as 0. A
   forged upload is accepted (the design accepts forgery); only the sizes are bounded.
3. Every XP gain joins the player's pending delta; `FlushInterval` = 10 s and each phase change send it with a batch id
   (a random `session` per connection, `seq` + 1 each time). Nothing is sent when nothing is pending.
4. The match record starts at `PW_MatchStart`: XP gained, the player level at the first XP of the match and each weapon
   level at its first XP.
5. A level change (player or weapon) calls `PW.Loadout.RefreshClasses(ply)`, so a class that became available is
   marked at once (it no longer waits for the next refresh).

### Client view

On a client the checks answer for the local player from the last `pw_progression_levels` (before the first message: the
NW2 level, no weapon levels, `progression.unlockall` from the setting, 5 attachments):

- `PW.Progression.IsUnlocked(ply, kind, id)`, `LockedOptions(ply, weaponId, build)`, `AttachmentLimit(ply, weaponId)` and
  `GetWeaponLevel(ply, weaponClass)` have the same contracts as on the server. `PW.Unlocks` also reads local grants
  and active purchases and asks the shared policy hooks locally.
- `PW.Progression.GetLocalFile() -> PW.ProgressionFile?` is the loaded file (nil before the first load).

### Match summary

`PW.Progression.MatchSummary(ply) -> PW.ProgressionSummary?`: on the server computed for any player; on a client the
last one received (`nil` before the first `POSTMATCH`).

```lua
{
    xp = 1250,                -- XP gained this match
    levelBefore = 3, levelAfter = 4,
    weapons = { { class = "weapon_smg1", before = 2, after = 3 } },   -- only weapons that levelled up, by class
    medals = { { id = "first_blood", count = 1 } },                   -- by id; from PW.Medals.Get(ply)
    mode = "tdm",                                                      -- id of the match's mode ("" without one)
    rested = 800,                                                      -- account XP added by rested XP (included in xp)
    sources = { { id = "kill", count = 12, xp = 1200 } },              -- XP per source, largest first
    unlocks = { "perks:ghost" }                                        -- client only: keys opened since the match started
}
```

`sources` lists the account XP gained per source: the score event id (`count` events, their `xp`),
`PW.Progression.SourceRewards` (`"@rewards"`, claimed reward XP) and `PW.Progression.SourceOther` (`"@other"`, any other
`AddXP` call); ids starting with `@` are never score events. The list is sorted by XP (largest first, ties by id);
sources beyond `PW.Progression.MaxSources` fold into `@other`. Source XP excludes the rested bonus. `unlocks` is added by the client from a diff of the open
unlock keys; it is not on the wire, and the server's `MatchSummary` has none.
A player without a match record gets `xp = 0`, both levels equal and no weapons. On receiving the message the client
prints `[PW] match summary: +<xp> XP (rested bonus <r>), level <a> -> <b>, <n> weapon level up(s), <m> medal kind(s),
<u> unlock(s)` and fires the
notification `PW_ProgressionSummary(summary)` (no return value). The postmatch screen is T-7.7.

## Settings

Server scope unless noted, ids `progression.<name>`:

| Name | Type | Default | Range | Meaning |
| --- | --- | --- | --- | --- |
| `unlockall` | bool | false | | Opens every recognized, non-hidden item unless overridden; XP still counts |
| `levelcap` | int | 500 | 1 to 1000 | Player level cap (core plus tail) |
| `weaponlevelcap` | int | 40 | 1 to 1000 | Upper bound of a weapon's level cap (a weapon's cap is its option count bounded 10..this) |
| `matchxp` | float | 9900 | 1 to 1000000 | Player XP of one average match, the account curve unit |
| `weaponmatchxp` | float | 1800 | 1 to 1000000 | Weapon XP of one average match, the weapon curve unit |
| `xpbase` | float | 1000 | 1 to 1000000 | Legacy player curve base, read only for the migration floor |
| `xpexp` | float | 1.2 | 0 to 4 | Legacy player curve exponent, read only for the migration floor |
| `weaponxpbase` | float | 500 | 1 to 1000000 | Legacy weapon curve base, read only for the migration floor |
| `weaponxpexp` | float | 1.1 | 0 to 4 | Legacy weapon curve exponent, read only for the migration floor |
| `xpscale` | float | 1 | 0 to 100 | Multiplier of every XP gain |
| `autounlock` | bool | true | | Automatic unlock levels from weapon stats (T-11.7); read at the next map or reload |
| `pacinglog` | bool | false | | Client scope. Keeps the local pacing log ("Pacing log and simulation"); dev builds keep it regardless |

## Curves

Rebalance steps 2 and 3 (`06-progression.md` d.4, rewritten 2026-11-28; record `changes/done/progression-rebalance.md`).
The settings `maxlevel` and `maxweaponlevel` are removed: they were archived ConVars, so an install updated from an
older version would have kept 55 and 30 and silently clamped the new caps; the caps live in `levelcap` and
`weaponlevelcap`. Costs are expressed in match-equivalents times `matchxp` (account) or `weaponmatchxp` (weapon), so the
curves survive a change of the XP per match. Both layers start at level 1 with 0 XP; the XP keeps counting past the cap
and the bar is full. The runtime and the pacing simulation share the same functions (`_SimAccountSteps`,
`_SimWeaponSteps`, `_SimXpCosts`, `_SimLevelOfCosts`), so they cannot drift.

- Account: one visible counter `1..levelcap` (500). A content-driven core whose matches per level rise smoothly from
  0.5 to 2 and always sum to about 120 matches (at least 96 levels; the core grows with the installed content without
  getting slower per level), then a flat tail of 1.5 matches per level.
  `PW.Progression.GetCoreLevels() -> integer` gives the core length of this realm (96 before the first automatic unlock
  run).
- Weapon: a per-weapon cap, `PW.Progression.GetWeaponCap(weaponClass) -> integer` (the option count bounded to
  10..`weaponlevelcap` (40); 10 without a result), and a front-loaded track of about 20 matches (the first step at most
  one match, flat to level 10, then smoothly slower).
- Existing players: the legacy curve (`floor(base * L ^ exponent)` with `xpbase`, `xpexp`, `weaponxpbase`,
  `weaponxpexp`, caps 55 and 30) is used only to compute `floor` of a save written before the rebalance, so a level is the
  maximum of the new level and the floor. No level is lost; unlocks are never taken back.
- Level calling cards: `level_20`, `level_40` and `level_55` keep their ids and open at 20 %, 40 % and the end of the
  core (`Unlock = { core = share }`, "References and curation").

## Rested XP

Rebalance step 3b (`06-progression.md` d.10; record Q22 and Q23). Pure rules in `sh_rested.lua`
(`PW.Progression._CheckRested`, `_RestedAccrue`, `_RestedBonus`, `_RestedMatches`).

- The pool is a local, forgeable client value in units of `PW.Progression.RestedUnit` (1000 = one match-equivalent, the
  host's `matchxp`). It accrues `PW.Progression.RestedPerDay` (0.5) match per real day since the last play (`seen`, the
  time the client stamps on every applied delta), up to `PW.Progression.RestedCap` (4) matches. The wall clock is
  untrusted: a clock set back accrues nothing and resyncs `seen`, a jump forward is bounded by the cap.
- While the pool lasts, the account XP of a gain is doubled: the bonus is the smaller of the gain and the pool in XP, and
  it drains the pool (`_RestedBonus(pool, gain, matchXp) -> bonus, drain`). The server applies it in `AddXP`, sends the
  drain in the 10 s delta and the bonus in the summary (`summary.rested`; the bonus is included in `summary.xp`).
- **Pending maintainer confirmation:** weapon XP and claimed reward XP (`SourceRewards`) are not doubled, because the
  pool is measured in account match-equivalents. The record's text says only that the XP of matches played while the
  pool lasts is doubled.
- `PW.Progression.SourceRewards` (`"@rewards"`) and `SourceOther` (`"@other"`) are the non-score summary sources.

## HUD

`hud/progression.lua` (order 15, phases `PREMATCH`, `LIVE`, `POSTMATCH`): a thin full-width XP bar along the bottom edge
of the screen, the shown level at its left end and the next level at its right end (`MAX` at the cap), from the local
player's NW2 values. The fill eases toward the new value and wraps through full on a level-up. A higher player level in
a `pw_progression_levels` message than in the previous one queues a LEVEL UP popup; the first message after joining is
only the baseline. Details: `ui.md`, "Bottom XP bar and LEVEL UP (element `progression`)".

The server sends no message of its own for `PW_ProgressionLevelUp` (it is a server notification only); the HUD uses
`pw_progression_levels`, which the server sends to the owner on every level change and after the join upload. The
client reads the last decoded message from `PW.Progression._Local.levels` (a new table per message).

## Wallet (T-4.12)

Source: `design/06-progression.md` d.6. The meta currency and the purchased items are part of the state, the client file
and the deltas (code: `sh_wallet.lua` pure, `sv_wallet.lua` server). The economy module (`economy.md`) earns, sells and
rotates; progression only keeps the numbers safe.

- State and file: `currency` (a whole number) and `owned` (a set of keys `"<kind>:<id>"`; a camo is
  `"camos:<weapon>:<option>"`; in the file a sorted list). The file version is 2; a v1 file (no fields) loads with 0
  currency and nothing owned.
- Clamping: a currency outside 0 to `MaxCurrency` (1e9), NaN or not a number is 0, fractions are floored (also in
  `SetState` and the upload); an owned key must match `^%l[%l_]*:[%w_%-%.:]+$`, at most `MaxKeyLength` (96) bytes, at
  most `MaxOwned` (256) keys (the first ones in key order). A delta bounds `earned` and `spent` by `MaxDeltaCurrency` (1e7).
- Delta: `earned`, `spent` and `owned` join the pending delta; the client applies
  `currency = clamp(currency + earned - spent, 0, MaxCurrency)` and the union of `owned`, idempotent per batch id.
- Wire: the upload gains `currency` UInt(32) and `owned` (`count` UInt(16), `count` x key string); the delta gains
  `earned` UInt(32), `spent` UInt(32) and `owned`. `UploadMaxBytes` includes them (below 65536).

| Function | Contract |
| --- | --- |
| `PW.Progression.GetCurrency(ply) -> number` | Server: the session currency. Client: the local file (0 before it loads) |
| `PW.Progression.AddCurrency(ply, amount)` | Server. Adds a whole amount of 1 or more (capped at `MaxCurrency`); joins the next delta |
| `PW.Progression.SpendCurrency(ply, amount) -> boolean` | Server. False and nothing taken for a non-whole, non-positive or too large amount |
| `PW.Progression.GrantOwned(ply, keys) -> integer` | Server. Marks keys owned; returns how many were new; joins the next delta |
| `PW.Progression.IsOwned(ply, key) -> boolean` | Shared (a client answers for the local player) |
| `PW.Progression.Flush(ply)` | Server. Sends the pending delta now |

Wallet ownership is purchases only. While economy is active, purchases and the price-only rule participate in the
[unlock decision](#decision-order); disabling economy ignores both, but grants and the remaining sources still apply.
Higher-priority rules, including Hidden and overrides, still apply to purchased items.

## Pacing log and simulation (rebalance step 1)

Source: `design/06-progression.md` d.4 ("Measurement first"), record `changes/done/progression-rebalance.md` step 1
(Q4, Q5). Files: `sh_pacing.lua` (pure records and the recorder), `cl_pacing.lua` (client glue), `sh_simulate.lua`,
`sh_simulate_plan.lua`, `sh_simulate_run.lua` (pure simulation), `sv_pacing.lua` (dev command); types
`lua/privatewar/types/progression_pacing.lua` and `progression_simulate.lua`. Since steps 2 and 3 the runtime uses the
rebalance model ("Curves"); `SimModels.current` keeps the pre-rebalance numbers for comparison.

### Pacing log

The client writes `data/privatewar/pacing.json` (`PW.Progression.PacingPath`) when the game is a dev build (the
`privatewar-dev` addon's `privatewar_dev/profile_stats.lua` exists in the Lua search path) or the client setting
`progression.pacinglog` is on. It is a local file and is never sent anywhere; the recorder has no network edge.

```json
{ "v": 1,
  "sessions": [ { "id": 1764300000, "started": 1764300000, "updated": 1764303600, "ended": true, "matches": 5,
    "xp": 48000, "unlocks": 4, "levelStart": 12, "level": 15, "phase": "POSTMATCH", "map": "gm_construct",
    "inMatch": false } ],
  "matches": [ { "at": 1764300700, "session": 1764300000, "seconds": 598, "mode": "tdm", "map": "gm_construct",
    "result": "win", "xp": 9800, "rested": 0, "levelBefore": 12, "levelAfter": 13,
    "weapons": [ { "class": "weapon_smg1", "xp": 3100, "before": 4, "after": 5 } ],
    "unlocks": [ "perks:ghost" ], "unlockCount": 1 } ] }
```

- A match record is written when `pw_progression_summary` arrives: account XP, the rested bonus (`rested`, included in
  `xp`) and levels from the summary, weapon XP
  summed from the deltas since `LIVE`, the length of `LIVE` in seconds, the mode from the summary, the map, the result
  (`win`, `loss`, `draw`, `none`, from the match rules' result globals) and the unlock keys open at the summary but not
  at `LIVE` (weapons, curated attachments, perks, streaks, equipment, wildcards).
- A session starts at `InitPostEntity`; a map load continues the last session when it was updated at most
  `PacingSessionGap` (600) seconds ago. Each phase change records the quit point (`phase`, `map`, `inMatch`); a clean
  shutdown sets `ended`.
- Caps: `PacingMaxMatches` (200) and `PacingMaxSessions` (100), oldest dropped first; per match at most
  `PacingMaxWeapons` (16) weapons by XP and `PacingMaxUnlocks` (64) unlock keys (`unlockCount` keeps the total).
  A missing or malformed file reads as empty.

### Challenge track notifications

The weekly challenge set is the `weekly` track. The server sends the same weekly state, progress and delta
messages as before, and keeps the same `challenge:<week>:<instance>` and `challenge:<week>:bonus` grant IDs.
`PW.Challenges.GetWeek`, `GetActive` and `GetProgress` still refer to the weekly set.

`PW_ChallengeProgress(ply, id, objective, value, target, trackKey)`,
`PW_ChallengeCompleted(ply, id, weekLabel, trackKey)` and `PW_ChallengeBonus(ply, weekLabel, trackKey)` append the track
key. Progress and completion can now come from `weekly` or `pass:<passId>`; the built-in pass tracks have no set
bonus. Weekly-only listeners must require `trackKey == "weekly"`. Listeners that handle all tracks should include
`trackKey` when identifying a challenge, since instance ids can overlap. Pass tracks use their own storage and wire
messages, not `challenges.json` or its weekly messages.

### Simulation

| Function | Contract |
| --- | --- |
| `PW.Progression.Simulate(model, opts) -> PW.SimResult` | Shared, pure. Account level, the chosen weapon's level and cap, and the open weapons, perks, streaks, equipment and options after `opts.matches` matches (all with the chosen weapon). `opts`: `matches`, `xpPerMatch` (default 9 900), `weaponXpPerMatch` (current model, default 1 800), `content`, `weapon` |
| `PW.Progression.SimulatePlan(model, content) -> PW.SimPlan` | Shared, pure. Account level of every unlock and the matches per level step |
| `PW.Progression.SimulateOptions(model, weapon) -> PW.SimOptionPlan` | Shared, pure. Weapon levels of the weapon's options, their slots and the matches per weapon level step |
| `PW.Progression.SimModels` | `current` (the curves in force and the 2026-11-07 spread) and `rebalance` (the approved model) |

`PW.SimContent` is `{ categories = { [category] = PW.SimWeapon[] (weakest first) }, extras = { perks = { level, ... },
streaks = ..., equipment = ... } }`; a weapon is `{ id, starter?, level?, slots = { options per slot }, optionLevels? }`
(`level` and `optionLevels` are the current levels, used by the current model).

The rebalance model: a core of `max(96, 1 + placed unlocks)` levels whose matches per level rise smoothly from 0.5 to 2
and always sum to 120 (up to about 240 core levels, where every level already costs 0.5); a tail of 1.5 matches per
level to 500. Per category K = 5 weapons evenly across the ranking (weakest and strongest included) plus starters are
core, 1-2 per category open at the start, the rest in the tail; perks, streaks and equipment are core; placed core
unlocks are interleaved across groups, at most one per level. Weapon cap = option count bounded 10..40; the track
takes 20 matches (first step at most one match, flat to level 10, then up to three times slower); options open
round-robin across slots from weapon level 2, at most `ceil(options / (cap - 1))` per level.

Server command `pw_progression_simulate [xp per match] [weapon xp per match] [weapon class]` (privilege
`pw_progression_debug`, default `superadmin`; the server console always may) prints both models at N = 10, 40, 120
and 300 matches for the installed content; without a class it reports the weapon with the most options.
