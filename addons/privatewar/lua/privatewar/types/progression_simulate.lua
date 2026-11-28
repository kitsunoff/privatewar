---@meta
-- Types of the pure pacing simulation (06-progression.md d.2 revision and d.4; record
-- changes/planned/progression-rebalance.md step 1). Code: lua/privatewar/modules/progression/ (sh_simulate.lua,
-- sh_simulate_plan.lua, sh_simulate_run.lua, sv_pacing.lua: the dev command).

---Parameters of one simulated model. kind "current" reads the curve fields, kind "rebalance" the core/tail fields.
---@class PW.SimModel
---@field kind "current"|"rebalance"
---@field maxLevel integer account level cap (55 current, 500 rebalance)
---@field openTwoFrom integer a category with at least this many weapons opens two at the start, else one
---@field xpBase? number current: XP to next level L is floor(xpBase * L ^ xpExp)
---@field xpExp? number
---@field maxWeaponLevel? integer current: weapon level cap
---@field weaponBase? number current: weapon XP to next level L is floor(weaponBase * L ^ weaponExp)
---@field weaponExp? number
---@field coreMatches? number rebalance: matches for the whole core (~120)
---@field minCoreLevels? integer rebalance: the core has at least this many levels (~96)
---@field mStart? number rebalance: matches for the first core level (0.5)
---@field mCap? number rebalance: matches for the last core level (2)
---@field tailMatches? number rebalance: matches per tail level (1.5)
---@field perCategory? integer rebalance: K weapons per category in the core (5)
---@field perLevel? integer rebalance: placed unlocks per core level at most (1)
---@field weaponMatches? number rebalance: matches to level one weapon fully (~20)
---@field fastUntil? integer rebalance: weapon levels up to this one cost the base amount (10)
---@field slowFactor? number rebalance: the last weapon level costs this times the base amount (3)
---@field firstMatches? number rebalance: the first weapon level step costs at most this many matches (1)
---@field weaponMin? integer rebalance: weapon cap lower bound (10)
---@field weaponMax? integer rebalance: weapon cap upper bound (40)
---@field starterLevel? integer rebalance: weapon level of the starter option (2)

---The built-in models.
---@class PW.SimModels
---@field current PW.SimModel
---@field rebalance PW.SimModel

---One weapon of the simulated content.
---@class PW.SimWeapon
---@field id string
---@field starter? boolean a weapon of a preset class: open at level 1
---@field level? integer current model: the account level the weapon unlocks at now (else the old spread computes it)
---@field slots integer[] non-cosmetic option count per slot, in slot order
---@field optionLevels? integer[] current model: the weapon levels of the options now (else per-slot old spread)

---What the simulation knows about the installed content.
---@class PW.SimContent
---@field categories table<string, PW.SimWeapon[]> weapons per category, weakest first
---@field extras table<string, integer[]> perks/streaks/equipment: the current unlock level per item (<= 1 = open)

---@class PW.SimOptions
---@field matches number N matches played (all with the chosen weapon)
---@field xpPerMatch? number account XP per match (default PW.Progression.SimDefaults.xpPerMatch)
---@field weaponXpPerMatch? number current model: weapon XP per match (default SimDefaults.weaponXpPerMatch)
---@field content PW.SimContent
---@field weapon? string id of the weapon whose level and options are reported

---Options of the dev command's table.
---@class PW.SimTableOptions
---@field xpPerMatch number
---@field weaponXpPerMatch number
---@field weapon? string
---@field points number[] the N of each row

---The current weapon levels of a weapon's options, per non-cosmetic slot.
---@alias PW.SimSlotsOf fun(class: string): integer[][]

---@alias PW.SimSet table<string, boolean>

---Pure: the content description from registry entities (weapons, extras, option levels per slot, starters).
---@alias PW.SimContentOf fun(l: PW.Entity[], x: PW.SimExtras, s: PW.SimSlotsOf, set: PW.SimSet): PW.SimContent

---Perks/streaks/equipment: the current unlock level per item.
---@alias PW.SimExtras table<string, integer[]>

---@class PW.SimCount
---@field open integer
---@field total integer

---Result of PW.Progression.Simulate.
---@class PW.SimResult
---@field kind string the model kind
---@field matches number
---@field level integer account level after the matches
---@field maxLevel integer
---@field coreLevels? integer rebalance: core length (the last level holding a gameplay unlock)
---@field weaponLevel integer level of the chosen weapon (1 without one)
---@field weaponCap integer
---@field weapons PW.SimCount open weapons of every category
---@field openWeapons string[] ids of the open weapons, sorted
---@field extras table<string, PW.SimCount> per extra kind
---@field options PW.SimCount options of the chosen weapon
---@field slotsOpen integer[] open options of the chosen weapon per slot

---Account levels of every unlock in one model.
---@class PW.SimPlan
---@field coreLevels? integer rebalance only
---@field steps number[] matches per account level step (index L: from L to L + 1)
---@field weapons table<string, integer> weapon id -> account level
---@field inCore table<string, boolean> rebalance: weapon id -> placed in the core (open at start included)
---@field extras table<string, integer[]> kind -> account level per item

---Weapon levels of the options of one weapon in one model.
---@class PW.SimOptionPlan
---@field cap integer weapon level cap
---@field steps number[] matches per weapon level step
---@field levels integer[] weapon level of each option in unlock order
---@field slots integer[] slot index of each option (same order)

---@class PW.ProgressionLib
---Shared, pure. The built-in simulation models (current curves and the approved rebalance).
---@field SimModels PW.SimModels
---Shared, pure. Default XP per match (9 900) and weapon XP per match (1 800) of the simulation.
---@field SimDefaults { xpPerMatch: number, weaponXpPerMatch: number }
---Shared, pure. Level and open unlocks after opts.matches matches in a model over a content description.
---@field Simulate fun(model: PW.SimModel, opts: PW.SimOptions): PW.SimResult
---Shared, pure. Account levels of every unlock of the content in a model.
---@field SimulatePlan fun(model: PW.SimModel, content: PW.SimContent): PW.SimPlan
---Shared, pure. Weapon levels of a weapon's options in a model.
---@field SimulateOptions fun(model: PW.SimModel, weapon: PW.SimWeapon): PW.SimOptionPlan
---@field _SimClamp fun(x: number, low: number, high: number): number
---@field _SimRound fun(x: number): integer
---@field _SimSum fun(list: number[]): number
---@field _SimCoreSteps fun(coreLevels: integer, model: PW.SimModel): number[]
---@field _SimAccountSteps fun(coreLevels: integer, model: PW.SimModel): number[]
---@field _SimWeaponCap fun(options: integer, model: PW.SimModel): integer
---@field _SimWeaponSteps fun(cap: integer, model: PW.SimModel): number[]
---@field _SimLevelOfCosts fun(total: number, costs: number[]): integer
---@field _SimXpCosts fun(steps: number[], xpPerMatch: number): integer[]
---@field _SimSpreadOld fun(n: integer, open: integer, cap: integer): integer[]
---@field _SimOpenCount fun(n: integer, model: PW.SimModel): integer
---@field _SimOptionCount fun(weapon: PW.SimWeapon): integer
---@field _SimPickEven fun(n: integer, k: integer): integer[]
---Pure: indices of the core weapons of a category (weakest first): every starter, then the remaining places of K
---evenly across the other weapons (the weakest and the strongest included).
---@field _SimCoreSet fun(list: PW.SimWeapon[], k: integer): table<integer, boolean>
---@field _SimSpreadEven fun(count: integer, first: integer, last: integer): integer[]
---@field _SimCurrentCosts fun(model: PW.SimModel): number[], number[]
---@field _SimTable fun(content: PW.SimContent, opts: PW.SimTableOptions): string[]
---@field _SimContentOf PW.SimContentOf
---Server: the simulation command body (privilege pw_progression_debug; the server console always may).
---@field _SimCommand fun(caller: Player?, args: string[], out?: fun(s: string), content?: PW.SimContent): boolean
