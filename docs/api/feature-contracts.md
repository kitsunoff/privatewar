# Approved feature contracts: S&D detection, scheduled playlists and bot chatter

Status: approved design/API revision, 2026-11-11; **game/native verification pending**.
Explicit user approval covers these design changes and the playlist JSON mandatory-test replacement only.
This file supersedes conflicting legacy descriptions in `map.md`, `modes.md`, `ui.md` and `core.md` for these
features. Unmentioned APIs, gameplay, validation, privilege and mandatory tests are unchanged.

## S&D map eligibility and activation

Sources: `design/02-modes.md` d.10, `design/03-mapdata.md` d.10. Owner: mapdata stores/queries opaque generated
mode data; S&D detection/validation owns its geometry. No generic objective fallback is introduced.

### Public seam (implemented; game verification pending)

- `PW.Map.ModeFits(mode, mapName) -> boolean, string?, string?` preserves the existing first two returns.
  The third is `"authored"`, `"provisional"`, `"generated"` or nil when rejected/not applicable. It is an eligibility
  query, **not** a playable-start guarantee. Existing two-return callers remain compatible.
- `PW.Map.GetModeReadiness(modeId) -> state, reason?` is server-only for the current map, with state
  `"pending"`, `"ready"` or `"rejected"`. Pending never permits playable spawning. Rejected carries a nonempty
  player-safe reason. Callers do not inspect a detector's private store.
- `PW.Map.GetModeData(modeId)` retains authored Base lookup and returns generated current-map data only when
  there is no authored entry and detection is ready. It never supplies geometry for an unloaded map.
  Present non-table authored values are invalid, not absent. The first existing authored entry blocks fallback
  even if structurally invalid. Do not mutate any returned table.

Installed-map/junk/enable/dependency checks remain at their normal owners. The S&D-specific exception follows
the resolved Base chain to `snd`, not a name substring and not every `round_base` child. For unloaded maps:
structurally valid authored data first; absent authored data plus `de_` gives provisional eligibility; invalid
authored data rejects. On the loaded map pending may remain selectable but start waits; rejection is not a
validated candidate. Replicate the same classification/reason to clients, including late joins.

Every route (Custom, playlist, normal/privileged vote pick, same-map start, pending-map restore, rotation) uses
this policy. After load, before PREMATCH can produce playable bodies, resolve readiness and run S&D activation
checks. A detector/activation error cancels the pending start/rotation, removes owned transient state and returns
to LOBBY on the loaded map with a player-visible reason and a usable picker. No retry, same-mode repeat,
unrelated-mode substitution or automatic nav generation. A later explicit attempt may redetect; no disk failure
cache. Runtime failure evidence is not permanent map eligibility metadata.

### Detection rules

1. Capture entities only after InitPostEntity; after reload rebuild once from current entities/nav readiness.
   During nav generation readiness is pending, never ready. Keep the final activation guard at every start.
   If `func_bomb_target` needs an inert server SENT, register before entity creation only if no foreign class owns
   it; do not detour or overwrite that class. Missing/unsafe source data rejects with a reason.
2. Use `info_player_terrorist` for side 1 and `info_player_counterterrorist` for side 2. Filter nonfinite/out-of-world,
   unsupported ground, standing-hull blocked and unreachable positions; finite yaw is required. At least one safe
   spawn per side, even for human-only play; navmesh is mandatory. Never merge generic/nav spawn fallback into
   these pools. Existing side swaps use these side indices, not persistent cohorts.
3. Targets supply finite, ordered **world** AABBs and targetnames. A nonempty targetname forms one group by exact
   string equality. Never merge different named groups by proximity. Unnamed targets form connected components
   using AABB minimum Euclidean separation <= 128 units (touch/overlap = 0). Compute gaps on x/y/z, then their
   Euclidean norm; this includes vertical separation, not only XY. An unnamed component adjacent to any named
   group is ambiguous and rejects rather than guessing membership. Named groups may contain disjoint brushes:
   targetname, not proximity, determines their membership. Reject a result other than two groups, and reject
   geometry that cannot yield two safe unambiguous plant volumes at activation (including overlapping sites).
   This conservative rejection is a technical ambiguity rule, not a guarantee that all CS ports are supported.
4. Sort the two groups by union-AABB center `(x, y, z)` lexicographically; tie-break by union bounds, then targetname.
   Indistinguishable keys reject. Assign A then B; enumeration order and randomness cannot change labels. Labels may
   differ from CS. No dependency on nav place names, entity index or MapCreationID ordering.
5. Generate the existing S&D shape: exactly two `{ id, pos, radius, above, below, approach }` sites, `bomb` and
   `spawns[1]`, `spawns[2]`. Finite positive radius, nonnegative vertical extents; safe grounded/hull-clear plant
   and approach points inside each cylinder, safe attacker-side initial/recovery bomb point. Approximate cylinders
   need not reproduce brushes. Validate with `PW.SND.Validate` plus current-world ground/hull/LOS and mutual
   **directed** nav reachability among usable spawn/site/bomb points. Never substitute undirected connectivity.
   Bound search work and reject exhaustion; exact geometric sampling/caps are implementation details to document
   and test, not grounds to bypass safety or invent valid points.

Generated tables live only in the current-map owner, not registries/disk; invalidate on cleanup/reload, rebuild
before reuse and never retain stale entity/nav handles. Public site snapshot: match/map generation, serial and
exactly two stable ids/positions; finite coordinates, bounded ids and stale/malformed rejection, reset on cleanup
and new generation. Extend the authoritative S&D snapshot to carry these fields before HUD consumption; no client
geometry submission. Public sites do not authorize disclosure of carrier/drop/enemy information: existing
recipient-specific `pw_snd_state` visibility and restricted spectator rules remain mandatory.

## Lua playlists and availability

Sources: `design/02-modes.md` d.2–3, d.9. Owner: playlists; vote/core/lobby consume its public state.
The old JSON contract and JSON-specific mandatory tests are explicitly superseded, not silently waived.

### Definition and normalization

- Kind `playlists/`, `PLAYLIST`, `Subscribe = "never"`; `Name` remains required string. `Modes` must accept table
  **or function**, so remove the old table-only Required constraint and validate the union in playlists.
- `Modes = table<string, number> | function(self) -> table<string, number>`;
  `Maps = string[] | function(self) -> string[]? | nil`;
  `Settings = table<string, any> | function(self) -> table<string, any>? | nil`.
  Functions run server-side once per definition per startup, with no client arguments, after registries/settings
  and required content are ready. Resolve in Modes, Maps, Settings order, copy and run ordinary Normalize validation.
  Absent Maps still means curated fitting maps; absent Settings becomes `{}`. Exceptions/invalid outputs reject
  only that entry with a readable log. No function serialization, repeated sampling evaluation or uptime dependency.
- `PW.Playlist.Normalize(resolvedData, facts?)` remains pure and applies all existing name/id/weight/map/settings
  constraints. `PW.Playlist.Resolve(definition, facts?) -> data?, reason?` runs startup resolvers and Normalize.
  Keep the source definition associated server-side for its availability method; never lose it by copying only data.
- Optional static `PLAYLIST.Description` is author-owned plain UTF-8 text, at most 256 bytes, without control
  characters. Wrong types, malformed UTF-8, controls and oversized input reject only that definition. Trim outer
  whitespace; absent/empty/blank text uses the generated mode/map summary. Copy it through Resolve and the server
  entry; transmit it in the existing bounded `summary` string, not a new field or unbounded message. A leading
  `#localization.key` is translated client-side using `language.GetPhrase`, like other UI descriptions.
- `PLAYLIST:IsActive(nowUTC: number) -> boolean, number?`: host UTC Unix seconds. Absent method = true, nil.
  Nonboolean first return or exception = inactive, unknown boundary, invalid evaluation; log the failure without
  disabling other entries. Retained expiry entitlement cannot bypass an invalid evaluation. A valid false result
  represents ordinary inactivity; an invalid next-change alone does not invalidate a boolean result.
  Next-change must be finite and strictly greater than now, otherwise unknown, without changing a valid first return.
  Active means next end; inactive means next start. No guessed boundary, required-content or entitlement rule.
  Author checks installed content in this method; normal enabled-mode/map/settings validation is independent.
  For the same definition/version, UTC time and installed content, the result is deterministic and independent
  of selection/uptime. Different host clocks/content versions need not agree; no online service is required.
- Resolved pools/settings remain stable for the session. No new public hot-reload/reevaluation contract is approved;
  dependent explicit-reload behavior must be settled before adding it. Weighted sampling and vote exclusions remain.
- `FromJson`, `ToJson`, `FileId`, `LoadDir`, `Save`, playlist `Version` and `DataDir` are removed, not compatibility
  wrappers. `GetList`/`Get` expose only enabled, validated Lua entries (`source = "lua"`). Never scan, read, write,
  migrate, delete or rewrite user playlist JSON; leave files byte-for-byte untouched. Other JSON storage is unchanged.

### Time and state machine

`PW.Playlist.RefreshAvailability(nowUTC)` evaluates only outside PREMATCH/LIVE/POSTMATCH; those phases are the
running-match interval for this contract, including intermissions. Poll at least every 60 seconds in LOBBY/VOTE
and at startup; a known-boundary timer may supplement but never replace unknown-boundary polling. Reevaluate
only outside the running-match interval even when startup is restoring an accepted pending start. Startup data
resolution may run then, but availability evaluation waits until the next non-match boundary. Reevaluate
immediately after match completion, before the core chooses vote/rotation. No missed-transition replay. On clock
jumps use the next actual UTC sample (forward skips missed intervals, backward recomputes current availability);
neither replay nor match-time predicate calls. The 60-second bound assumes a responsive process/accurate host clock.

Selection/start requests require ordinary permission/phase validation plus current availability or the selected
entry's retained entitlement, never a failed predicate evaluation. A new inactive entry cannot be selected.
A playlist selected while active remains
selected/visible after expiry and has one post-expiry start in the same lobby; selecting Custom or another entry
clears it. Reselecting the same expired entry cannot replenish it. Expiry of a playlist not selected grants nothing.
`Pick(id)` retains its sampling return type; actual selection is `SetActive(id) -> boolean, string?`, enforcing these rules
as well, rather than merely writing a ConVar. Custom is still the empty id. All server/net selection paths use that boundary.

Reserve/consume the one-shot entitlement only when the normal start request is accepted. Carry that accepted
attempt through pending map state, bound to the existing pending map/count/age/version validity checks and target
playlist/mode/map; it is not a reusable archived flag. Rejected preflight consumes nothing. An accepted attempt
that fails activation returns to lobby and does not refund an expired entitlement. Restart never restores an idle
lobby entitlement; pending-start continuation is the narrow existing one-shot map-change path, not generic recovery.
An expired selected playlist may stay visible without entitlement but Start must reject it. `pw_playlist_active`
alone is never proof of entitlement; an archived inactive id cannot resurrect permission.

A match starting while active or using the one-shot grant finishes normally. Fresh post-match availability false
returns to LOBBY, never automatic rotation. During VOTE refresh within 60 seconds and immediately before accepting
the result/privileged launch. Expiry cancels to LOBBY without starting another match; a vote does not use the lobby
one-shot grant. This overrides legacy empty-vote/same-mode-repeat paths when availability or S&D validation fails.

### Public state and UI integration

`PW.Playlist.GetAvailability(id) -> { active: boolean, valid: boolean, nextChange?: number }?` and
`PW.Playlist.GetSelection() -> { id: string, retained: boolean, canStart: boolean }` are server-owned cached queries;
they do not evaluate predicates. Selection canStart is availability/entitlement only, not a promise of map validity.
Clients consume authoritative list snapshots, not local clocks/predicates. Extend `pw_playlist_list` with a
versioned bounded explicit-field payload: serial, sampled UTC time, selected id, selection retained/canStart,
per-entry id/name/summary/fill/active/valid/optional nextChange and receiver canPick. No Lua/functions/profiles on wire.
Broadcast changed availability/selection to all humans, support initial request and late join, discard stale or
malformed snapshots. Request phases include VOTE; pick/start retain LOBBY-only privileges/rate/length checks.
Start refusals and activation failures must reach the UI, not just logs; no new unvalidated client commands.

Model all concurrent active entries, retained selection even when expired, upcoming entries only with known start
`0 < nextChange - now <= 48 * 3600`, and Custom last. Active known end shows countdown; unknown is not zero.
The lobby card keeps its description separate from its timer. Show a compact rectangular bottom-right timer chip
on both collapsed and expanded playlist cards; reserve its own row so it cannot cover title, description, tags,
bot-fill footer or lock/NEW badges. Custom has no timer. Format rounded-up minutes as `1m`, `1h 0m`, or
`1d 11h 50m`, never a total-minute value such as `2150m`. Direction, unknown start/end, invalid availability and
elapsed-boundary wording use registered `pw.playlist.*` language phrases. Use authoritative `sampledAt`, not a
client UTC clock or predicate; an elapsed boundary says updating, never negative time or invented availability.
Fit translated text at layout time to the chip width; clamp its rectangle within narrow cards.
Do not invent exact calendars, shipped compositions, biweekly anchors or annual/leap-day author policies.
Ordering/visual treatment among playlist cards and concrete wire encoding/version constants remain integration
details to freeze with their implementation; this file fixes required state and validation, not an invented codec.

Implemented codec of `pw_playlist_list` (`modules/playlists/shared.lua`): version `UInt(8)` = 1, serial `UInt(32)`,
`sampledAt` double, count `UInt(8)` (at most 128 entries); per entry id, name, summary `String`, fill `UInt(8)`,
active, valid and has-next `Bool`, then the `nextChange` double when present; then the selected id `String` and
canPick, retained, canStart `Bool`. Clients reject a summary over 256 bytes, a name over 64 bytes and stale serials.
Refusals and activation failures reach the UI as the server-to-client `pw_playlist_error` (one `String`, at most
256 bytes; broadcast as `Returned to lobby: <reason>` when a started playlist fails). Request handlers:
`pw_playlist_request` (any player; `LOBBY`, `PREMATCH`, `VOTE`; rate 4; `maxLen` 16), `pw_playlist_pick` and
`pw_playlist_start` (privilege `pw.match.start`; `LOBBY`; rate 4 and 2; `maxLen` 256).

## Optional Lambda content boundary

Sources: `design/06-progression.md` d.7, `design/12-audio.md` d.1–3. PW owns chatter decisions/lifecycle and the
adapter consumes installed data only. No addon-specific entity method is a Player API; no code/assets are copied.

- Core events are idle, enemy spotted, kill, death. Use normal perceived contact transitions (not every perception
  tick) and authoritative confirmed kill/death events, once per current-life event. No event creates new bot knowledge.
  Idle/spotted/kill require a living admitted bot during LIVE; death may use the just-ended admitted life once.
- Identity/profile selection stays stable across respawns, with unique safe names and built-in fallback for absent
  addon/content/profile. Missing client sound falls back locally or stays silent; never auto-download/distribute.
  Additional user approval (2026-11-11): choose voice and text profiles independently and retain both throughout
  the bot's connected lifetime, including respawns. Do not require shared profile ids, a coupled index/random draw
  or a personal-profile name/voice/text bundle. Life-event flags may reset without reselecting profiles.
- The server setting `voice.mode` applies to both native human voice and installed bot voice. `Proximity` (default)
  uses spatial playback within 1800 units inclusive. `All Lobby` is nonspatial and includes opponents. Common chat
  remains visible to ordinary chat recipients; no hidden enemy coordinates or team/dead-chat channel is introduced.
- Text is bounded plain UTF-8; reject control/command injection and unsafe paths. No RunString, executable
  placeholders, shell, URLs fetched as assets or path traversal. Do not add semantic/toxicity/identity filtering
  for installed lists; built-in-name restrictions remain confined to built-in content.
- Apply finite per-bot and global cooldowns and concurrent-voice caps, bounded queues and no catch-up burst.
  Stop/release owned playback/queued events on disconnect, match end, disable and reload; death gets only its
  permitted one-shot reaction, not stale idle/combat messages. Do not read foreign private stores or scan content
  in hot loops. Clients cannot select arbitrary paths/text or forge bot events.

### Approved defaults and optional settings

Additional explicit user approval (2026-11-11), not defaults inferred from Lambda:

| Setting | Scope | Approved default | Meaning |
| --- | --- | --- | --- |
| `bots_chatter.enabled` | server | `false` | Integration is opt-in |
| `bots_chatter.voice` | server | `true` | Bot voice when integration is enabled |
| `bots_chatter.chat` | server | `true` | Common chat when integration is enabled |
| `bots_chatter.interval` | server | `20` seconds | Minimum per-bot chatter interval |
| `bots_chatter.speakers` | server | `2` | Concurrent voice limit |

The module also has the client setting `bots_chatter.volume` (float 0 to 1, default 1; 0 mutes). Server
`PW.BotChatter.PickName(taken, roll) -> string?` supplies an installed name while enabled; the bots manager tries it
before its built-in names. Voice playback uses `pw_bot_voice` (server to client: bot `Entity`, path `String`, death
`Bool`, trailing elapsed seconds `Float`, absent means zero) and `pw_bot_voice_stop` (`Bool` all, else followed
by the bot `Entity`). All Lobby broadcasts once. Proximity sends only to in-range listeners, checking for new
listeners every 0.2 seconds during the bounded lease. Each listener gets at most one start per phrase and seeks
past elapsed audio; an already finished file stays silent. Clients gate volume and speaker rows on range and mute
throughout playback. A mode change retires current bot playback before a new phrase is admitted, even if the
change and the new phrase arrive between two server ticks. Human voice uses `PlayerCanHearPlayersVoice`
with the same range and spatial policy. The `voice` HUD element replaces the default speaker panel only when
the replacement is available and the player has the HUD enabled.

`PW.Voice.Enabled() -> boolean` reports whether the voice module is active. On the client it owns the speaker
list. A bot playback provider calls `PW.Voice.BotStarted(ply)` when a channel becomes audible and
`PW.Voice.BotEnded(ply)` when it falls silent or stops. Opening a file is not a start. Human voice is tracked
through engine events. `PW.Voice.Speakers(listener, rows) -> boolean` rewrites the caller's reusable player list,
clears obsolete rows and returns whether there are audible speakers. Consumers do not edit playback state.

Optional adjustment controls are allowed; voice/chat true do not bypass enabled=false. These decisions are no
longer blockers. Preserve normal setting validation and immediate owned-playback retirement on disable.

### Approved installed-source inventory

Read-only source inspection: `lua/privatewar/modules/bots_chatter/sv_content.lua` (core addon);
paths below are relative to GMod search roots, not local machine paths. Only installed/mounted content is used:

| Content | Root/path | Search realm and interpretation |
| --- | --- | --- |
| Names | `materials/lambdaplayers/data/names.vmt` | GAME, data list, never execute as code/material |
| Names | `lambdaplayers/customnames.json` | DATA, local data list |
| Additional names | `materials/lambdaplayers/data/customnames/` | GAME, bounded recursive list discovery |
| Common voice | `sound/lambdaplayers/vo/` | GAME, event subdirectories |
| Voice profiles | `sound/lambdaplayers/voiceprofiles/<id>/` | GAME, event subdirectories |
| Common text | `materials/lambdaplayers/data/texttypes/` | GAME, event files |
| Additional text | `materials/lambdaplayers/texttypes/` | GAME, event files |
| Additional text | `lambdaplayers/texttypes/` | DATA, local event files |
| Text profiles | `materials/lambdaplayers/textprofiles/<id>/` | GAME, event files |

Adapter event folders/file prefixes are `idle`, `taunt` (enemy spotted), `kill`, `death`. Data lists use parsed JSON
tables or, for ordinary list files, newline-separated strings; invalid JSON/`.vmt` data does not become executable
content. Discovery does not require Lambda globals/entity methods. The separate sound-path validator also allows
`zetaplayer/custom_vo/vp_` paths, but the inspected discovery code does not enumerate that root: an allowlist entry
alone is not an approved additional content source or a claim of Zeta profile-import support. No arbitrary source
roots, network fetch, workshop distribution or all-version compatibility promise is added. Local Lambda JSON lists
are unrelated to removed PW playlist JSON storage.

### Initial technical safeguards, not separately selected product values

The inspected implementation starts with interval adjustment 5–120 seconds, voice-cap adjustment 1–4, client volume
0–1 (initially 1), a 3-second global gap, a 12-second playback lease and spatial fade distances 200/1800 units.
These are initial configurable/tunable implementation bounds, not additional user-selected numeric requirements.
Likewise finite scan/file/byte budgets, path/text lengths and event-scan cadence are bounded engineering details;
changing them safely does not change the approved 20-second/2-speaker defaults or authorize semantic filtering.

Current template handling supports literal `/keyent/` substitution with a safe event target name, rejects a missing
required target, unresolved keyword/conditional syntax and command-like prefixes rather than executing them.
Safe UTF-8/plain text, path traversal/URL checks and bounded queues/playback are necessary technical protection,
not a toxicity/topic/name blacklist. This minimal handling is an implementation boundary, not approval of a full
Lambda expression language, typing-delay product, personal-profile importer or specially selected template grammar.

No product blocker remains for the defaults, source inventory or independent profile selection above. New source
families, broader import/template features or other product behavior remain unapproved rather than prerequisites
for this minimal integration. Native mounting/playback, independent selection and respawn stability still need
implementation verification; read-only code inspection is not proof of conformance. Announcer/music remains draft.

## Verification boundary

### Integration implementation candidate (2026-11-11)

The integration branch connects these contracts without changing their approved design. Runtime/game verification
is still pending; the following describes the implementation, not a native or human acceptance claim.

- `PW.Match.Start` and vote continuation share a pre-PREMATCH readiness gate for `MapReadiness` modes (currently
  S&D and its descendants). Remote targets use `ModeFits` eligibility, never the loaded map's geometry. On the
  loaded map wait for `IsNavReady()`, consult `GetModeAvailability(modeId)`, then prepare and require
  `GetModeReadiness` to be ready. Rejected sources use `PW.SND.RetryMap(modeId)` only when `canRetry` permits;
  other initial preparation uses `PW.SND.PrepareMap(modeId)`. A non-retryable rejection never prepares geometry.
  No settings snapshot, playable phase or active next mode is published before this gate passes.
- Successful loaded-map preflight copies the accepted S&D layout, including every mutable vector. The core pins
  an isolated copy on the accepted mode definition **before** entering PREMATCH or notifying its consumers.
  Readiness-only/remote eligibility never creates a pin. Queued continuations carry their isolated checked data
  until acceptance; a rejected or cancelled continuation discards it without modifying a mode.
- PREMATCH is already the accepted match for reload semantics (`01-extensibility.md` d.12). Its mode and resolved
  Base chain stay the old definitions; S&D Start/Cleanup traverse that chain, not the current registry. At LIVE,
  S&D structurally validates and world-checks the pinned map, without rerunning PrepareMap, consulting current
  authored/generated stores or substituting newly loaded geometry. A newly unsafe world still aborts normally.
  The spectator owner comes from the match dependency snapshot, not a fresh module lookup.
- Owner cleanup retires the pin on PREMATCH cancellation/timeout/dependency failure, match completion or abort.
  It is idempotent even if MODE:Start never ran or MODE:Cleanup already retired it. The next start resolves the
  current definition and performs fresh preflight; a removed child cannot reuse its former pin. No geometry is
  persisted in pending-match JSON: the destination map validates and pins its own layout before PREMATCH.
- A pending readiness request stays in its original LOBBY/VOTE phase, with one fixed mode/map and no timer-driven
  repeat or new vote resolution. A second start is refused. Think checks readiness; 120 monotonic seconds is an
  initial technical timeout, not a new calendar/product rule. Abort, changed map/mode or a preparation error ends
  that request. Rejected geometry is not retried by the request; a later explicit request may prepare it again.
- Queued playlist starts restore their preflight reservation immediately and resume the original sampled pair,
  rechecking availability and selection identity/version before reserving again. Replacement cancels the queued
  launch. Rejected preflight preserves an existing lobby grant; accepted activation failures never refund it.
  A waiting VOTE rechecks availability at launch and cannot use that lobby grant.
- A validated pending file is deleted once before waiting, as before. Its original version/map/count/age guards
  remain unchanged. Pending team application is notified only after successful PREMATCH entry. An accepted pending
  playlist continuation suppresses availability predicates throughout its wait, including startup polling in
  LOBBY; rejection clears the continuation without granting expired permission.
- Failures retain a bounded player-safe `GetAbortReason()` and publish the notification
  `PW_MatchStartRefused(reason)` (no return value). Lobby sends `pw_lobby_error`: one server-owned UTF-8 string,
  at most 256 bytes, no control characters. Clients reject oversized/malformed payloads and display a notification
  and chat reason. Normal lobby requests replay the last failure for late joins; existing request privilege,
  phase, rate and length validation remains in force. No new client-to-server message or path is introduced.
- Implementation details of the S&D seam (code as of this revision):
  - Provisional eligibility also requires the mode's `MODE:MapCandidate(mapName)` to answer `true` (S&D: a `de_`
    map that `PW.MapList.IsJunk` does not reject); `MODE.MapReadiness = true` opts a mode into the preflight.
  - Server writers `PW.Map.SetModeReadiness(modeId, state, reason?, source?)` (reason without control characters,
    at most 256 bytes) and `PW.Map.SetGeneratedModeData(modeId, data?)`; server `PW.Map.IsNavReady()`.
    Replication: Global2 strings `pw_map_ready:state:<modeId>`, `pw_map_ready:reason:<modeId>`,
    `pw_map_ready:source:<modeId>` and the Global2 bool `pw_map_nav_ready`.
  - Server notification `PW_MapDataInvalidated(reason, cause?)` after generated data and readiness are dropped
    (`InitPostEntity`, `PostCleanupMap`, nav pause, and `PW_RegistriesLoaded` with `cause = "reload"`); the S&D
    owner resets its map check and, outside a reload, aborts an active S&D match.
  - The public sites are not added to `pw_snd_state`: a separate server-to-client message `pw_snd_sites` follows
    each state packet with version `UInt(8)` = 1, generation `UInt(32)`, serial `UInt(32)`, a present `Bool`, then
    two times id `String` (1 to 32 bytes) and `Vector`. Clients accept 73 to 1024 bits and pair it with the state
    of the same generation and serial.
- `snd_start_integration.lua` adds behavior-first cases for direct/pending/vote entry, asynchronous readiness,
  bounded visible errors, exact queued targets, expiry/selection changes, one-shot pending application and
  terminal failure. GLuaTest RED/GREEN has not been observed; engine timing, native spawns, UI/controller, P2P,
  installed maps and Deck performance still require authorized game verification.

### Rejected-map consumer recheck (integration correction)

`ModeFits` remains strict: rejected geometry is not a validated playlist/vote candidate. Lobby consumers preserve
its reason instead of collapsing the multiple returns to a boolean or a generic failure. For an **explicit Custom
request on the loaded map only**, `PW.Lobby._Fits(registries, currentMap)` may additionally return third-result
`true` for a rejected S&D descendant. The first return stays false. Manual picker/model consumers keep that pair
visible, display the rejection and label the action `RECHECK MAP`; they do not silently select a different map.
The fourth result marks a displayed current rejection. If the source denies retry, the card and its reason stay
visible but the card and Start are locked; the fourth result alone never authorizes a start.
Server validation must opt in with `allowRecheck`, after ordinary map installation/id/mode/privilege checks. The
request still runs full core preflight and cannot enter PREMATCH without fresh successful preparation/readiness.
No rejection reset, geometry mutation, remote-map retry or automatic playlist/vote inclusion is authorized.

Consumer/source coordination now uses the implemented public read-only
`PW.Map.GetModeAvailability(modeId, mapName?) -> { fits, reason?, classification?, readiness?, canRetry }`.
It replaces the consumer's former inference from internal ancestry/readiness helpers; malformed authored data
cannot become retryable merely because its readiness is rejected. `PW.SND.RetryMap` is a server-owned explicit
preparation operation limited to LOBBY/VOTE, not a permission or entitlement grant. Core calls it before start
acceptance, behind the existing lobby/vote request privilege, phase, length and rate validation. There is no new
client retry command. Failed preflight preserves an expired lobby grant; accepted pending continuation cannot
regain one. Automatic pools remain strict and do not initiate retries.

The six reported integration failures exposed test-fixture errors: GLuaTest's case-local `expect` was referenced
from a file-level helper, and pending fixtures were older than the required 120-second limit. The correction passes
the case-local assertion function explicitly and validates a fresh pending file before exercising preflight.
Existing assertions and production age checks remain intact. `snd_start_consumers.lua` and the Custom-path case
cover reason propagation and explicit recheck without weakening strict eligibility. These corrections still need
an authorized engine rerun; static gates cannot establish their runtime result.

The subsequent fixture-isolation correction leaves exactly one controlled `ModeFits` stub in the integration
suite, changes its behavior through case state and restores the captured original explicitly in cleanup.
Pre-case and post-suite checks detect process-wide leaks. A dedicated case changes the stub policy, releases it
and verifies real S&D/Domination/Hardpoint rejection on a map with no authored data. Incoming native recovery
and protocol-scoped flash tests are preserved. These regressions are prepared for the next full engine run,
not evidence that it has already passed.

`snd_prematch_pin.lua` covers isolated authored/generated data, the pre-PREMATCH notification boundary, removed
and changed-invalid children during PREMATCH registry retirement, old Base behavior at LIVE, direct/vote/pending
and asynchronous entry, cancelled waits, expiry entitlement and final-world failure, pin cleanup and next-match
refresh. Engine RED/GREEN and native timing remain unobserved for this correction.

TASKS.md defines mandatory additions and the narrow T-2.6 replacement. Existing T-11.12, other objective-mode,
spawn, navgen, pending-map JSON, privilege/network, bot fairness/name and UI cases are retained unchanged.
This document supplies contracts only: no new test bodies, RED/GREEN, native assumptions, performance evidence or
human checkpoint passes. Engine entity capture, nav geometry, spatial playback/content mounting, UI/controller,
P2P and performance require authorized game verification; no Deck access is authorized by this revision.
