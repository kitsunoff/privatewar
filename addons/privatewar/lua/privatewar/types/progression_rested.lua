---@meta
-- Types of rested XP and the summary by source (06-progression.md d.10; record
-- changes/planned/progression-rebalance.md Q22, Q23, Q24). Code: lua/privatewar/modules/progression/sh_rested.lua
-- (pure rules), sh_storage.lua (file and wire), init.lua and sv_storage.lua (server doubling, sources), cl_init.lua
-- (client accrual), ui_kit/sh_postmatch.lua and ui_kit/sh_progress.lua (view models).

---The rested pool in the client file: units of 1/1000 match-equivalent and the Unix time of the last play.
---@class PW.ProgressionRested
---@field pool integer 0..PW.Progression.RestedCapUnits
---@field seen? number Unix time of the last accrual or applied delta (nil: unknown, no gain until stamped)

---XP of one source in this match: a score event id, PW.Progression.SourceRewards (claimed rewards) or
---PW.Progression.SourceOther (PW.Progression.AddXP without an event).
---@class PW.ProgressionSource
---@field id string
---@field count integer gains from this source
---@field xp integer XP from this source before the rested bonus

---@class PW.ProgressionFile
---@field rested? PW.ProgressionRested local rested pool (forgeable, d.0)

---@class PW.ProgressionState
---@field rested? integer rested pool in units (the client upload, clamped; the server drains it)

---@class PW.ProgressionPending
---@field rested? integer rested units drained since the last delta

---@class PW.ProgressionDelta
---@field rested? integer rested units drained by this delta

---@class PW.ProgressionMatch
---@field rested? integer rested bonus XP of this match (included in xp)
---@field sources? table<string, PW.ProgressionSource> XP by source of this match

---@class PW.ProgressionSummary
---@field rested? integer rested bonus XP of the match (included in xp)
---@field sources? PW.ProgressionSource[] XP by source, largest first (the rested bonus is not a source)
---@field unlocks? string[] client only: unlock keys ("kind:id") opened during the match, sorted

---@class PW.ProgressionLocal
---@field unlocksBefore? table<string, boolean> unlock keys open at the start of the match (client)

---@class PW.PacingMatch
---@field rested integer rested bonus XP of the match (included in xp)

---@class PW.ProgressionLib
---@field RestedPerDay number match-equivalents gained per real day of absence (0.5)
---@field RestedCap number match-equivalents at most (4)
---@field RestedUnit integer pool units per match-equivalent (1000)
---@field RestedCapUnits integer RestedCap * RestedUnit
---@field RestedDay integer seconds per day
---@field SourceRewards string source id of claimed reward XP ("@rewards")
---@field SourceOther string source id of XP without a score event ("@other")
---@field MaxSources integer source entries per summary
---Internal, pure: a pool in units from a number or a { pool } table, clamped to 0..RestedCapUnits (bad values: 0).
---@field _CheckRested fun(raw: any): integer
---Internal, pure: the pool after the absence since rested.seen (clock set back: no gain; gap bounded by the cap),
---stamped with now.
---@field _RestedAccrue fun(rested: any, now: number): PW.ProgressionRested
---Internal, pure: the bonus XP of a gain (min(gain, pool in XP)) and the units it drains (never above the pool).
---@field _RestedBonus fun(pool: integer, gain: number, matchXp: number): integer, integer
---Internal, pure: the pool in match-equivalents.
---@field _RestedMatches fun(pool: any): number
---Internal (server): adds the rested bonus and drain of a gain to the pending delta and the match record.
---@field _TrackRested fun(store: PW.ProgressionStore, ply: Player, bonus: integer, drain: integer)
---Internal (server): counts a gain of a source in the match record.
---@field _TrackSource fun(store: PW.ProgressionStore, ply: Player, source: string, xp: number)
---Internal (client): unlock keys open now for the local player ("kind:id"; attachments "attachments:weapon:option").
---@field _OpenUnlocks? fun(): table<string, boolean>

---Rested pool for display.
---@class PW.UIRestedView
---@field fraction number pool / cap
---@field matches number match-equivalents left in the pool
---@field active boolean the pool is not empty
---@field label string plain wording, no near-miss framing

---One line of the postmatch lists.
---@class PW.UIPostmatchLine
---@field name string
---@field text string

---@class PW.UIPostmatchData
---@field xpLines? PW.UIPostmatchLine[] XP by source and the rested bonus
---@field unlockLines? PW.UIPostmatchLine[] unlocks opened in the match, then the next unlocks (neutral levels)

---@class PW.UIPostmatchLib
---@field SourceLabels table<string, string> labels of the non-event sources
---@field EmptyUnlocks string text of the unlock card without unlocks
---XP lines: the sources (largest first; "Name xN", "+XP"), then the rested bonus line when there was one; a summary
---without sources gives one "Match XP" line.
---@field XpLines fun(summary: PW.ProgressionSummary, nameOf?: PW.UINameOf): PW.UIPostmatchLine[]
---Unlock lines from "kind:id" keys: the name (attachments: "weapon option") and the kind label.
---@field UnlockLines fun(keys: string[], nameOf?: fun(kind: string, id: string): string): PW.UIPostmatchLine[]
---The next unlocks as neutral lines: "Next: name" and its level "LV n".
---@field NextLines fun(unlocks: PW.UIProgressUnlock[]): PW.UIPostmatchLine[]
---Whether a text uses near-miss framing ("almost", "only N", "N left", "to go", "so close", "just N more").
---@field NearMiss fun(text: string): boolean

---@class PW.UIProgressLib
---The rested pool as a bar fraction and a plain label.
---@field RestedView fun(pool: integer): PW.UIRestedView
