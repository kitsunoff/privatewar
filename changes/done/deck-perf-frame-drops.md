# Deck performance: frame drops while shooting with bots

Status: `done`  
Recorded: 2026-11-29  
Updated: 2026-11-29 (bot-death stall fix merged into `main` in PR #19; closed after the maintainer's playtest)

## User report

Translated from the maintainer's message: on the Steam Deck, shooting in a match with bots causes strong frame
drops and freezes. With ARC9 in hand it is bad; MW Base shows smaller issues; HL2 weapons are fine. The problem is
**strong frame drops (spikes), not low average FPS**. The `deck` mode must be tuned hard so it does not freeze,
without turning the picture into a potato where that is avoidable.

## Playtest feedback (2026-11-29)

The maintainer played `de_train` (12 slots, bots) on the Deck with the integration branch and `arc9.perf` switched
back to `deck` (it had been `off` on that device). Translated: "it got much better; not the mess it was before, now
it is tolerable". At the time, [bot-only simplified weapons](../in-progress/potato-bot-weapons.md) were an
undecided follow-up to the remaining ARC9 cost.

## User decisions (2026-11-29)

1. The `deck` profile may cut everything that a measurement shows helps against the drops, including ARC9
   penetration and client engine ConVars (for example dynamic lights, decals, ragdolls, shadows, multicore
   rendering). This extends `design/04-weapons.md` d.7; each such cut is recorded in d.7 with its measurement.
2. Visual quality cuts are a last resort: a cut joins `deck` only when the measurement shows it removes spikes.
3. Engine ConVars follow the d.7 crash-safe backup and restore rule (they are the player's persistent settings).

## Plan

1. Measure on the Deck one scene (bots shooting) with HL2 weapons, ARC9 and MW Base, `deck` and `off`.
   Metrics: frame-time p99 and p99.9, count of frames over 50 ms, server tick time split by hooks and bot AI, and
   the moment of each spike.
2. Check spike causes first: first-use loading (models, sounds, materials, particles: precache at map load), Lua
   garbage collection, per-tick Lua bursts (bots deciding in the same frame, base logic on fire), net bursts,
   rendering of other players' ARC9 hands.
3. Apply cuts in order of measured effect; record before/after numbers in `docs/perf-report.md`.

## Findings (numbers: `docs/perf-report.md`, "Deck frame spikes while shooting with bots")

1. **Every bot death stalled the frame (fixed).** Each death built the bot class pool, which harvests the host's
   classes and read about 2000 settings; each `PW.Setting` sorted the module registry (23 us). The pool took 52 ms
   (up to 189 ms per death in the profile), and 24 of 24 death frames were spikes. Shooting bots means frequent
   deaths, so this matched "freezes while shooting". After the fix: `PW.Setting` 1.1 us, pool 9.8 ms; in the HL2
   scene client frames over 100 ms went from 16 to 4 to 6 per minute, server ones from 14 to 2 to 3.
2. **ARC9 is expensive every frame, in the host's hands and in the bots' hands.** Not spikes alone: the whole frame
   distribution moves. Average client frame with 10 bots: HL2 everywhere 18.5 ms; ARC9 host 34 to 36 ms; ARC9 bots
   41 to 45 ms; ARC9 everywhere 79 to 95 ms. MW Base: host 22.5 ms, bots 28 ms, both 40 ms. The existing `deck`
   profile helps (ARC9 everywhere 79 against 95 ms; natural loadouts 32 against 39 ms) but does not remove it.
3. **The Deck's host setting `arc9.perf` was `off`** when the session started (default `deck`); restored to `off`
   afterwards because it is the host's own setting. With natural loadouts `off` gave 332 frames over 50 ms per
   minute against 173 with `deck`.
4. No `deck` lever helped beyond the existing ones: ARC9 penetration, hiding other players' weapons, muting bots,
   `r_shadows`, `r_drawparticles`, `arc9_muzzle_light`, `arc9_fx_adsblur_new` (A/B, alternating). First-use
   loading and the Lua garbage collector are not the main cause. Lua invisible to the hook profiler: the bots' ARC9
   `Think` costs 76 ms per second on the server; each of the host's ARC9 shots costs about 4.7 ms on the server and
   4.8 ms on the client.
5. Remaining spikes: bot respawns with MW Base weapons (gun builds per attachment on both realms) and some deaths
   (pool 9.8 ms plus ragdoll).

## Changes on branch `perf/deck-frame-drops`

- `perf(core)`: registry revision (`registry._Revision`) and a settings index reused while the revisions hold
  (`sh_registry.lua`, `sh_settings_store.lua`); tests `lua/tests/privatewar/perf_deck_spikes.lua` (5 cases).
  RED on the Deck before the fix: 2689 passed, 8 failed, 1 skipped (the 5 new cases, the dev `Tail` case that found
  a float rank bug, the known `bots.tickbudget` baseline case and one run of the timing-sensitive ARC9 startup
  benchmark). GREEN after: 2696 passed, 1 failed (the `bots.tickbudget` baseline: the Deck's saved value is 2.48),
  1 skipped.
- Dev-only tooling (never shipped): frame sampler `pw_dev_frames`, combat scene `PWDev.Scene`, weapon method probe
  `pw_dev_swepprobe`, client Lua bridge `pw_dev_lua_cl`; `profile_stats.lua` gained `Tail` (p99.9 and threshold
  counts) and spike lists, tests in `dev_profile.lua`.
- `design/04-weapons.md` d.7 unchanged: no lever passed the measurement.

## Closure (2026-11-29)

The fix and the dev tooling are in `main` (PR #19). The maintainer accepted the result after the 2026-11-29
playtest on the Deck. The former open items:

1. Fewer or simpler ARC9 weapons in bots' hands (bots holding ARC9 add 23 to 27 ms to the average frame) is not part
   of this record; it was tracked separately as [bot-only simplified weapons](../in-progress/potato-bot-weapons.md).
2. The host setting `arc9.perf` was set back to `deck` on the Deck for the playtest (see "Playtest feedback").
3. In-game check: covered by the playtest feedback above ("much better ... now it is tolerable") and the
   maintainer's acceptance; no separate per-item sign-off of "no hitch on a bot death" was reported.

Related: [Disappearing hands with ARC9 weapons while bots carry MW Base weapons](../done/stim-hands-arc9.md);
[Bot-only simplified weapons](../in-progress/potato-bot-weapons.md) (follow-up to the measured cost of bot-held SWEPs).
