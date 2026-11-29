# In-game hint when no weapon base is installed

Status: `planned`  
Recorded: 2026-11-30

Not authorized for implementation yet: the open questions below need the maintainer.

## Problem

Without an installed weapon base (ARC9, TFA or MW Base) and its integration addon, Private War falls back to
Half-Life 2 weapons. A new player does not learn that the weapon-base collections exist. This is the other
first-impression item of the relaunch (`private/marketing/relaunch.md`, block 1, kept outside the public tree).

## Detection

Same as [Starter classes per installed weapon base](starter-loadouts-per-base.md): after weapon registration, check
whether any weapon adapter other than the built-in HL2 `sweps` adapter reports `IsAvailable()` and claims at least
one registered weapon.

A base can be installed without its integration addon (for example ARC9 without Private War: ARC9 Integration). The
gamemode cannot see the base through an adapter then; detecting it needs a separate, cheap check (for example the
base's global table or base weapon class), without loading integration code.

## Workshop collections to point to

Created 2026-11-30, not yet public:

| Collection | Workshop ID |
| --- | --- |
| Private War — ARC9 Starter | `3848164286` |
| Private War — TFA Starter | `3848164646` |
| Private War — MW Starter | `3848164826` |
| Private War — All-in-One | `3848165050` |

## Open questions

1. Where to show it: the PLAY lobby, the LOADOUT screen, or both? Once per session or every time until dismissed?
2. Button action: open the Steam overlay on the collection page (`gui.OpenURL` / `steamworks.ViewFile`), or show the
   links only?
3. Base installed but its integration addon missing: show a separate hint naming the missing integration?
4. Who sees it on a listen server: the host only, or every player?

## Tests (to write first)

- No adapter except `sweps` available: hint state is "no base".
- A base available and claiming weapons: no hint.
- Base global present, integration adapter absent: "integration missing" state naming the base.
- The pure decision lives in a `sh_` file so the server-only runner covers it.
