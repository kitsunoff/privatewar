-- Offline lifecycle contract: execute the actual payload in a sandbox, without a network or engine.
---@type table<string, {delay:number,reps:integer,fn:fun()}>
local scheduled = {}
---@type table<string, {id:string,fn:fun(...)}>
local callbacks = {}
---@type string[]
local rows = {}
local now = 0
local function clock() return now end
---@param s string
local function record(s) rows[#rows + 1] = s end
---@param name string
---@param id string
---@param fn fun(...)
local function add(name, id, fn) callbacks[name] = {id = id, fn = fn} end
---@param name string
---@param id string
local function remove(name, id) assert(callbacks[name].id == id) callbacks[name] = nil end
---@param id string
---@param delay number
---@param reps integer
---@param fn fun()
local function schedule(id, delay, reps, fn) scheduled[id] = {delay = delay, reps = reps, fn = fn} end
---@param id string
local function unschedule(id) scheduled[id] = nil end
---@param id string
local function exists(id) return scheduled[id] ~= nil end
---@type table<string,any>[]
local decoded = {}
---@param row table<string,any>
local function encode(row) decoded[#decoded + 1] = row return row.kind end
local failSample = false
local function bots() if failSample then error('simulated sampling failure') end return {} end
local env = setmetatable({ print = record, SERVER = true, CurTime = clock,
    game = { GetMap = function() return 'test_map' end }, engine = { TickCount = function() return 120 end },
    player = { GetBots = bots }, PW = { Match = { GetPhase = function() return 'LOBBY' end } },
    util = { TableToJSON = encode }, hook = { Add = add, Remove = remove },
    timer = { Exists = exists, Create = schedule, Remove = unschedule }
}, { __index = _G })
local probe = assert(loadfile('scripts/deck/runtime-sample.lua'))
setfenv(probe, env)
probe()
local id, timerData = next(scheduled)
assert(id and timerData.delay >= 0.25 and timerData.reps > 0 and timerData.reps <= 120, 'finite cadence')
assert(callbacks.PlayerSpawn and callbacks.DoPlayerDeath and callbacks.PW_RoundStart, 'lifecycle observers')
for _ = 1, timerData.reps do now = now + timerData.delay timerData.fn() end
assert(next(callbacks) == nil and next(scheduled) == nil, 'no residual observers')
assert(rows[1]:match('begin') and rows[#rows]:match('end'), 'explicit bounded capture')
local ticks = 0
for _, line in ipairs(rows) do if line:match('frame$') then ticks = ticks + 1 end end
assert(ticks == timerData.reps, 'one frame per sample interval even without any bots')
probe()
local _, secondTimer = next(scheduled)
failSample = true
local nextListener = false
secondTimer.fn()
nextListener = true
assert(nextListener and rows[#rows]:match('runtime%-failed'), 'game listener continues after diagnostic error')
assert(next(scheduled) == nil and next(callbacks) == nil, 'failed capture releases its observers')
local facts = { active = 'gun', capacity = 51, reserve = 153, reloading = false, at = 30, cover = { at = 29 } }
local target = {}
local board = { tactics = facts, memory = {[target] = { ent = target, source = 'sound', visible = false, time = 29 }},
    target = target, behavior = { id = 'travel' }, goal = { reason = 'stuck', repaths = 2 }, intent = { buttons = 2 },
    difficulty = { ClassName = 'easy' }, personality = { ClassName = 'patient' } }
local function one() return 1 end
local function yes() return true end
local function gun() return 'gun' end
local weapon = { GetClass = gun, Clip1 = one, GetPrimaryAmmoType = one }
local bot = { UserID = one, EntIndex = one, IsBot = yes, Alive = yes, Team = one, GetObserverMode = one, GetPos = one,
    GetVelocity = function() return {Length = one} end, KeyDown = yes, GetActiveWeapon = function() return weapon end,
    GetAmmoCount = one }
---@type table[]
local roster = {}
for i = 1, 17 do roster[i] = bot end
local rich = setmetatable({ PW = { Match = env.PW.Match, ActiveMode = {ClassName = 'tdm'}, Bot = {Get = function() return board end} },
    player = {GetBots = function() return roster end}, bit = bit, IN_JUMP = 2, IsValid = yes }, {__index = env})
setfenv(probe, rich)
probe()
local _, richTimer = next(scheduled)
callbacks.PW_PhaseChange.fn('PREMATCH', 'LOBBY')
now = now + 1
richTimer.fn()
local sample = decoded[#decoded]
assert(sample.matchElapsed == 1 and sample.mode == 'tdm' and sample.map == 'test_map')
assert(sample.cachedCapacity == 51 and sample.cachedReserve == 153 and sample.cachedReloading == false)
assert(sample.tacticsAge == 1 and sample.coverAge == 2 and sample.targetVisible == false and sample.contactSource == 'sound')
assert(sample.intentJump and sample.goalReason == 'stuck' and sample.repaths == 2 and sample.difficulty == 'easy')
assert(sample.personality == 'patient' and sample.behaviorObservedFor == 0 and sample.behaviorChanged == nil)
local frame = decoded[#decoded - 16]
assert(frame.bots == 17 and frame.botsSkipped == 1)
facts.active = 'other'
board.behavior.id = 'engage'
now = now + 1
richTimer.fn()
local changed = decoded[#decoded - 15]
assert(changed.behaviorChanged and changed.behaviorObservedFor == 0 and changed.cachedCapacity == nil and changed.coverAge == nil)
print('runtime sampler lifecycle fixture passed')
