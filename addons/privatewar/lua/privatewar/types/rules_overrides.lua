---@meta

---@class PW.SprintReserve
---@field energy number
---@field pause number
---@field exhausted boolean
---@field jumping boolean
---@field landing number
---@field blocked boolean

---@class PW.RulesOverridesLib
---@field _Active fun(): boolean
---@field _Ready fun(): boolean
---@field _Set fun(active: boolean)
---@field _Fresh fun(): PW.SprintReserve
---@field _Step fun(state: PW.SprintReserve, dt: number, sprint: boolean, grounded: boolean, jump: boolean): boolean
---@field _Lives table<Player, PW.SprintReserve>

---@class PW
---@field RulesOverrides? PW.RulesOverridesLib
