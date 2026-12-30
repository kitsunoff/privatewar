-- Offline fixture: fake only engine-facing reads and observe the real packaged payload.
local runtime = assert(loadfile('scripts/deck/runtime-sample.lua'))

---@param value any
---@return string
local function json(value)
    local kind = type(value)
    if kind == 'string' then return string.format('%q', value) end
    if kind ~= 'table' then
        assert(kind == 'boolean' or kind == 'number', 'wire allows only JSON values')
        return tostring(value)
    end
    ---@type string[], boolean
    local items, array = {}, #value > 0
    local object = value --[[@as table<any,any>]]
    for key, v in pairs(object) do
        if array then items[key] = json(v) else items[#items + 1] = json(key) .. ':' .. json(v) end
    end
    if array then return '[' .. table.concat(items, ',') .. ']' end
    table.sort(items)
    return '{' .. table.concat(items, ',') .. '}'
end

---@class HpCaptureFixture
---@field time number
---@field wall number
---@field tick integer
---@field phase string
---@field map string
---@field seed integer
---@field callbacks table<string,fun(...:any):any>
---@field rows HPCRow[]
---@field printed string[]
---@field bots HPCRow[]
---@field boards table<HPCRow,HPCRow>
---@field botsRead integer
---@field host HPCRow
---@field settings table<string,number>
---@field active HPCRow
---@field state HPCRow
---@field runtime HPCRow
---@field env {PW:HPCRow, _G:table?, PWDevHPCapture:HpCaptureHandle?}
---@field readError boolean?
---@field overflow boolean?
---@field wrongFinish boolean?
---@field event fun(name:string,...:any)
---@field arm fun():HpCaptureHandle
---@field start fun()
---@field step fun(t:number)
---@field finish fun(t:number)

---@return HpCaptureFixture
local function fixture()
    local f = { time = 10, wall = 50, tick = 600, phase = 'LOBBY', map = 'de_port', seed = 0,
        callbacks = {}, rows = {}, printed = {}, bots = {}, boards = {}, botsRead = 0 }
    ---@cast f HpCaptureFixture
    local v = { x = 10.126, y = -20.625, z = 42 }
    local actor = {
        UserID = function(self) return self.id end,
        EntIndex = function(self) return self.entity end,
        Team = function(self) return self.team end,
        IsBot = function(self) return self.bot end,
        IsPlayer = function() return true end,
        Alive = function(self) return self.alive end,
        GetObserverMode = function(self) return self.mode end,
        GetSolid = function(self) return self.solid end,
        IsSolid = function(self) return self.colliding == true end,
        GetMoveType = function(self) return self.move end,
        GetNoDraw = function(self) return self.noDraw end,
        IsFlagSet = function(self, flag) assert(flag == 256) return self.npcNoTarget end,
        GetNW2Bool = function(self, key) assert(key == 'pw_spectating') return self.spectating end,
        IsListenServerHost = function(self) return not self.bot end,
        GetPos = function(self) assert(self.bot, 'no human position') return v end,
        GetVelocity = function() return v end,
        EyeAngles = function() return { p = 0, y = 120 } end,
        Health = function(self) return self.alive and 100 or 0 end,
        KeyDown = function(_, key) return key == 1 end,
        GetActiveWeapon = function() return nil end,
    }
    ---@param fields HPCRow
    ---@return HPCRow
    local function player(fields) return setmetatable(fields, { __index = actor }) end
    f.host = player({ id = 1, entity = 1, team = 1002, bot = false, mode = 6, move = 10, solid = 2, alive = false,
        noDraw = true, npcNoTarget = true, spectating = true })
    for i = 1, 10 do
        local bot = player({ id = i + 1, entity = i + 20, team = i <= 5 and 1 or 2, bot = true,
            mode = 0, move = 2, alive = true, spectating = false })
        f.bots[i] = bot
        f.boards[bot] = { difficulty = { ClassName = 'veteran' }, personality = { ClassName = 'rusher' } }
    end
    f.settings = { timelimit = 300, scorelimit = 1000, zonetime = 60 }
    f.active = { ClassName = 'hardpoint', Setting = function(_, name) return f.settings[name] end }
    local hp = {}
    ---@type HPCRow
    local pw = {
        Match = { GetPhase = function() return f.phase end },
        Setting = function(name) return ({ ['bots.fill'] = 10, ['bots.difficulty'] = 'veteran' })[name] end,
        Hardpoint = hp, Bot = { Get = function(bot) return f.boards[bot] end },
        BotAim = { OwnsView = function(bot) return bot == f.bots[1] end },
        BotScheduler = { Default = { GetCounters = function() return { deferred = 3 } end } },
        BotNav = { RoundSeed = function() return f.seed end },
    }
    local function yes() return true end
    local env = setmetatable({ SERVER = true, PW = pw, IN_ATTACK = 1, IN_RELOAD = 2, MOVETYPE_LADDER = 9,
        TEAM_SPECTATOR = 1002, OBS_MODE_ROAMING = 6, OBS_MODE_NONE = 0, MOVETYPE_OBSERVER = 10,
        SOLID_NONE = 0, FL_NOTARGET = 256, bit = bit,
        IsValid = function(ent) return ent ~= nil end,
        GetConVar = function(key) if key == 'pw_dev' then return { GetBool = yes } end end,
        CurTime = function() return f.time end, SysTime = function() return f.wall end,
        game = { GetMap = function() return f.map end, SinglePlayer = function() return false end,
            IsDedicated = function() return false end, MaxPlayers = function() return 12 end },
        engine = { TickCount = function() return f.tick end },
        player = { GetHumans = function() return { f.host } end, GetBots = function()
            f.botsRead = f.botsRead + 1
            if f.readError then error('private input must not leak') end
            return f.bots
        end },
        hook = { Add = function(event, _, fn) assert(not f.callbacks[event]) f.callbacks[event] = fn end,
            Remove = function(event) f.callbacks[event] = nil end },
        timer = { Exists = function() return false end, Create = function() end },
        util = { TableToJSON = function(row)
            ---@cast row HPCRow
            if row.kind then f.rows[#f.rows + 1] = row end
            if f.overflow and row.kind == 'sample' then return string.rep('x', 50000) end
            return json(row)
        end },
        print = function(line) f.printed[#f.printed + 1] = tostring(line) .. '\n' end,
    }, { __index = _G })
    f.env = env
    f.env._G = f.env
    local zones = { 'Middle', 'BombsiteA', 'House', 'Alley' }
    ---@param state HPCRow
    ---@param revision integer
    function hp.PublicSnapshot(state, revision)
        local visit, origin = assert(tonumber(state.visit)), assert(tonumber(state.startedAt))
        return { generation = state.generation, revision = revision, active = not state.finished, visit = state.visit,
            zone = { id = zones[(visit - 1) % 4 + 1], pos = v, radius = 160, above = 96, below = 16 },
            zoneEndsAt = origin + visit * 60, matchEndsAt = state.matchEndsAt,
            scores = { 1, 0 }, control = 1, contested = false }
    end
    function f.event(name, ...)
        local fn = f.callbacks[name]
        if fn then assert(fn(...) == nil, 'observer must not answer hooks') end
    end
    function f.arm()
        setfenv(runtime, f.env)
        runtime({ profile = 'hp', build = '3eea3bf' }, function(config, tag)
            local payload = assert(loadfile('scripts/deck/hp-capture.lua'))
            return setfenv(payload, f.env)(config, tag)
        end)
        assert(f.env.PWDevHPCapture and f.callbacks.Tick, 'opt-in HP profile did not arm a Tick observer')
        return assert(f.env.PWDevHPCapture)
    end
    function f.start()
        local from = f.phase
        f.time, f.wall, f.phase = 30, 70, 'PREMATCH'
        if from == 'LOBBY' then f.event('PW_PhaseChange', 'PREMATCH', 'LOBBY') end
        pw.ActiveMode = f.active
        f.event('Tick')
        assert(#f.rows == 0, 'no data before play')
        f.time, f.wall, f.phase = 45, 85, 'LIVE'
        f.event('PW_PhaseChange', 'LIVE', 'PREMATCH')
        f.state = { startedAt = 45, matchEndsAt = 345, generation = 2, visit = 1,
            rules = { pointTime = 60, scoreLimit = 1000, matchTime = 300 } }
        f.runtime = { state = f.state, revision = 1 }
        f.active._Hardpoint = f.runtime
        f.event('PW_MatchStart')
        f.seed = 771 -- The navigation owner's notification can run after the observer's listener.
        assert(#f.rows == 0, 'do not serialize until other match-start listeners have committed')
    end
    function f.step(t)
        f.time, f.wall, f.tick = 45 + t, 85 + t * 1.01, f.tick + 1
        f.state.visit = math.floor(t / 60) + 1
        f.runtime.revision = f.state.visit
        f.event('Tick')
    end
    function f.finish(t)
        f.time, f.wall, f.active._Hardpoint = 45 + t, 85 + t * 1.01, nil
        f.state.finished = true
        local result = { reason = 'Hardpoint', teams = true, draw = false, winner = 1,
            standings = { { id = 1, score = 2 }, { id = 2, score = 1 } } }
        if not f.wrongFinish then f.state.lastAt, f.state.effects = f.time, { finish = result } end
        f.event('PW_MatchEnd', result)
    end
    return f
end

local f = fixture()
local capture = f.arm()
assert(not pcall(capture.Page, 1), 'no export during capture')
f.start()
local bot, target, empty = f.bots[1], f.bots[6], f.bots[3]
local board = f.boards[bot]
local vv = { x = 17, y = 3, z = 0 }
local contact = { ent = target, pos = vv, time = 44, visible = true, source = 'sight' }
board.contacts, board.memory, board.target = { contact }, { [target] = contact }, target
board.behavior = { id = 'fight', reason = 'resume' }
board.debug = { brain = { stack = { 'objective', 'fight' }, scores = {
    fight = { rank = 30, weight = 0.8, at = 44.5 }, old = { weight = 0, at = 42 },
} }, aim = { fire = false, err = 1.25 } }
board.intent = { buttons = 1, move = vv, sprint = true }
board.goal = { point = vv, projected = vv, status = 'moving', repaths = 2 }
board.path = { points = { vv }, index = 1 }
board.order = { id = 'hp_2_1', type = 'hold', since = 44, priority = 1, objective = { pos = vv, revision = 1 } }
board.tactics = { cover = { pos = vv, peek = vv, at = 44 }, reloading = false, at = 44 }
empty.alive = false
f.event('EntityFireBullets', bot)
f.event('EntityFireBullets', f.host)
f.step(0.015)
local begin, frame, sample = f.rows[1], f.rows[2], f.rows[3]
assert(begin.kind == 'begin' and begin.playAt == 45 and begin.generation == 2 and #begin.roster == 10)
assert(begin.routeSeed == 771)
assert(frame.kind == 'frame' and frame.i == 0 and frame.phase == 'LIVE' and frame.observer.npcNoTarget)
assert(frame.scheduler.deferred == 3 and frame.deadline == 345 and frame.zoneDeadline == 105)
assert(sample.kind == 'sample' and sample.i == 0 and sample.id == 2 and sample.life == 0 and sample.bullets == 1)
assert(sample.p[1] == 10.125 and sample.eye[2] == 120 and sample.v[2] == -20.625 and sample.aimOwnsView)
assert(sample.action == 'fight' and sample.reason == 'resume' and sample.stack[2] == 'fight')
assert(sample.eval[1][2] == 30 and sample.eval[1][4] > 0.5 and sample.evalIneligible[1][1] == 'old')
assert(sample.contact.p[1] == 17 and sample.target == 7 and sample.visibleCount == 1 and sample.aim.fire == false)
assert(sample.attackIntent and sample.attackHeld and sample.sprint and sample.cover.peek[2] == 3)
assert(sample.order.revision == 1 and sample.goal.instance == 1 and sample.waypoint[1] == 17)
assert(f.rows[5].alive == false and f.rows[5].health == 0, 'dead bots are still sampled')
local readCount = f.botsRead
f.step(0.030)
assert(#f.rows == 12 and f.botsRead == readCount, 'no duplicate frames or per-tick roster reads')
f.event('PlayerSpawn', bot)
for i = 1, 299 do f.step(i + 0.015) end
assert(f.rows[14].life == 1 and f.rows[14].bullets == 0 and f.rows[14].goal.instance ~= 1)
assert(f.rows[2 + 240 * 11].visit == 5 and f.rows[2 + 240 * 11].zone == 'Middle')
assert(f.callbacks.Tick and #f.rows == 3301, 'wait for the confirmed deadline and result')
f.finish(300.02)
local terminal = f.rows[#f.rows]
assert(terminal.status == 'ok' and terminal.cleanup and terminal.omitted == 0 and terminal.frames == 300)
assert(terminal.samples == 3000 and terminal.result.winner == 1 and terminal.t > 300 and not next(f.callbacks))
local info = capture.Status()
---@type integer, string[]
local size, expected = 0, {}
for _, row in ipairs(f.rows) do
    assert(row.schema == 2 and row.run == terminal.run)
    expected[#expected + 1] = json(row) .. '\n'
end
for i = 1, info.pages do
    local page = capture.Page(i)
    assert(page == capture.Page(i) and #page < 48 * 1024 and page:sub(-1) == '\n', 'retriable whole JSONL pages')
    size = size + #page
    f.printed[i] = page
end
assert(table.concat(f.printed) == table.concat(expected) and size == info.bytes and info.rows == 3302)
assert(terminal.bytes == size - #expected[#expected])
capture.Discard(terminal.run)
assert(not f.env.PWDevHPCapture and not pcall(capture.Page, 1), 'explicit owned discard clears retained pages')

---@param reason string
---@param action fun(run:HpCaptureFixture,handle:HpCaptureHandle)
---@param frames integer
local function failure(reason, action, frames)
    local run = fixture()
    local handle = run.arm()
    run.start()
    action(run, handle)
    local last = run.rows[#run.rows]
    assert(last.status == 'aborted' and last.reason == reason and last.cleanup and not next(run.callbacks), reason)
    assert(last.frames == frames and last.samples == frames * 10 and last.omitted == 3000 - last.samples, reason)
    local final = handle.Status()
    assert(not handle.Page(final.pages):find('private input', 1, true), 'error details must not enter the export')
end

failure('observer', function(run) run.host.colliding = true run.step(0.01) end, 0)
failure('observer_spawn', function(run) run.event('PlayerSpawn', run.host) end, 0)
failure('roster', function(run) run.bots[2].entity = 100 run.step(0.01) end, 0)
failure('runtime', function(run) run.state.generation = 3 run.step(0.01) end, 0)
failure('map', function(run) run.map = 'gm_construct' run.step(0.01) end, 0)
failure('reload', function(run) run.event('PW_RegistriesLoaded') end, 0)
failure('error', function(run) run.readError = true run.step(0.01) end, 0)
failure('overflow', function(run) run.overflow = true run.step(0.01) end, 0)
failure('manual', function(_, handle) handle.Abort(handle.Status().run) end, 0)
failure('early_finish', function(run) run.step(0.01) run.finish(0.10) end, 1)
failure('no_result', function(run) run.step(0.01) run.wrongFinish = true run.finish(300.02) end, 1)
failure('missing_bins', function(run)
    run.step(0.01) run.step(2.01)
    assert(run.rows[13].i == 2, 'no fabricated frame for skipped bin')
    run.finish(300.02)
end, 2)

local invalid = fixture()
invalid.host.team = 1
local ok, failureText = pcall(invalid.arm)
assert(not ok and tostring(failureText):find('observer', 1, true) and not next(invalid.callbacks),
    'admission is separate')
local early = fixture()
early.phase, early.env.PW.ActiveMode = 'PREMATCH', early.active
-- Flags do not substitute for no collision and an actual observer mode.
early.host.alive, early.host.noDraw = true, false
early.arm()
early.start()
early.step(0.01)
assert(early.rows[2].observer.alive == true and early.rows[2].observer.noDraw == false, 'publish actual engine facts')
print('Hardpoint capture offline lifecycle and transfer fixture passed')
