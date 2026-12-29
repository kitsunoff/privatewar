# Playing Private War

Private War is a casual "modern CoD in Garry's Mod": you alone, or you and a few friends, against bots that move,
take cover and flank. It runs on a player-hosted listen server, so nothing needs a dedicated machine.

Extending the gamemode with your own content is covered in [extending.md](extending.md).

## What you need

- Garry's Mod with the Private War gamemode addon.
- Optional: the Infection addon (`privatewar-infection`) for the Infection mode and the Infected playlist.
- Optional: a weapon base with its Private War integration addon: ARC9 with `privatewar-arc9`, TFA Base with
  `privatewar-tfa`, MW Base with `privatewar-mwbase`. Install both the base and the integration. Without any of them
  the game uses plain Lua SWEPs and the Half-Life 2 weapons through a built-in fallback, without the gunsmith.
- Friends who join need the same addons (the same versions) installed.

## Start solo with bots

Bots need a listen server with more than one slot. In Singleplayer (or with Max Players 1) the lobby opens with the
hint "Needs a listen server", and START is locked.

1. In the GMod main menu choose New Game.
2. Pick the gamemode Private War and a map.
3. Set Max Players to 12 (any value above 1 works; 12 is the recommended value).
4. Start. The lobby opens by itself (F1 or the console command `pw_lobby` toggles it while you are in the lobby).
5. On the PLAY tab pick a playlist, or Custom Game to choose the mode and the map yourself.
6. Press START PLAYLIST (on a playlist) or START MATCH (in Custom Game).

Bots fill the free slots up to the setting "Fill with bots up to N" (`bots.fill`, default 12; it counts you too), but
never above Max Players, and one slot always stays free for a joining friend. A playlist sets its own fill; the lobby
warns when the server has fewer slots than the playlist expects.

## Host for friends

1. Start a game as above: New Game, Private War, Max Players above 1.
2. Make sure Steam P2P is on (`p2p_enabled 1`). The host sees a hint in the lobby when it is off; solo play is not
   affected.
3. Friends join through Steam "Join Game". A joining human replaces one bot of the smaller team.
4. The host starts the match. By default only the host (the listen server host is a superadmin) can change Game Setup,
   the Host settings and the enabled content; guests see them read only.

Joining a running match: with the Host setting "Join in progress" on (the default), a friend who joins during a match
plays at once. With it off, they spectate ("Spectating, you join next match") until the next match.

Bots exist from the countdown until the match returns to the lobby; entering the lobby removes them.

## The match flow

1. LOBBY: nobody is spawned. Pick a class in LOADOUT and check the playlist or Game Setup.
2. PREMATCH: waits up to 60 seconds for every player to load, then starts a 10-second countdown by default. In supported
   modes, participating players and bots spawn during the final intro, with movement and actions locked. With no intro,
   or in a mode without early spawning, the first playable spawn is at LIVE.
3. LIVE: controls and loadouts are available. The match runs until the score or time limit of the mode (round modes:
   until a team has won enough rounds).
4. POSTMATCH (15 seconds): the result (VICTORY, DEFEAT, DRAW or MATCH OVER), the scoreboard, the XP you earned by
   source, your level bar, unlocks, weapon levels and medals.
5. Active playlists continue with a vote for the next map and mode (15 seconds by default), even if the host
   selected `lobby`. In Custom games, the Host setting "After the match" (`vote.aftermatch`) decides:
   `auto` (default) and `lobby` return to the lobby; `rotation` starts a vote.

During the vote a host can also pick the next match directly. The host can send everyone back to the lobby at any time
from the Match menu (RETURN TO LOBBY).

## Modes

| Mode | Badge | Rules | Needs map data |
| --- | --- | --- | --- |
| Team Deathmatch | TDM | Two teams. First to 75 kills; after 10 minutes the team with more kills wins | No |
| Free-for-all | FFA | Everyone for themselves. First to 30 kills | No |
| Kill Confirmed | KC | Pick up enemy tags to confirm kills, your team's tags to deny them. First to 65 confirms | No |
| Domination | DOM | Capture and hold the flags; every held flag scores for its team. First to 200 points | Yes |
| Hardpoint | HP | Occupy the active zone alone as a team; the zone moves every 60 seconds. First to 250 | Yes |
| (BETA) Search and Destroy | S&D | Rounds with one life each: plant the bomb or defuse it. Six rounds win; sides swap every three rounds | Yes |
| Infection (addon) | INF | Survive the infected. One touch from an infected turns a survivor; personal round wins decide the match | No |

The host can change the limits in Game Setup. A mode that needs map data is offered only on maps that have it: the
gamemode ships data for `gm_construct` and the Counter-Strike: Source `cs_` and `de_` maps (mount CS:S content to
use those). S&D can also prepare its layout on other `de_` maps. In Custom Game, MODE & MAP lists only the maps the
chosen mode is offered on.

## Playlists

The PLAY tab lists the playlists, then "Custom (pick mode and map)" last.

- Always available: "Free for all" and "TDM & FFA".
- Scheduled playlists are active in fixed windows of the host's clock in UTC. An active card shows when it ends; a
  playlist that starts within 48 hours shows when it starts.

| Playlist | Window (UTC) | Modes | Bots fill |
| --- | --- | --- | --- |
| Shipment 24/7 Weekends | Saturday 00:00 to Monday 00:00 | TDM, KC, DOM, HP on installed Shipment maps | 12 |
| Ground War TDM 24 | Friday 18:00 to Monday 00:00 | TDM, score limit 150, 15 minutes | 24 |
| Infected | Every day 18:00 to 24:00 | Infection (needs the addon) | 12 |
| Small Map Moshpit | Monday 00:00 to Saturday 00:00 | TDM, KC, DOM, HP on `gm_construct` and Shipment maps | 8 |
| Objective Chaos | Tuesday 00:00 to Friday 00:00 | DOM, HP | 12 |
| Free-for-All Frenzy | Monday 00:00 to Sunday 00:00 | FFA, score limit 25, 5 minutes, 1-second respawn | 8 |

A scheduled playlist is hidden when no installed map fits its modes (for example Shipment 24/7 Weekends without a
Shipment map). A playlist picks the mode and the map itself; its setup screen is read only. Fill counts humans
and bots together. The server reserves one slot: Ground War on a 12-slot server with one human gets at most 10 bots.

Playlist bots default to Veteran unless the playlist specifies another difficulty. Your Custom Game settings
stay separate. With the corresponding addons and enough eligible weapons, TFA Only runs Monday–Tuesday,
MW Base Only Wednesday–Thursday and ARC9 Only Friday–Sunday. They switch at midnight UTC.

## The menu

The front-end tabs are switched with Q and E (LB and RB on a gamepad):

| Tab | What it holds |
| --- | --- |
| PLAY | Playlists and Custom Game on the left, your operator in the centre, weekly challenges and the party on the right. Custom Game holds START MATCH, MODE & MAP, GAME SETUP, ENABLED CONTENT and NAVMESH |
| LOADOUT | Your own classes with EDIT, COPY, RENAME, DELETE and NEW CLASS; the class editor and the gunsmith (on weapon bases that support it); OPERATOR (your player model) and CALLING CARD |
| PROGRESS | Level and XP bar, the rested XP pool, the last match summary, weapon levels, next unlocks and the Weekly challenges screen |
| PASSES | Installed battle passes, tier rewards and progress; includes the free Vanilla Pass when enabled |
| STORE | FEATURED (daily) and WEEKLY bundles with a countdown to the next rotation, then permanent offers: operator models, calling cards, camos and other items, bought with the match currency |

Settings is a screen opened with F2 (Start on a gamepad), or from the Match menu. It has three sections:

- Personal settings, saved on your computer: Button hints (auto, keyboard, gamepad), gamepad d-pad for killstreaks
  and equipment, the in-match scoreboard, "Escape opens the match menu", "Class picker on death", your operator,
  your calling card, "Show kill card banner" and the bot voice volume.
- Host settings (host only): after the match, vote options, join in progress, XP multiplier, level caps,
  "Unlock everything", currency rates, store slots, weekly challenge count and others.
- Enabled content (host only): switch modes, perks, killstreaks, maps and other content on or off for the next
  match.

Potato Guns is off by default. Enable it in Host settings to let bots use lightweight versions of supported
guns on their next spawn. A substitute uses the stock weapon without attachments. The saved class stays intact.
If any client lacks the required assets, the bot gets the original weapon with its attachments. Human players
always get the original weapon. Weapon playlists still enforce their normal restrictions.

Game Setup (Custom Game only) holds the match settings: the mode's limits, "Fill with bots up to N", "Bot
difficulty", "Bot classes from", spawn protection, the Pick X budget and the other match rules.

You can also set spawn and maximum health (0 keeps the mode's rules), adjust walk and run speed, turn off
passive regeneration or limit sprint to three seconds. With stamina on, sprint recovers after a one-second
pause and stays blocked for half a second after landing a jump. HUD switches independently control radar,
hitmarkers, health and armor, weapon and ammo, equipment counters, score popups and medals. Hiding medals
does not hide unlocks. Players cannot bring back hidden health or ammo by switching off the custom HUD.

## Classes and loadout

- A class holds a primary, a secondary and a melee weapon, a lethal and a tactical item, three perks (one per perk
  group), up to two wildcards and three killstreaks.
- Pick X: every pick costs points (usually 1) from a budget of 10 by default. Killstreaks are free.
- LOADOUT shows only your own classes, saved in `data/privatewar/classes.json`. The built-in presets (Assault, Close
  quarters, Run and gun) appear in the in-match class picker.
- A class that breaks the match rules (over budget, banned or locked items) is shown N/A with the reason; you then
  play the default loadout for that match.
- A class change applies from your next spawn.

## Controls

| Action | Keyboard | Steam Deck gamepad |
| --- | --- | --- |
| Move in menus | Arrow keys or WASD | D-pad or left stick |
| Select / back | Enter or Space / Esc or Backspace | A / B |
| Previous / next tab | Q / E | LB / RB |
| Secondary / tertiary action | F / R | X / Y |
| Open settings | F2 | Start |
| Use the selected killstreak | 5 | D-pad up |
| Select the next killstreak | 6 | D-pad right |
| Lethal equipment (grenade) | G | D-pad down |
| Tactical equipment | 4 | D-pad left |
| Scoreboard (hold) | Tab | View / Back |

- The d-pad bindings work in a match and can be turned off with the Personal setting "Gamepad d-pad for killstreaks
  and equipment". The console commands are `pw_streak`, `pw_streak_next`, `pw_lethal` and `pw_tactical`.
- The keyboard keys are the client ConVars `pw_key_streak`, `pw_key_streak_next`, `pw_key_lethal` and
  `pw_key_tactical`.
- The keys 5 and 6 replace weapon slots 5 and 6 only while you hold a killstreak; the key 4 replaces weapon slot 4
  only while you hold a tactical item. Otherwise they switch weapons as usual.
- A grenade: press its key to take it in hand, hold attack to pull the pin (a frag cooks), release to throw.

In a match:

- Esc opens the Match menu: RESUME, CHANGE CLASS, SETTINGS, RETURN TO LOBBY (host), LEAVE GAME and GMOD MENU. Esc
  again closes it. Shift+Esc opens the normal GMod menu.
- When you die, a compact class picker opens; the new class applies from your next spawn. Respawn is automatic (after
  3 seconds in TDM by default; round modes respawn everyone at the next round).
- Hold Tab (or your rebound `+showscores` key, or View/Back on a gamepad) for the scoreboard. Up/Down or the d-pad
  scroll, Page Up/Down page. You can still move and aim. It shows public stats only.
- The console command `pw_hud 0` hides the Private War HUD.

## The HUD

- Radar (top left): teammates always; enemies only while a UAV or another reveal shows them. An enemy Counter-UAV jams
  it.
- Match status under the radar: the team scores against the limit and the timer (in FFA: you and the leader).
- Mode elements: Domination flag tiles, the Hardpoint zone with a waypoint, S&D bomb sites and the bomb.
- Bottom left: your name, armor and health. Bottom right: weapon name, magazine and reserve, and the equipment lines
  such as `[G] FRAG x1`.
- Killstreaks: three squares with your progress and notices such as "UAV ONLINE" and "RADAR JAMMED". Deployed
  support devices show their owner and remaining time.
- Hit markers (white hit, gold headshot, red kill), score popups ("+100 Kill") and medals.
- The XP bar at the bottom edge, with LEVEL UP.
- Kill card: when you kill an enemy player, their calling card is shown above the XP bar.
- Weekly challenge toasts for progress, completion and rewards.

## Progression

- XP comes from score events (kills, headshots, assists, captures, confirms, medals, the match win). Only humans
  earn. The player level goes up to 500 by default; weapons level up with their own XP (cap 40 by default).
- Higher levels unlock weapons, perks, killstreaks and other items; weapon levels unlock attachments and camos. A
  locked item shows its requirement, for example `LV 12` or "Buy it in the STORE".
- Rested XP: time away fills a bonus pool (half a match per day, up to four matches).
- Currency: earned from score events and a bonus at the end of every match, spent in the STORE.
- Medals: first blood, double kill, triple kill, headshot, revenge, saviour and a five-kill streak.
- Calling cards: Recruit is the default; Veteran, Elite and Legend unlock with progression; some are sold in the
  STORE; six are rewards of weekly challenges only. Pick yours in LOADOUT > CALLING CARD; other players see it on the
  scoreboard, in the lobby and on their kill card.
- Operators: pick your player model in LOADOUT > OPERATOR: your GMod player model (the default), any installed
  player model, or a STORE model.

## Vanilla Pass

Vanilla Pass comes with the core gamemode and needs no extra addons. Open PASSES and set it active if you are
working on another pass. Match XP, including rested XP, advances the track. It does not expire, and the account XP
awarded by its tiers does not advance the pass itself.

The ten tiers cost 86,000 match XP in total. They reward account XP, four Half-Life 2 calling cards, and CR on hosts
with the economy enabled. Tier 10 also grants the existing Combine Elite operator if it is still locked. If you
already own the model or the economy is off, you still receive the calling card and account XP. The store offer
remains 2,000 CR.

## Weekly challenges

- Every UTC week brings 5 challenges (a host setting), the same for everyone on that host and week. They are shown on
  the PLAY tab and in PROGRESS > Weekly challenges.
- Each challenge has a tier with rewards: easy 2500 XP and 50 currency, medium 5000 XP and 100, hard 10000 XP and 200;
  some also grant a calling card.
- Completing 4 of them (a host setting) earns the weekly bonus: 10000 XP, 300 currency and an item.

## Where your progress is stored

Your data is stored on your own computer, in `data/privatewar/`:

| File | Content |
| --- | --- |
| `progression.json` | XP, weapon levels, currency, owned items |
| `classes.json` | Your classes |
| `challenges.json` | Weekly challenge progress |
| `unlocks.json` | Items granted as rewards |

The host stores nothing of yours between sessions: your client sends its data to the host when you join. The files
are client-local and forgeable by design: this is a casual game, and a hand-edited file is accepted.

## When something looks wrong

- No bots: check that the game was started with Max Players above 1, that "Fill with bots up to N" is above the
  number of humans, and that the map has a navmesh. Bots also wait while a navmesh is being generated.
- A mode is missing on a map: Domination, Hardpoint and S&D need map data for that map; TDM, FFA and Kill Confirmed
  work everywhere. MODE & MAP lists only the maps that fit.
- A map without a navmesh gets no bots: Custom Game > NAVMESH generates one. It can take from about a minute to over
  an hour, large maps can crash the game, and the map reloads when it ends. The result is saved on the host only.
- A playlist cannot start: "Playlist is inactive" means its window has ended; Infected needs the Infection addon,
  enabled Infection content and at least two server slots.
- A class shows N/A: the reason is shown next to it (budget, banned or locked items); edit the class in LOADOUT.
