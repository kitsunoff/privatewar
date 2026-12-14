---@meta

---Internal (server): passive health timing for one damaged life.
---@class PW.HealthRegenWindow
---@field startsAt number
---@field granted integer

---Internal (server): reload-stable recovery windows and round latch.
---@class PW.HealthRegenStore
---@field hurt table<Player, PW.HealthRegenWindow>
---@field roundPaused boolean
