# Starter classes per installed weapon base

Status: `planned`  
Recorded: 2026-11-30

Not authorized for implementation yet: the open questions below and the design revision need the maintainer.

## Problem

The ready-made classes are fixed to Half-Life 2 weapons (`classes/assault.lua`: `weapon_ar2` and `weapon_pistol`;
`classes/close_quarters.lua`: `weapon_shotgun` and `weapon_357`; `classes/run_and_gun.lua`: `weapon_smg1` and
`weapon_pistol`). A player who subscribes to a weapon-base collection (ARC9, TFA or MW Base) still starts with HL2
weapons until they build a custom class. This breaks the first impression of the relaunch
(`private/marketing/relaunch.md`, block 1, kept outside the public tree).

## What already exists

- Base detection: every weapon adapter has `IsAvailable()` (for example ARC9 checks the global `ARC9`) and
  `Claims(class, swep)`; weapons are registered in `PW_RegisterWeapons` after `InitPostEntity`, so the catalog knows
  the installed bases, their weapons and each weapon's PW category.
- Generated bot loadouts per base (`modules/bots_arc9_loadouts`, `bots_tfa_loadouts`, `bots_mwbase_loadouts`): pick
  weapons by category from the installed packs and guarantee a knife. They are bot-only by design and never register
  classes or touch human or progression state.
- `design/05-loadout.md` d.13: addons define ready-made classes through the `classes/` kind; revision 2026-11-08
  adds `CLASS.Hidden` for human visibility. d.14: bots may pick presets through `bots.classes`.

## Decisions (maintainer, 2026-11-30)

1. The starter weapon pick is **deterministic**: the same installed content always gives the same class contents.
   No random draw.
2. Each installed base gets **its own variants of the starter classes, labelled with the base**, for example
   "ARC9 Run and Gun", "ARC9 Assault", "TFA Close Quarters". With several bases installed, every installed base shows
   its own set, so no base has to be preferred over another.

## Proposed shape (to confirm)

- For each available base, build one variant per existing preset: the preset's perks, equipment and streaks stay;
  primary and secondary are replaced by a weapon of the same PW category from that base (Assault: assault rifle and
  pistol; Close Quarters: shotgun and pistol; Run and Gun: SMG and pistol).
- Deterministic pick inside a category, for example: lowest unlock level first, then weapon class name in byte
  order. Reuse the category rules of the generated bot loadouts instead of writing a second picker.
- When a base has no weapon of the needed category, the variant is not created (no half-HL2 class).
- The HL2 presets stay as the fallback when no base is installed.
- These classes are generated after weapon registration, not static files, because pack contents differ per player.
  This extends d.13 (static `classes/` data) and needs a design revision in `design/05-loadout.md`.

## Open questions

1. Unlocks: use only weapons that are already available at level 1, or force-unlock the starter weapon of each
   generated class?
2. When a base is installed, should the plain HL2 presets be hidden from human pickers (`CLASS.Hidden`) or stay
   visible next to the base variants?
3. Order in pickers: base variants before HL2 presets? Bases in a fixed order (for example adapter priority)?
4. Bots: should the generated classes enter the `preset` bot pool (d.14), or stay human-only next to the existing
   generated bot loadouts?
5. Attachments: start with no attachments, or with a fixed deterministic build?

## Tests (to write first, per `TASKS.md` "Testing")

- Same installed catalog gives byte-identical generated classes across runs and map changes.
- A base without a weapon of the needed category produces no variant for that preset.
- No installed base: only the HL2 presets exist.
- Names follow `<Base> <Preset>` and stay stable.
- Generated classes pass the existing class validation (budget, bans, `PW_ValidateLoadout`).

## Related

- [In-game hint when no weapon base is installed](no-weapon-base-hint.md): same detection, the other first-impression
  item of the relaunch.
