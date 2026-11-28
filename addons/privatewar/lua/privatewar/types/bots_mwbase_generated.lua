---@meta
-- Types of the generated MW Base bot loadouts (changes/in-progress/mwbase-integration.md section 10 question 4).
-- Code: the module bots_mwbase_loadouts of the addon privatewar-mwbase, a mirror of the TFA provider
-- (types/bots_tfa_generated.lua).

---@class PW.MwBaseBotWeapon
---@field class string
---@field category? string
---@field knife boolean

---@class PW.MwBaseBotGenerationApi
---@field weapons fun(): PW.MwBaseBotWeapon[]
---@field slots fun(class: string): PW.Slot[]
---@field options fun(class: string, slot: string): PW.Option[]
---@field role fun(option: string): string?
---@field validate fun(class: string, build: PW.Build): PW.Build, table<string, string>
---@field random fun(n: integer): integer
---Knives when the base has none (PW.BotLoadouts.InstalledFallbackKnives); empty or nil drops the pistol builds.
---@field fallbackKnives? fun(): string[]

---@class PW.MwBaseBotGenerationState
---@field map string
---@field version integer
---@field status "working"|"ready"|"failed"|"stale"
---@field entries PW.BotClassEntry[]
---@field job? thread
---@field error? string
---@field frames integer
---@field resumes integer
---@field totalSeconds number
---@field maxFrameSeconds number cooperative slice time, including indivisible addon calls

---@class PW.MwBaseBotLoadoutsLib
---@field Version integer
---@field Archetypes string[]
---@field Perks table<string, string[]>
---Lower-case substrings of an MW attachment Category and the bot accessory role each names.
---@field Roles { match: string, role: string }[]
---@field Available fun(atts: table<string, MwAttachment>?, adapter: PW.Adapter?): boolean
---@field DescribeWeapon fun(class: string, category: string?, kind: string?,
---  stored: table<string, any>): PW.MwBaseBotWeapon?
---"camo" for a cosmetic attachment (CosmeticChange); "optic", "muzzle", "grip", "stock" or "laser" from its Category;
---nil otherwise (never ammunition, magazines, perks or underbarrel launchers).
---@field OptionRole fun(att: MwAttachment?): string?
---@field Candidates fun(state: PW.MwBaseBotGenerationState?, map: string, enabled: boolean): PW.BotClassEntry[]
---@field Keep fun(state: PW.MwBaseBotGenerationState?, map: string): PW.MwBaseBotGenerationState?
---@field New fun(map: string, api: PW.MwBaseBotGenerationApi): PW.MwBaseBotGenerationState
---@field Step fun(state: PW.MwBaseBotGenerationState, now: PW.MwBaseBotClock, seconds: number, limit: integer): integer
---@field Start fun()
---@field Legal fun(entry: PW.BotClassEntry): boolean

---@alias PW.MwBaseBotClock fun(): number

---@class PW
---@field MwBaseBotLoadouts? PW.MwBaseBotLoadoutsLib
---@field _MwBaseBotLoadouts? PW.MwBaseBotGenerationState
