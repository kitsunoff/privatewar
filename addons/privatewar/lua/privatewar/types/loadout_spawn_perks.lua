---@meta

---@class PW.SpawnPerks
---@field at number server CurTime at spawn
---@field phaseSeq integer replicated sequence of the LIVE phase
---@field perks string[]
---@field wildcards string[]

---@class PW.LoadoutLib
---@field _SpawnPerksChannel string
---@field _SpawnPerksMaxBytes integer maximum ID payload (does not include the timestamp and phase sequence)
---@field _EncodeSpawnPerks fun(perks: string[], wildcards: string[], allowOmissions?: boolean): string?
---@field _DecodeSpawnPerks fun(at: number, phaseSeq: integer, data: string): PW.SpawnPerks?
---@field _SendSpawnPerks fun(owner: Player) server, called after giving the spawn loadout
---@field _GetSpawnPerks? fun(): PW.SpawnPerks? client, read-only view of the last owner snapshot
