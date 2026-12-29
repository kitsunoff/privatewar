---@meta
---@class PW.Streak
---@field AIModel? string mounted model required by the native NPC
---@field AIHealth? number
---@field AIDamage? number
---@field AIRange? number
---@field AIFlight? boolean

---@class PW.StreakInstance
---@field AINPC? NPC
---@field AITrack? Entity
---@field AIProxy? NPC sentry-only native aim marker, never the player used for damage authorization
---@field AIHP? number
---@field AILock? Player
---@field AIReady? boolean
---@field AIExpires? number
---@field AIReplay? boolean
---@field AIPending? PW.AIShot
---@field AIBurst? integer
---@field AIResume? number

---@class PW.AIBullet : Bullet
---@field Src Vector
---@field Dir Vector

---@class PW.AIShot
---@field tick integer
---@field target? Player
---@field bullet PW.AIBullet

---@class PW.AIPlan
---@field start Vector
---@field station Vector
---@field facing Angle
---@field team integer
---@field speed? number

---@class PW.StreaksLib
---@field BindAI? fun(def: PW.Streak) server-only: bind native AI callbacks before registration
---@field _AI? PW.StreakAI server-only activation and selection

---@alias PW.AISightProbe fun(index: integer): boolean

---@class PW.StreakAI
---@field Protected fun(ply: Player): boolean
---@field Eligible fun(owner: Player, candidate: Player, alive: boolean, hostile: boolean, protected: boolean): boolean
---@field Choose fun(count: integer, cursor: integer, visible: PW.AISightProbe, budget?: integer): integer?, integer
---@field Scan fun(inst: PW.StreakInstance, npc: NPC, plan: PW.AIPlan, cursor: integer): Player?, integer
---@field Opponent fun(owner: Player, candidate: Entity): boolean
---@field Live fun(inst: PW.StreakInstance): boolean
---@field AimPoint fun(origin: Vector, center: Vector): Vector
---@field Lock fun(inst: PW.StreakInstance, npc: NPC, target?: Player)
---@field CanFire fun(inst: PW.StreakInstance, bullet: PW.AIBullet): boolean
---@field Intercept fun(inst: PW.StreakInstance, source: Entity, bullet: PW.AIBullet): boolean?
---@field Flush fun(inst: PW.StreakInstance, tick: integer)
---@field Damage fun(inst: PW.StreakInstance, victim: Entity, dmg: CTakeDamageInfo): boolean?
---@field Guard fun(inst: PW.StreakInstance)
---@field Ground fun(trace: TraceResult): boolean
---@field Edge fun(station: Vector, probe: fun(start: Vector, direction: Vector): Vector?): Vector?
---@field Arrived fun(position: Vector, station: Vector, speed?: number): boolean
---@field Ahead fun(npc: NPC, position: Vector, velocity: Vector): boolean
---@field Prepare fun(def: PW.Streak, owner: Player): PW.AIPlan?
---@field BotReady fun(def: PW.Streak, owner: Player): boolean
---@field Deploy fun(inst: PW.StreakInstance, owner: Player)
---@field Retire fun(inst: PW.StreakInstance)
---@field Sentry fun(owner: Player): PW.AIPlan?
---@field Flight fun(owner: Player): PW.AIPlan?
---@field Corridor fun(start: Vector, finish: Vector, prop?: Entity): boolean
