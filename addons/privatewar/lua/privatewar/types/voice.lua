---@meta

---@class PW.VoiceLib
---@field Range number
---@field Playing table<Player, boolean>
---@field All fun(): boolean
---@field InRange fun(listener: Player, speaker: Player, all: boolean): boolean
---@field Audible fun(listener: Player, speaker: Player, all: boolean): boolean
---@field Collect fun(listener: Player, playing: table<Player, boolean>, all: boolean, rows: Player[])

---@class PW
---@field Voice PW.VoiceLib?
