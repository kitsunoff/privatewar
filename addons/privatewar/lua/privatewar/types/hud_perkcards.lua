---@meta

---@class PW.PerkCardDef
---@field Name string
---@field Group? number
---@field Icon? string

---@class PW.PerkCardDefs
---@field perks table<string, PW.PerkCardDef>
---@field wildcards table<string, PW.PerkCardDef>
---@field validIcon? fun(path: string): boolean

---@class PW.PerkCardRow
---@field name string
---@field group? number
---@field icon? string
---@field badge? string

---@class PW.PerkCardTiming
---@field duration number
---@field stagger number
---@field fade number

---@class PW.ChallengeToastBounds
---@field left number
---@field right number
---@field top number
---@field bottom number
---@field frame integer

---@class PW.HudLib
---@field _GetChallengeToastBounds? fun(): PW.ChallengeToastBounds? client; most recent painted toast bounds
---@field _PerkCardRoom fun(bottom: number, left: number, right: number, scale: number, frame: integer,
---toast?: PW.ChallengeToastBounds): number
---@field _PerkCardRows fun(perks: string[], wildcards: string[], defs: PW.PerkCardDefs): PW.PerkCardRow[]
---@field _PerkCardBottom fun(stockTop: number, padding: number, frame: integer, paintedFrame?: integer,
---paintedTop?: number): number
---@field _PerkCardSlots fun(rows: PW.PerkCardRow[], room: number, side: number, scale: number,
---offsets?: number[]): integer, integer, number
---@field _PerkCardAlpha fun(elapsed: number, index: integer, timing: PW.PerkCardTiming, count?: integer): number
---@field _PerkCardVisible fun(phase: PW.PhaseName, enabled: boolean, count: integer, elapsed: number,
---duration: number): boolean
