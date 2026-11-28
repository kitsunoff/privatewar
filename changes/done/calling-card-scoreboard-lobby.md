# Calling cards in the scoreboard and the lobby

Status: `done`

Recorded: 2026-11-28

Completion (2026-11-29): merged into `main` through PR #17 (squash `fd0d74d`) and accepted by the maintainer.
The co-op human checkpoint below is still pending.

## Goal and scope

Rebalance decision Q27 ([progression-rebalance.md](../in-progress/progression-rebalance.md), 2026-11-28): the calling card is also
visible to friends in the live scoreboard and in the lobby party list, not only in the kill banner. Bots are not an
audience, but they show their session card like any player.

## Implementation (2026-11-28)

Implemented on the local integration branch `integration/overnight-2026-11-28` (branch
`feat/calling-card-scoreboard-lobby`); a human co-op check is pending, so this is not a completed verification.

- `PW.CallingCards.PlayerCard(ply)` returns the replicated `pw_card` when it is a wire-safe id of a registered, enabled
  card, else nil. There is no new net message.
- The server re-resolves `pw_card` on selection, on spawn, on `PW_UnlockGranted`, on `PW_UnlockRevoked` and on every
  phase change, so a revoked card is never left shown.
- The scoreboard draws a 4:1 thumbnail left of the K column, hidden when the row is too narrow; the lobby party rows
  draw it left of the HOST badge; bots show their session card.
- Contracts: [calling-cards.md](../../docs/api/calling-cards.md) "Scoreboard and lobby" and
  [ui.md](../../docs/api/ui.md) (`PW.UI.Board.Columns`, `PW.UI.Scoreboard.AttachCards`, `PW.UI.PlayerRowSlots`,
  `PW.UI.PartyCardsKey`, the `card?` fields).
- Tests: `cards_scoreboard_lobby.lua` ([test map](../../docs/agent-test-map.md#calling-cards)).

## Human checkpoint (pending)

- [ ] With a friend in a co-op match: each player sees the other's card, and their own, in the scoreboard and in the
  lobby.
- [ ] A card revoked or changed mid-session is replaced or removed on the next phase change.
- [ ] The thumbnail does not overlap the name or the K column on the Steam Deck screen and at 1080p.
