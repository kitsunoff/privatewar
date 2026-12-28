---@meta

---@class PW.PotatoProfile
---@field source string
---@field name string
---@field world string
---@field sound string
---@field hold string
---@field ammo string
---@field automatic boolean
---@field rpm number
---@field magazine integer
---@field pellets integer
---@field near number damage per pellet
---@field far number damage per pellet
---@field start number Hammer units
---@field finish number Hammer units
---@field spread number
---@field reload number
---@field pose? { right: number, up: number, pitch: number, roll: number }

---@class PW.PotatoRegistered
---@field class string
---@field adapter string
---@field stored table
---@field token string

---@class PW.PotatoLib
---@field active table<string, PW.PotatoRegistered>
---@field sources table<string, string>
---@field peers table<any, table<string, boolean>>
---@field _Definition fun(input: any): table<string, any>?
---@field _Damage fun(profile: PW.PotatoProfile, distance: number): number
---@field _StockAllowed fun(enabled: boolean, bot: boolean, build: any): boolean
---@field _Ready fun(peers: table<any, table<string, boolean>>, humans: any[], token: string): boolean
---@field _Report fun()
---@field _NoticeSource fun(sources: table<string, string>, runtime: string): string?

---@class PW
---@field Potato PW.PotatoLib
