# Deck performance: frame drops while shooting with bots

Status: `planned`  
Recorded: 2026-11-29

## User report

Translated from the maintainer's message: on the Steam Deck, shooting in a match with bots causes strong frame
drops and freezes. With ARC9 in hand it is bad; MW Base shows smaller issues; HL2 weapons are fine. The problem is
**strong frame drops (spikes), not low average FPS**. The `deck` mode must be tuned hard so it does not freeze,
without turning the picture into a potato where that is avoidable.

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

Related: [Disappearing hands with ARC9 weapons while bots carry MW Base weapons](../done/stim-hands-arc9.md);
[Bot-only simplified weapons](potato-bot-weapons.md) (follow-up option if bot-held base logic dominates).
