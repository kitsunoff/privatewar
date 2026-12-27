# Lobby voice modes and speaker HUD

Status: `planned`
Recorded: 2026-12-27

Build on the shipped [Lambda-compatible voice integration](../done/lambda-bot-voice.md) to support the social feel
of early Call of Duty lobbies. The host can choose **Proximity** (listeners in range only) or **All Lobby**
(throughout the lobby, including opponents). Apply the selected rule to human voice and bot chatter alike.
Preserve existing muting and the boundary for locally installed voice assets.

- Trace human voice routing and Lambda-compatible bot playback before selecting shared audibility rules. Review
  [Audio](../../design/12-audio.md), which currently specifies spatial bot voice. Verify the engine and existing
  playback paths can enforce equivalent listener eligibility without double playback.
- Put a compact speaker list on the left just above the stock GMod chat, using the
  [spawn perk cards](../in-progress/spawn-perk-cards.md) as the visual reference. Show only a team-coloured name
  and a voice icon for each currently audible speaker, human or bot; show no row for muted or out-of-range speech.
- Verify two human clients and a speaking bot, both modes, crossing the proximity boundary, muting, simultaneous
  speakers and stale-row cleanup when speech ends or a speaker leaves. Leave the default mode and initial range
  for the implementation brief to resolve.
