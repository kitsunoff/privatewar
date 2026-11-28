---@meta
-- Types of the match_awards module (06-progression.md d.3: the MVP score events assist and match win). Source:
-- lua/privatewar/modules/match_awards/ (shared.lua: pure rules over plain facts; init.lua: server glue) and the
-- score events lua/privatewar/score_events/assist.lua and match_win.lua.

---Plain facts about one damage between players.
---@class PW.MatchAwardsDamage
---@field attacker any? the damager (nil for the world: ignored)
---@field victim any
---@field amount number health taken by this hit
---@field time number CurTime of the hit

---Plain facts about one death.
---@class PW.MatchAwardsDeath
---@field time number CurTime of the death
---@field attacker any? the killer, nil for the world
---@field victim any
---@field enemy boolean the killer is an enemy of the victim (false for a suicide, a teamkill, the world)
---@field maxHealth number the victim's max health (0 or less: 100)

---One hit kept in the ledger.
---@class PW.MatchAwardsHit
---@field time number
---@field amount number

---The recent hits on one victim: damagers in the order of their first hit, their hits oldest first.
---@class PW.MatchAwardsLedger
---@field order any[]
---@field hits table<any, PW.MatchAwardsHit[]>

---Assist state of the match.
---@class PW.MatchAwardsState
---@field ledgers table<any, PW.MatchAwardsLedger> per victim

---@alias PW.MatchAwardsEnemyFn fun(a: any, b: any): boolean
---@alias PW.MatchAwardsIdFn fun(ply: any): integer
---@alias PW.MatchAwardsWinnersFn fun(result: any, players: any[], teamOf: PW.MatchAwardsIdFn,
---userIdOf: PW.MatchAwardsIdFn): any[]

---Internal (server): the state and the engine edges.
---@class PW.MatchAwardsStore
---@field state PW.MatchAwardsState
---@field won boolean the match win of this match is settled (awarded or not)
---@field isEnemy PW.MatchAwardsEnemyFn
---@field award fun(ply: any, id: string, opts?: PW.ScoreOpts): boolean
---@field players fun(): any[]
---@field teamOf fun(ply: any): integer
---@field userIdOf fun(ply: any): integer

---@class PW.MatchAwardsStoreOpts
---@field isEnemy? PW.MatchAwardsEnemyFn
---@field award? fun(ply: any, id: string, opts?: PW.ScoreOpts): boolean
---@field players? fun(): any[]
---@field teamOf? fun(ply: any): integer
---@field userIdOf? fun(ply: any): integer

---@class PW
---@field MatchAwards? PW.MatchAwardsLib the match_awards module (nil when the module is missing)
---@field _MatchAwards PW.MatchAwardsStore internal

---Match awards module: awards the score events "assist" and "match_win" through PW.Score.Award.
---@class PW.MatchAwardsLib
---Seconds before a death in which damage counts toward an assist.
---@field AssistWindow number
---Damage within the window, as a fraction of the victim's max health, that earns an assist.
---@field AssistFraction number
---Hits kept per damager and victim (older ones are dropped first).
---@field AssistMaxHits integer
---Internal, pure: a fresh state.
---@field _NewState fun(): PW.MatchAwardsState
---Internal, pure: records a hit (self-damage, world damage and non-positive amounts are ignored). The caller passes
---only damage between enemies.
---@field _OnDamage fun(state: PW.MatchAwardsState, rec: PW.MatchAwardsDamage)
---Internal, pure: the assisters of one death in the order of their first hit, then forgets the victim's ledger.
---Only an enemy kill by a player has assisters; never the killer, the victim, or a player who is not an enemy of the
---victim at the time of the death; one per damager.
---@field _Assists fun(state: PW.MatchAwardsState, ev: PW.MatchAwardsDeath, isEnemy: PW.MatchAwardsEnemyFn): any[]
---Internal, pure: forgets the hits on a victim (a spawn).
---@field _ClearVictim fun(state: PW.MatchAwardsState, ply: any)
---Internal, pure: forgets a player as a victim and as a damager (a disconnect).
---@field _Forget fun(state: PW.MatchAwardsState, ply: any)
---Internal, pure: the players who won a match result: every player of the winning team (teams), the winning player
---matched as an entity or a saved UserID (FFA); empty on a draw or without a result.
---@field _MatchWinners PW.MatchAwardsWinnersFn
---Internal: a store over injected edges.
---@field _NewStore fun(opts?: PW.MatchAwardsStoreOpts): PW.MatchAwardsStore
---Internal: assisters of a death, each awarded "assist"; returns them.
---@field _Death fun(store: PW.MatchAwardsStore, ev: PW.MatchAwardsDeath): any[]
---Internal: at the first match end since the last reset, awards "match_win" to every winner; returns them.
---@field _MatchEnd fun(store: PW.MatchAwardsStore, result: any): any[]
---Internal: a fresh state and an unsettled match win.
---@field _ResetStore fun(store: PW.MatchAwardsStore)
