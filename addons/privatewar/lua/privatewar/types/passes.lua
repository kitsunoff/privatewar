---@meta

---@class PW.PassDefinition : PW.Entity
---@field Name string
---@field Description string
---@field Price integer
---@field Icon? string
---@field Order? number
---@field Tiers PW.PassTier[]
---@field Challenges? string[]
---@field ChallengesPerWeek? integer

---@class PW.PassMilestoneModel
---@field id string a MODEL id, independent of the tier receipt
---@field name string display name even when the model is unavailable

---@class PW.PassTier
---@field id string
---@field xp integer
---@field reward PW.ChallengeReward
---@field milestoneModel? PW.PassMilestoneModel

---@class PW.Pass
---@field id string
---@field name string
---@field description string
---@field price integer
---@field icon? string
---@field order number
---@field tiers PW.PassTier[]
---@field total integer
---@field challenges table<string, boolean>
---@field count integer
---@field hasMilestoneModels? boolean

---@class PW.PassFileRow
---@field xp integer
---@field active? boolean
---@field weeks PW.ChallengeFileWeeks

---@class PW.PassFile
---@field v integer
---@field passes table<string, PW.PassFileRow>

---@class PW.PassServerPlayer
---@field file PW.PassFile
---@field xp table<string, integer>
---@field active? string
---@field publishedActive? string
---@field dirty table<string, boolean>
---@field pendingViews? table<string, boolean>
---@field claims table<string, boolean>
---@field badReward? table<string, boolean> pass ids blocked by a terminal reward error
---@field paidTiers? table<string, integer> latest tier acknowledgment to present once

---@class PW.PassUploadBatch
---@field total integer
---@field next integer
---@field untilTime number
---@field rows table<string, PW.PassFileRow>

---@class PW.PassTierView
---@field tier PW.PassTier
---@field into integer
---@field claimed boolean

---@class PW.PassState
---@field id string
---@field xp integer
---@field owned boolean
---@field active boolean
---@field save boolean
---@field completed? integer highest tier index reached by this notification, not a receipt
---@field saved? PW.ChallengeFileWeeks
---@field track? PW.ChallengeWireState

---@class PW.PassesLib
---@field MaxXP integer
---@field MaxStoredPasses integer
---@field MaxInstalledPasses integer
---@field FilePath string
---@field UploadName string
---@field ChoiceName string
---@field StateName string
---@field GetState fun(id: string): PW.PassState? client
---@field Choose fun(id: string): boolean client
---@field UploadMaxBytes integer
---@field UploadPartMaxBytes integer
---@field MaxUploadPart integer
---@field MaxUploadParts integer
---@field _StageUpload fun(batch: PW.PassUploadBatch?, index: integer, total: integer,
---    rows: table<string, PW.PassFileRow>?, now: number): PW.PassUploadBatch?, table<string, PW.PassFileRow>?
---@field StateMaxBytes integer
---@field _CleanPassRow fun(raw: any): PW.PassFileRow
---@field _ReadFile fun(raw: any): PW.PassFile?
---@field _StorePassRow fun(file: PW.PassFile, id: string, row: PW.PassFileRow): boolean
---@field _WriteUpload fun(rows: table<string, PW.PassFileRow>, write: PW.ChallengeWireWriter): boolean
---@field _ReadUpload fun(bits: integer, pull: PW.ChallengeWireReader): table<string, PW.PassFileRow>?
---@field _WriteState fun(state: PW.PassState, write: PW.ChallengeWireWriter)
---@field _ReadState fun(bits: integer, pull: PW.ChallengeWireReader): PW.PassState?
---@field _WriteChoice fun(id: string, write: PW.ChallengeWireWriter)
---@field _ReadChoice fun(bits: integer, pull: PW.ChallengeWireReader): string?
---@field MaxPassId integer
---@field MaxTiers integer
---@field _ValidId fun(id: any): boolean
---@field _Compile fun(id: string, raw: any, knownKind: fun(kind: string): boolean): PW.Pass?, string?
---@field _RouteXP fun(defs: PW.Pass[], xp: table<string, integer>, amount: integer, choice: string?,
---    owned: fun(id: string): boolean): table<string, integer>, string? updated choice after a completion
---@field _ActivePass fun(defs: PW.Pass[], xp: table<string, integer>, choice: string?,
---    owned: fun(id: string): boolean): PW.Pass?, integer?
---@field _NextActivePass fun(defs: PW.Pass[], xp: table<string, integer>, slot: integer,
---    updated: table<string, integer>?, owned: fun(id: string): boolean): PW.Pass?, integer?
---@field Definitions fun(): PW.Pass[]
---@field GetDefinition fun(id: string): PW.Pass?
---@field IsOwned fun(ply: Player, pass: PW.Pass): boolean
---@field _TierRows fun(pass: PW.Pass, xp: integer, claimed: fun(grant: string): boolean): PW.PassTierView[]
---@field _ChallengeXP fun(pass: PW.Pass, current: integer, bonus: integer): integer
---@field _CanPayTier? fun(ply: Player, claim: string): boolean server checks current ownership and threshold
---@field _QuoteTierReward fun(unlocks: PW.UnlocksLib, ply: Player, reward: PW.ChallengeReward, key: string):
---    PW.PassTierRewardQuote
---@field _SettleMilestoneModels fun(pass: PW.Pass, xp: integer, ply: Player, unlocks: PW.UnlocksLib,
---    store: PW.ProgressionStore) server only
---@field _ReconcileRewards fun(ply: Player, pass: PW.Pass, profile: PW.PassServerPlayer,
---    unlocks: PW.UnlocksLib, store: PW.ProgressionStore) server only
---@field _RewardXPFits fun(xp: integer?): boolean
---@field _ChallengeRewardsFit fun(ch: PW.ChallengesLib, template: PW.ChallengeTemplate): boolean

---@class PW
---@field Passes? PW.PassesLib

---@type PW.PassDefinition
PASS = nil
