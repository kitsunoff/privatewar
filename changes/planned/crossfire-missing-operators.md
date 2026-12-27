# Crossfire operator skins missing while calling cards are visible

Status: `planned`
Recorded: 2026-12-27

The maintainer sees Crossfire calling cards but not operator skins. This is a new symptom to diagnose, not a claim
that the models were deleted or never shipped. Keep the [Crossfire pilot](../in-progress/content-pack-1.md) delivery
and full-match verification separate from this investigation.

- Start with the [pack's documented dependencies and grant rules](../../addons/privatewar-pack1/README.md). Check
  the actual game build, enabled addons and mounted original assets on both listen host and client. Calling cards
  and operator models have different asset sources; cards alone do not prove that the model addons mounted.
- Follow each missing model through file availability, operator registration, pass preview, tier eligibility,
  entitlement grant and loadout equipment. Distinguish a missing dependency from a presentation or reward bug,
  and distinguish an unclaimed tier from a failed grant on an earned tier.
- Report the cause and propose the narrow fix. Verify with mounted models and a missing-model control that the
  pack does not silently lose previously earned rewards. No downloads, packaging, redistribution or Deck access
  are authorized by this record.
