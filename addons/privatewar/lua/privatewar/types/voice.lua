---@meta

---@class PW.VoiceLib
---@field Range number
---@field Enabled fun(): boolean
---@field BotStarted fun(ply: Player) Client: a playing bot channel became audible.
---@field BotEnded fun(ply: Player) Client: a bot channel stopped or became inaudible.
---@field Speakers fun(listener: Player, rows: Player[]): boolean Client: refill rows and return whether nonempty.
---@field All fun(): boolean
---@field InRange fun(listener: Player, speaker: Player, all: boolean): boolean
---@field Audible fun(listener: Player, speaker: Player, all: boolean): boolean
---@field Collect fun(listener: Player, playing: table<Player, boolean>, all: boolean, rows: Player[])

---@class PW
---@field Voice PW.VoiceLib?
