# Playlist rotation and match defaults

Status: `planned`
Recorded: 2026-12-27

Build on [Scheduled events](../in-progress/scheduled-events.md) and the delivered
[weapon-base playlists](../done/weapon-base-playlists.md). Treat availability, bot difficulty and Ground War fill
as separately verifiable changes, coordinated by one playlist owner.

- **Weapon-base windows:** rotate TFA Only, MW Base Only and ARC9 Only on different days using playlist-local UTC
  windows. Give an actual end while active and a next start when eligible but inactive instead of `End time unknown`.
  Preserve installed-content checks, ordinary expiry/selection semantics and Custom Game access. Record the chosen
  weekdays and windows in the implementation brief.
- **Veteran:** make Veteran the bot difficulty default for all playlists, including optional shipped entries where
  available. Verify the effective match setting on start, not only the label in PLAY. Keep Custom Game independent.
- **Ground War:** reduce the target match population from 32 to 24, counting humans and bots and respecting server
  slots. Do not change `maxplayers` or inadvertently fill 24 bot slots in addition to humans. Keep the PLAY label
  consistent with the actual fill. Compare frame times in equivalent 32- and 24-player Deck scenes before claiming
  a performance gain.
