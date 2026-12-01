# Calling cards

Design: `06-progression.md` d.6 and `09-hud.md` d.2. The `calling_cards` module consumes the economy `cards` kind and
the [unlock authority](progression.md). Use the existing `CARD` schema; the module does not add an ownership store.

## Selection

- `calling_cards.selected` is a client enum. The default `default` is Recruit; the options come from the card
  registry. Disabling a card does not silently overwrite the stored preference.
- LOADOUT > CALLING CARD opens the `loadout_card` picker. The focused card updates the preview; only accepting an
  unlocked card writes the setting. Locked cards show their `PW.Unlocks.Requirement`. Back returns to Classes.
- `PW.CallingCards.LocalChoice() -> string` reads the local choice; it does not report the server's effective choice.
  The player's `pw_card` NW2 string is the effective choice. The server writes it only on change and validates
  against the registered, enabled, unlocked card on selection and spawn.
- Client `PW.CallingCards.Choose(id) -> boolean` writes `calling_cards.selected` only for an open, unlocked card of
  the picker list; client `PW.CallingCards.OpenPicker()` pushes `loadout_card` on the open root (the CALLING CARD
  button). Shared constants: `Default` (`"default"`), `ChoiceNet` (`"pw_card_choice"`), `KillNet` (`"pw_kill_card"`),
  `ChoiceMaxLen` (34) and `CardKey` (`"pw_card"`). The settings are stored in the generated client ConVars
  `pw_calling_cards_selected` and `pw_calling_cards_banner`.
- An unavailable choice falls back to Recruit without clearing the saved choice. Bots ignore locks and choose from
  sorted enabled IDs once per session. Empty content or a missing card can render a plain plate.

## Messages

| Message | Direction | Payload and authority |
| --- | --- | --- |
| `pw_card_choice` | Client to server | NUL-terminated card ID, at most 32 bytes. Empty is a wire-only reset to Recruit. Sent after join and on preference change; `PW.Net.Receive` limits it to rate `2` and `maxLen = 34`. The sender changes only their own choice. |
| `pw_kill_card` | Server to human killer | Snapshot of the victim's name (up to 32 valid UTF-8 bytes), card ID (up to 32 bytes) and bot flag. Two NUL-terminated strings followed by one boolean. The receiver rejects malformed, truncated or trailing data. |

`PW_PlayerKilled` triggers the banner for an enemy player victim during `LIVE` only. Team kills, suicides, world
deaths and bot attackers do not send a banner. The victim does not receive the killer's card.

## HUD

`kill_card` has order 20 and draws only in `LIVE`. It is centred above the XP bar, with a 400×100 design-unit plate.
The fade-in, hold and fade-out last 0.15, 2.5 and 0.3 seconds. A new kill replaces the banner and restarts that timer.
`calling_cards.banner` is a client boolean defaulting to true.

Art comes from each card's `Material`; small icons are centred and missing materials use a named rarity plate.
A gradient under the victim's name keeps the text readable independently of the art. The module does not
download external material to clients. A peer playtest should install the same addon version on both clients.

## Scoreboard and lobby

Rebalance Q27 (`changes/done/progression-rebalance.md`; record `changes/done/calling-card-scoreboard-lobby.md`):
a player's shown card is visible to the other players in the live scoreboard and in the lobby party list.

- `PW.CallingCards.PlayerCard(ply) -> string?` (shared) returns the replicated `pw_card` NW2 string when it is a
  wire-safe id of a registered, enabled card, else `nil` (empty, unknown, disabled, malformed or over-long ids show no
  card). It does not report the local preference (`LocalChoice`).
- No new net message: the card travels as the existing `pw_card` NW2 string. The server re-resolves `pw_card` on
  selection, on spawn, on `PW_UnlockGranted`, on `PW_UnlockRevoked` and on every phase change, so a card whose unlock was
  revoked is never left shown, and a late joiner has the value before the first spawn, in the lobby. Known code
  defect: the server listener for the phase change is a `PW_PhaseChanged` method, a notification that only the
  client fires (`core.md`), so the phase-change re-resolution does not run on the server today.
- Bots show their session card (the card chosen once per session, see "Selection"); a bot without one shows none.
- The live scoreboard draws a 4:1 thumbnail left of the K column, vertically centred in the row, and the name ends
  before it; when the row is too narrow (less than 200 design units of name remain) the thumbnail is hidden and the
  name keeps its width. The lobby party rows draw it left of the HOST badge; the name ends before it, and when less
  than 120 design units remain for the name the card is dropped. Bots stay collapsed in the lobby.
- The client paints it with `PW.CallingCards.DrawThumb(id, rect)` (client): art fills the rectangle, an icon is centred,
  a missing material uses the rarity plate; never text or a gradient. Nothing is drawn when the module is inactive.
- `PW.UI` hooks: see `ui.md`, "In-match scoreboard (revision 2026-11-10)" (`Board.Columns`, `Scoreboard.AttachCards`) and the player
  list (`PlayerRowSlots`, `PartyCardsKey`).

## Content

Recruit and the level 20, 40 and 55 cards are joined by six reward-only calling cards. Weekly challenges can grant
their matching card on any existing tier; that requires the separate weekly system. The three existing shop cards
remain available under their economy rules. The ten new card PNGs ship directly under
`materials/privatewar/cards/`.
