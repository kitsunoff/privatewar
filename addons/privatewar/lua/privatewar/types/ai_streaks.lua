---@meta
---@class PW.Streak
---@field AIModel? string mounted stock prop, not an autonomous engine NPC
---@field AIDamage? number
---@field AIRange? number
---@field AIFlight? boolean

---@class PW.StreakInstance
---@field AIProp? Entity

---@class PW.AIPlan
---@field start Vector
---@field station Vector
---@field facing Angle
---@field team integer

---@class PW.StreaksLib
---@field _AI? PW.StreakAI server-only activation and selection

---@class PW.StreakAI
---@field Protected fun(ply: Player): boolean
---@field Eligible fun(owner: Player, candidate: Player, alive: boolean, hostile: boolean, protected: boolean): boolean
---@field Choose fun(count: integer, cursor: integer, visible: fun(index: integer): boolean): integer?, integer
---@field Hit fun(id: string, damage: number, owner: Player, prop: Entity, victim: Player)
---@field Ground fun(trace: TraceResult): boolean
---@field Edge fun(station: Vector, probe: fun(start: Vector, direction: Vector): Vector?): Vector?
---@field Approach fun(start: Vector, station: Vector, fraction: number): Vector, boolean
---@field Prepare fun(def: PW.Streak, owner: Player): PW.AIPlan?
---@field BotReady fun(def: PW.Streak, owner: Player): boolean
---@field Deploy fun(inst: PW.StreakInstance, owner: Player)
---@field Retire fun(inst: PW.StreakInstance)
---@field Sentry fun(owner: Player): PW.AIPlan?
---@field Flight fun(owner: Player): PW.AIPlan?
---@field Corridor fun(start: Vector, finish: Vector, prop?: Entity): boolean
