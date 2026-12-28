# Player overrides API

Status: implemented after scoped GLuaTest RED; generic API frozen by the orchestrator.
Generic optional module `player_overrides`; types `lua/privatewar/types/player_overrides.lua`.

- Question `PW_PlayerOverrides(ply) -> PW.PlayerOverrideProfile?`: finite positive `maxHealth`,
  `spawnHealth` (at most maxHealth), `walkSpeedMult`, `runSpeedMult`; omitted fields are ordinary.
  Standard first-non-nil dispatch, active mode last. Validate the entire profile before mutation.
- `PW.PlayerOverrides.Refresh(ply) -> boolean, string?`: apply relative to ordinary baseline, never
  multiply already-modified speeds. A living refresh never heals or refills current health.
- `PW.PlayerOverrides.Release(ply) -> boolean`: restore baseline maximum and walk/run; clamp living
  current health down to restored maximum, never increase it. Dead release never revives. Returns
  false when no override was held. With no provider, match override or speed modifier, the baseline is restored.
- `PW_PlayerSpawned(ply)` is a synchronous notification from `PW.MatchRules.Spawn`, **after** ordinary
  engine spawn initialization/loadout, before that public spawn call returns. Capture ordinary
  maximum/current health and walk/run once per new life before overrides; apply spawnHealth once.
  A new life replaces the old baseline even without a prior Release; never restore old-life current HP.
  No timer or one-tick 100-versus-400 HP window is allowed. External engine-spawn paths require a
  separately agreed owner integration, not a competing PlayerSpawn hook.
- Match end/abort releases all held overrides; next-round preparation commits roles before spawning.
  No saved class/operator setting, jump or damage value is modified.
- Model appearance stays owned by operators: `PW_PlayerModelOverride`, `PW.Operators.Refresh`
  ([operators](operators.md)). No competing PlayerSetModel hook or private-store access.

The Infection provider supplies max/spawn health 400, walk/run multipliers 1.15 for either actor type.
Jump and stock `weapon_fists` damage remain unchanged. These are role rules, never bot-only bonuses.
Tests: `player_overrides.lua`, `infection_presentation.lua`; no runtime/model availability pass is implied.

## Match health and movement

These are independent `match` settings, editable in Custom Game and opted in for weapon playlists:

| Setting | Default | Effect |
| --- | --- | --- |
| `player_overrides.maxhealth` | `0` | Integer 0–1000. Zero keeps mode health. A positive value sets both maximum and spawn health for a new life |
| `player_overrides.speedscale` | `1` | Multiplies ordinary walk and run speeds by 0.1–3, alongside role, perk and temporary multipliers |
| `health_regen.enabled` | `true` | Allows passive recovery. Turning this off does not disable a stim |
| `movement.stamina` | `false` | Enables the LIVE sprint limit for humans and bots |

Health and speed settings are captured after base spawn in `PREMATCH` or `LIVE`. A refresh after release cannot
reacquire the outgoing match settings. Playlist authors relying on the post-spawn signal should include
`match_rules` in `RequiredModules`.

The movement module allows three seconds of sprint. After a one-second pause it recovers one second of sprint
per second, up to three. An exhausted runner needs one second of reserve to resume. Jumping blocks sprint until
half a second after landing. The server accounts for input in `SetupMove`; the client uses `pw_sprint_blocked`
for prediction without spending stamina again. A block removes `IN_SPEED` and caps both movement speeds without
raising a tighter cap.

## Ordinary perk movement and falls

The cached `PW.Stat(ply, "move_speed", 1)` composes with the role's walk/run multipliers,
relative to the same ordinary baseline. `PW_PlayerStatsChanged(ply)` refreshes this owner
after perk recompute/removal; it never applies spawn health again or multiplies current speeds.
`PW.PlayerOverrides.MoveSource(ply, id, mult?)` sets or removes an owner-local temporary walk/run multiplier
and calls `Refresh`. Sources are weak-keyed by player and dropped on `PlayerSpawn`, disconnect and match end.
`_SpeedFactor(sources)` multiplies the finite positive values in sorted id order; missing or empty sources give 1.
Ordinary baseline, role modifier, match scale, cached stat and temporary factor multiply together.
Refreshing a source cannot reapply spawn health.
Jump, crouch, slide and special ADS movement are not independently modified.

Spawn ordering is synchronous: the owner's `PlayerSpawn` engine hook releases any prior-life
override and marks ordinary base initialization in progress. Only the stat-change notification
is deferred during that stage; public midlife `Refresh` keeps its existing behavior.
`PW_PlayerSpawned` clears the stage, captures the completed ordinary baseline, and applies the
final cached perk/role product once. Loadout notifications may occur inside base `PlayerLoadout`
and may recompute more than once; they must not capture or scale the in-progress baseline.
No timer, repeated loadout grant or gamemode-function wrapper is used. Tests include controlled
native ordinary/perk lives and a further respawn while the old override is still owned.

The owner also consumes `fall_damage` once in `GetFallDamage`. The question
`PW_FallDamageBaseline(ply, speed) -> number?` can supply an ordinary numeric baseline;
otherwise the gamemode's ordinary `GetFallDamage` method supplies it. With identity multiplier,
the hook returns nil and leaves ordinary fall processing untouched. No extra damage event,
physics mutation or navigation exception is introduced.
