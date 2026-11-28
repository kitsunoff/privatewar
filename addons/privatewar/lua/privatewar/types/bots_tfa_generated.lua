---@meta
-- Types of the generated TFA bot loadouts (T-3.7; changes/planned/tfa-integration.md section 5.8). Code: the module
-- bots_tfa_loadouts of the addon privatewar-tfa, a mirror of the ARC9 provider (types/bots_arc9_generated.lua).

---@class PW.TfaBotWeapon
---@field class string
---@field category? string
---@field knife boolean

---@class PW.TfaBotGenerationApi
---@field weapons fun(): PW.TfaBotWeapon[]
---@field slots fun(class: string): PW.Slot[]
---@field options fun(class: string, slot: string): PW.Option[]
---@field role fun(option: string, slotName: string?): string?
---@field validate fun(class: string, build: PW.Build): PW.Build, table<string, string>
---@field random fun(n: integer): integer
---Knives when the base has none (PW.BotLoadouts.InstalledFallbackKnives); empty or nil drops the pistol builds.
---@field fallbackKnives? fun(): string[]

---@class PW.TfaBotGenerationState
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

---@class PW.TfaBotLoadoutsLib
---@field Version integer
---@field Archetypes string[]
---@field Perks table<string, string[]>
---Slot names (PW.Tfa.SlotNames) that are bot accessory roles.
---@field Roles table<string, string>
---@field Available fun(tfa: TFALib?, adapter: PW.Adapter?): boolean
---@field DescribeWeapon fun(class: string, category: string?, kind: string?,
---  stored: table<string, any>): PW.TfaBotWeapon?
---"camo" for a cosmetic attachment; "optic", "muzzle", "grip" or "laser" from the name its own id gives (slotName
---when id is nil); nil otherwise (never ammunition, magazines or underbarrel launchers).
---@field OptionRole fun(att: table<string, any>?, slotName: string?, id: string?): string?
---@field Candidates fun(state: PW.TfaBotGenerationState?, map: string, enabled: boolean): PW.BotClassEntry[]
---@field Keep fun(state: PW.TfaBotGenerationState?, map: string): PW.TfaBotGenerationState?
---@field New fun(map: string, api: PW.TfaBotGenerationApi): PW.TfaBotGenerationState
---@field Step fun(state: PW.TfaBotGenerationState, now: PW.TfaBotClock, seconds: number, limit: integer): integer
---@field Start fun()
---@field Legal fun(entry: PW.BotClassEntry): boolean

---@alias PW.TfaBotClock fun(): number

---@class PW
---@field TfaBotLoadouts? PW.TfaBotLoadoutsLib
---@field _TfaBotLoadouts? PW.TfaBotGenerationState
