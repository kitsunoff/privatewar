---@meta

---@class PW.PostmatchEndpoint
---@field level integer
---@field into integer XP into the level
---@field need integer XP for the next level; 0 at the cap

---@class PW.PostmatchTrack
---@field start PW.PostmatchEndpoint
---@field finish PW.PostmatchEndpoint

---@class PW.PostmatchWeaponTrack : PW.PostmatchTrack
---@field class string
---@field xpBefore integer lifetime weapon XP before the gain
---@field xpAfter integer lifetime weapon XP after the gain

---@class PW.ProgressionPostmatchTail
---@field seq integer POSTMATCH phase sequence (0 for a non-network snapshot)
---@field account? PW.PostmatchTrack
---@field weapons PW.PostmatchWeaponTrack[] weapons credited XP, highest gain first

---@class PW.PostmatchStart
---@field xp number
---@field endpoint PW.PostmatchEndpoint
---@field earned number

---@class PW.ProgressionMatch
---@field accountStart? PW.PostmatchStart
---@field weaponStarts? table<string, PW.PostmatchStart>

---@class PW.ProgressionSummary
---@field postmatch? PW.ProgressionPostmatchTail
---@field sequenceUnlocks? PW.PostmatchUnlockFact[] client-only snapshot differences for the sequence

---@class PW.PostmatchUnlockFact
---@field key string
---@field class? string weapon class for options
---@field level? integer known required level, not inferred from the newest level

---@alias PW.TrackPostmatchXP
---| fun(store: PW.ProgressionStore, ply: Player, record: PW.ProgressionMatch, xp: number, class?: string)
---@alias PW.PostmatchProgress
---| fun(store: PW.ProgressionStore, ply: Player, record: PW.ProgressionMatch): PW.ProgressionPostmatchTail

---@class PW.ProgressionLib
---@field _BeginPostmatchUnlocks fun()
---@field _PostmatchUnlockFacts fun(summary: PW.ProgressionSummary)
---@field _TrackPostmatchXP PW.TrackPostmatchXP
---@field _PostmatchProgress PW.PostmatchProgress
---@field _EncodePostmatchTail fun(writer: PW.ProgressionWriter, tail: PW.ProgressionPostmatchTail)
---@field _DecodePostmatchSummary fun(reader: PW.ProgressionReader, bits: integer): PW.ProgressionSummary