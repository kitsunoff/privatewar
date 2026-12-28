---@meta

---@class PW.SprintLife
---@field energy number seconds of sprint remaining
---@field pause number seconds until recovery
---@field exhausted boolean
---@field jumping boolean previous jump button state
---@field landing number grounded seconds until sprint unlocks
---@field blocked boolean last replicated sprint block

---@class PW
---@field _SprintLives? table<Player, PW.SprintLife> server-only, retained across reload
