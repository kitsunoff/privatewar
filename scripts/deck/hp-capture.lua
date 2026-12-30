-- Bundled with runtime-sample.lua as its explicit HP profile. This observer never admits, respawns, or moves anyone.
---@class HpCaptureHandle
---@field Status fun(): HpCaptureStatus
---@field Page fun(index:integer): string
---@field Abort fun(expectedRun:string)
---@field Discard fun(expectedRun:string)

---@class HpCaptureStatus
---@field schema integer
---@field status string
---@field reason string?
---@field run string
---@field pages integer
---@field bytes integer
---@field rows integer
---@field frames integer
---@field samples integer
---@alias HPCRow table<string,any>
---@alias HPCStudies table<integer,{actor:Player,entity:integer,team:integer,life:integer}>
---@alias HPCGoals table<integer,{goal:PW.BotGoal,instance:integer}>
---@alias HPCDebug {brain:{stack:string[],scores:table<string,PW.BotEval>}?, aim:PW.BotAimState?}

---@type {profile:string, build:string}, string
local config, tag = ...
local key = 'PWDevHPCapture'
local bins, expectedBots = 300, 10
local maxRows, maxBytes, pageLimit, endReserve = 8000, 8 * 1024 * 1024, 48 * 1024 - 2, 2048
local evalLimit, stackLimit, contactLimit = 32, 16, 16
local names = { 'Middle', 'BombsiteA', 'House', 'Alley' }
local build = config.build
local dev = GetConVar('pw_dev')
assert(dev and dev:GetBool(), 'HP capture requires the server dev bridge')
assert(type(build) == 'string' and #build >= 7 and #build <= 40 and build:match('^[a-f0-9]+$'), 'invalid build label')
assert(game.GetMap() == 'de_port' and not game.SinglePlayer() and not game.IsDedicated()
    and game.MaxPlayers() >= expectedBots + 1, 'HP capture requires a multiplayer de_port listen server')
local armPhase = PW.Match.GetPhase()
assert(armPhase == 'LOBBY' or (armPhase == 'PREMATCH' and PW.ActiveMode and PW.ActiveMode.ClassName == 'hardpoint'),
    'HP capture must arm from LOBBY or early Hardpoint PREMATCH')
assert(not rawget(_G, key), 'discard the previous HP capture first')

---@param n any
---@return number?
local function number(n)
    if type(n) == 'number' and n == n and math.abs(n) < math.huge then return n end
end

---@param value any
---@return string?
local function token(value)
    if type(value) == 'string' and #value <= 96 and value:match('^[a-zA-Z0-9_.%-]+$') then return value end
end

---@param value any
---@return string?
local function reasonText(value)
    if type(value) == 'string' and #value <= 80 and value:match('^[a-zA-Z0-9_ ,.=%%%-]+$') then return value end
end

---@param value any
---@return number?
local function quantize(value)
    local n = number(value)
    if n then return math.floor(n * 8 + 0.5) / 8 end
end

---@param value Vector?
---@return number[]?
local function xyz(value)
    if not value then return nil end
    local x, y, z = quantize(value.x), quantize(value.y), quantize(value.z)
    if x and y and z then return { x, y, z } end
end

---@param value Angle?
---@return number[]?
local function angles(value)
    if not value then return nil end
    local p, y = quantize(value.p), quantize(value.y)
    if p and y then return { p, y } end
end

---@param now number
---@param at any
---@return number?
local function age(now, at)
    local time = number(at)
    if time and time <= now then return now - time end
end

---@return Player?
local function hostPlayer()
    local humans = player.GetHumans()
    local host = humans[1]
    if #humans == 1 and IsValid(host) and host:IsListenServerHost() then return host end
end

---@param host Player?
---@return HPCRow?
local function observer(host)
    if not host or not IsValid(host) then return nil end
    local row = { id = host:UserID(), team = host:Team(), mode = host:GetObserverMode(), alive = host:Alive(),
        solid = host:GetSolid(), move = host:GetMoveType(), spectating = host:GetNW2Bool('pw_spectating', false),
        noDraw = host:GetNoDraw(), npcNoTarget = host:IsFlagSet(FL_NOTARGET), notSolid = not host:IsSolid() }
    -- A roaming player can retain SOLID_BBOX while FSOLID_NOT_SOLID makes IsSolid() false.
    if row.team == TEAM_SPECTATOR and row.mode == OBS_MODE_ROAMING and row.move == MOVETYPE_OBSERVER and row.spectating
        and row.npcNoTarget and row.notSolid then return row end
end

---@type Player?
local host = hostPlayer()
local observerId = assert(observer(host), 'observer not already admitted and parked').id
local function admitted()
    local tx = PW._Match and PW._Match.introActors
    return host ~= nil and tx and (tx.actors[host] ~= nil or tx.spawning == host)
end
assert(not admitted(), 'observer is in the intro participant roster')
local armedAt = SysTime()
local run = ('de_port:%d:%d:%d'):format(os.time(), engine.TickCount(), math.floor(armedAt * 1000000))
---@type number?, number?, integer?, number?
local playAt, wallAt, generation, deadline
---@type PW.HardpointMode?, PW.HardpointRuntime?, HPCRow?
local mode, runtime, settings
---@type string, string?
local stage, abortReason = 'armed', nil
---@type boolean, boolean, integer?, integer
local prematch, began, lastTick, lastBin = armPhase == 'PREMATCH', false, nil, -1
---@type integer, integer, integer, integer, number, number
local frames, samples, bytes, rowCount, serializationMs, maxFrameMs = 0, 0, 0, 0, 0, 0
---@type string[], string[], integer
local pages, pending, pendingBytes = {}, {}, 0
---@type string[], HPCStudies, HPCRow[], table<integer,integer>, table<integer,integer>, HPCGoals
local hooks, studies, roster, shots, deaths, goals = {}, {}, {}, {}, {}, {}

local function verifiedObserver()
    if hostPlayer() ~= host then return nil end
    local facts = observer(host)
    if facts and facts.id == observerId then return facts end
end

---@param batch string[]
---@param reserve integer
local function store(batch, reserve)
    ---@type integer
    local size = 0
    for _, line in ipairs(batch) do
        if #line > pageLimit then return false end
        size = size + #line
    end
    ---@type integer
    local totalBytes = bytes + size
    if totalBytes > maxBytes - reserve or rowCount + #batch > maxRows - (reserve > 0 and 1 or 0) then return false end
    for _, line in ipairs(batch) do
        if pendingBytes + #line > pageLimit then
            pages[#pages + 1] = table.concat(pending)
            pending, pendingBytes = {}, 0
        end
        pending[#pending + 1] = line
        pendingBytes = pendingBytes + #line
    end
    bytes = totalBytes
    rowCount = rowCount + #batch
    return true
end

---@param kind string
---@param row table<string,any>
---@return string
local function encode(kind, row)
    row.kind, row.schema, row.run = kind, 2, run
    local started = SysTime()
    local json = util.TableToJSON(row, false)
    assert(type(json) == 'string' and #json > 0 and not json:find('[\r\n]'), 'invalid compact JSON')
    serializationMs = serializationMs + (SysTime() - started) * 1000
    return json .. '\n'
end

---@param value any
---@return HPCRow?
local function resultOf(value)
    if type(value) ~= 'table' or value.reason ~= 'Hardpoint' or value.teams ~= true or type(value.draw) ~= 'boolean'
        or type(value.standings) ~= 'table' or #value.standings ~= 2 then return nil end
    ---@type PW.Standing[]
    local standings = value.standings
    local a, b = standings[1], standings[2]
    if type(a) ~= 'table' or type(b) ~= 'table' then return nil end
    local first, second = number(a.id), number(b.id)
    if (first ~= 1 and first ~= 2) or second ~= 3 - first then return nil end
    local x, y = number(a.score), number(b.score)
    if not x or not y or x < y or y < 0 or x % 1 ~= 0 or y % 1 ~= 0 or x > 1000 then return nil end
    local draw = value.draw == true
    if draw ~= (x == y) or (draw and value.winner ~= nil) or (not draw and value.winner ~= first) then return nil end
    return { reason = 'Hardpoint', teams = true, draw = draw, winner = number(value.winner),
        standings = { { id = first, score = x }, { id = second, score = y } } }
end

---@param reason string?
---@param result? table<string,any>
local function finish(reason, result)
    if stage ~= 'armed' and stage ~= 'capturing' then return end
    stage, abortReason = reason and 'aborted' or 'ok', reason
    for _, event in ipairs(hooks) do hook.Remove(event, tag) end
    hooks, studies, roster, shots, deaths, goals = {}, {}, {}, {}, {}, {}
    mode, runtime, settings, host = nil, nil, nil, nil
    local ok, line = pcall(encode, 'end', { status = stage, reason = reason, cleanup = true, frames = frames,
        t = playAt and CurTime() - playAt, tick = engine.TickCount(), wall = wallAt and SysTime() - wallAt,
        samples = samples, omitted = bins * expectedBots - samples, bytes = bytes, result = result,
        deadline = deadline, serializationMs = serializationMs, maxFrameMs = maxFrameMs })
    if not ok or #line > endReserve or not store({ line }, 0) then stage, abortReason = 'aborted', 'end_encode' end
    if pendingBytes > 0 then pages[#pages + 1] = table.concat(pending) end
    pending, pendingBytes = {}, 0
end

---@param event string
---@param fn fun(...)
local function observe(event, fn)
    hooks[#hooks + 1] = event
    hook.Add(event, tag, function(...)
        local ok = pcall(fn, ...)
        if not ok then finish('error') end
        -- Never return a value to gameplay hooks, even on failure.
    end)
end

---@param initial boolean
local function readRoster(initial)
    local bots = player.GetBots()
    if #bots ~= expectedBots then return false end
    ---@type integer, table<integer,true>
    local first, seen = 0, {}
    for _, bot in ipairs(bots) do
        local id, entity, side = bot:UserID(), bot:EntIndex(), bot:Team()
        local board = PW.Bot and PW.Bot.Get(bot)
        if not IsValid(bot) or not bot:IsBot() or not board or not board.difficulty
            or board.difficulty.ClassName ~= 'veteran' or (side ~= 1 and side ~= 2) or seen[id]
            or type(id) ~= 'number' or id <= 0 or id == observerId
            or type(entity) ~= 'number' or entity <= 0 then return false end
        seen[id] = true
        if side == 1 then first = first + 1 end
        if initial then
            roster[#roster + 1] = { id = id, entity = entity, team = side, difficulty = 'veteran',
                personality = board.personality and token(board.personality.ClassName), initialP = xyz(bot:GetPos()) }
            studies[id] = { actor = bot, entity = entity, team = side, life = 0 }
        else
            local prior = studies[id]
            if not prior or prior.actor ~= bot or prior.entity ~= entity or prior.team ~= side then return false end
        end
    end
    if initial then table.sort(roster, function(a, b) return a.id < b.id end) end
    return first == 5
end

---@param row HPCRow
---@param brain {stack:string[], scores:table<string,PW.BotEval>}
---@param now number
local function evals(row, brain, now)
    if brain.stack then
        ---@type string[]
        local stack = {}
        row.stack, row.stackTruncated = stack, #brain.stack > stackLimit
        for i = math.max(1, #brain.stack - stackLimit + 1), #brain.stack do
            local id = token(brain.stack[i])
            if id then stack[#stack + 1] = id else row.stackTruncated = true end
        end
    end
    if not brain.scores then return end
    ---@type string[]
    local ids = {}
    ---@type (string|number)[][], (string|number)[][]
    local ranked, unranked = {}, {}
    row.eval, row.evalIneligible, row.evalTruncated = ranked, unranked, false
    local seen = 0
    for id in pairs(brain.scores) do
        if seen == evalLimit then row.evalTruncated = true break end
        seen = seen + 1
        if token(id) then ids[#ids + 1] = id else row.evalTruncated = true end
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local ev = brain.scores[id]
        local weight, elapsed, rank = number(ev.weight), age(now, ev.at), number(ev.rank)
        if weight and elapsed and rank then
            ranked[#ranked + 1] = { id, rank, weight, elapsed }
        elseif weight and elapsed and ev.rank == nil then
            unranked[#unranked + 1] = { id, weight, elapsed }
        else row.evalTruncated = true end
    end
end

---@param row HPCRow
---@param board PW.BotBoard
---@param pos Vector
---@param now number
---@param actorIds table<Entity,integer>
local function contactOf(row, board, pos, now, actorIds)
    local target = board.target
    row.hasTarget, row.target = target ~= nil, actorIds[target]
    local selected = target and board.memory and board.memory[target]
    if selected and (selected.ent ~= target or not actorIds[target]) then selected = nil end
    ---@type PW.BotContact?, number?
    local nearest, nearestD
    local contacts = board.contacts or {}
    if board.contacts then row.visibleCount, row.contactsTruncated = 0, #contacts > contactLimit end
    for i = 1, math.min(contactLimit, #contacts) do
        local c = contacts[i]
        if c.visible and actorIds[c.ent] then row.visibleCount = row.visibleCount + 1 end
        if not selected and c.pos and actorIds[c.ent] then
            local x, y, z = c.pos.x - pos.x, c.pos.y - pos.y, c.pos.z - pos.z
            local distance = x * x + y * y + z * z
            if nearestD == nil or distance < nearestD then
                nearest, nearestD = c, distance
            end
        end
    end
    local c = selected or nearest
    if c then row.contact = { id = actorIds[c.ent], chosenTarget = selected ~= nil, p = xyz(c.pos),
        age = age(now, c.time), visible = c.visible, source = token(c.source) } end
end

---@param row HPCRow
---@param board PW.BotBoard
---@param now number
---@param pos Vector
---@param actorIds table<Entity,integer>
local function cachedBot(row, board, now, pos, actorIds)
    local behavior, intent, debug = board.behavior, board.intent, board.debug --[[@as HPCDebug?]]
    row.action, row.reason = behavior and token(behavior.id), behavior and reasonText(behavior.reason)
    if debug and debug.brain then evals(row, debug.brain, now) end
    local aim = debug and debug.aim
    if aim then row.aim = { fire = aim.fire, err = number(aim.err), focus = number(aim.focus),
        tolerance = number(aim.tolerance), part = token(aim.part), blockedFor = age(now, aim.blockedSince) } end
    if intent then
        local buttons = number(intent.buttons)
        row.intent = { move = xyz(intent.move), drive = xyz(intent.drive), view = angles(intent.view),
            viewTarget = angles(intent.viewTarget), buttons = buttons, stance = token(intent.stance) }
        row.sprint, row.attackIntent = intent.sprint == true, buttons and bit.band(buttons, IN_ATTACK) ~= 0
    end
    local order = board.order
    if order and order.objective then row.order = { id = token(order.id), type = token(order.type),
        priority = number(order.priority), since = number(order.since), revision = number(order.objective.revision),
        p = xyz(order.objective.pos) } end
    local facts = board.tactics
    if facts then
        row.tacticsAge = age(now, facts.at)
        if row.weapon and facts.active == row.weapon then row.cachedReloading = facts.reloading end
        local cover = facts.cover
        if cover then row.cover = { p = xyz(cover.pos), peek = xyz(cover.peek), age = age(now, cover.at) } end
    end
    contactOf(row, board, pos, now, actorIds)
end

---@param ordinal integer
---@param id integer
---@param now number
---@param t number
---@param tick integer
---@param bin integer
---@param actorIds table<Entity,integer>
local function sample(ordinal, id, now, t, tick, bin, actorIds)
    local entry = studies[id]
    local bot = entry.actor
    local pos, board = bot:GetPos(), assert(PW.Bot.Get(bot))
    ---@type HPCRow
    local row = { i = bin, t = t, tick = tick, id = id, entity = entry.entity, team = entry.team, life = entry.life,
        alive = bot:Alive(), observer = bot:GetObserverMode(), spectating = bot:GetNW2Bool('pw_spectating', false),
        p = assert(xyz(pos)), v = assert(xyz(bot:GetVelocity())), eye = assert(angles(bot:EyeAngles())),
        health = bot:Health(), ladder = bot:GetMoveType() == MOVETYPE_LADDER, attackHeld = bot:KeyDown(IN_ATTACK),
        reloadHeld = bot:KeyDown(IN_RELOAD), bullets = shots[id] or 0, deathEvents = deaths[id] or 0 }
    if PW.BotAim and PW.BotAim.OwnsView then row.aimOwnsView = PW.BotAim.OwnsView(bot) end
    local weapon = bot:GetActiveWeapon()
    if IsValid(weapon) then row.weapon, row.clip = token(weapon:GetClass()), weapon:Clip1() end
    cachedBot(row, board, now, pos, actorIds)
    local goal, path = board.goal, board.path
    if goal then
        local prev = goals[id]
        local instance = prev and rawequal(prev.goal, goal) and prev.instance or bin * expectedBots + ordinal
        goals[id] = { goal = goal, instance = instance }
        row.goal = { instance = instance, p = xyz(goal.point), projected = xyz(goal.projected),
            status = token(goal.status),
            reason = reasonText(goal.reason), repaths = number(goal.repaths), priority = token(goal.priority),
            radius = number(goal.radius), since = number(goal.since) }
        local follower = goal.status == 'moving' and PW._BotGoal and PW._BotGoal.states[bot]
        if follower and follower.stuck then row.goal.stuckRung = number(follower.stuck.level) end
    else goals[id] = nil end
    if path and path.points then row.waypoint = xyz(path.points[path.index]) end
    return row
end

---@param active PW.Mode
---@return HPCRow?
local function settingsFor(active)
    local values = { timelimit = active:Setting('timelimit'), scorelimit = active:Setting('scorelimit'),
        zonetime = active:Setting('zonetime'), fill = PW.Setting('bots.fill'),
        difficulty = PW.Setting('bots.difficulty'),
        potato = PW.Setting('weapons_potato.enabled') }
    if values.timelimit == bins and values.scorelimit == 1000 and values.zonetime == 60 and values.fill == expectedBots
        and values.difficulty == 'veteran' and (not PW.Playlist or PW.Playlist.GetActive() == '') then return values end
end

local function begin()
    local nav = PW.BotNav
    local line = encode('begin', { build = build, map = 'de_port', mode = 'hardpoint', generation = generation,
        playAt = playAt, expectedBins = bins, expectedBots = expectedBots, settings = settings, roster = roster,
        routeSeed = nav and nav.RoundSeed and number(nav.RoundSeed()),
        limits = { bots = 16, rows = maxRows, bytes = maxBytes, page = pageLimit } })
    return store({ line }, endReserve)
end

local function start()
    if stage ~= 'armed' or not prematch or PW.Match.GetPhase() ~= 'LIVE' then finish('phase') return end
    local active = PW.ActiveMode
    if not active or active.ClassName ~= 'hardpoint' then finish('mode') return end
    mode = active --[[@as PW.HardpointMode]]
    if not verifiedObserver() or admitted() then finish('observer') return end
    settings = settingsFor(mode)
    if not settings then finish('settings') return end
    runtime = mode._Hardpoint -- Source-owned server state; use the owner's active-only projection below.
    local state = runtime and runtime.state
    if not state or not number(state.startedAt) or state.startedAt ~= CurTime() or state.finished
        or not number(state.generation) or state.generation < 1 or state.generation % 1 ~= 0
        or state.matchEndsAt ~= state.startedAt + bins or state.rules.matchTime ~= bins
        or state.rules.pointTime ~= 60 or state.rules.scoreLimit ~= 1000 then finish('runtime') return end
    playAt, generation, deadline, wallAt = state.startedAt, state.generation, state.matchEndsAt, SysTime()
    if not readRoster(true) then finish('roster') return end
    stage = 'capturing'
end

local function scheduler()
    local sched = PW.BotScheduler and PW.BotScheduler.Default.GetCounters()
    if not sched then return nil end
    return { lastTickMs = sched.lastTickMs, maxTickMs = sched.maxTickMs, brainRuns = sched.brainRuns,
        deferred = sched.deferred, queued = sched.queued, overBudgetTicks = sched.overBudgetTicks,
        errors = sched.errors }
end

---@param now number
---@param t number
---@param tick integer
---@param bin integer
local function tickFrame(now, t, tick, bin)
    local started = SysTime()
    local active, rt, hp, effective, origin = mode, runtime, PW.Hardpoint, settings, playAt
    assert(active and rt and hp and effective and origin and wallAt)
    local parked = verifiedObserver()
    if not parked then finish('observer') return end
    if not readRoster(false) then finish('roster') return end
    local current = settingsFor(active)
    if not current or current.potato ~= effective.potato then finish('settings') return end
    if not began then
        if not begin() then finish('overflow') return end
        began = true
    end
    local snapshot = hp.PublicSnapshot(rt.state, rt.revision)
    local zone, visit = snapshot.zone, snapshot.visit
    if not snapshot.active or not zone or type(visit) ~= 'number' or visit < 1 or visit > 5 or visit % 1 ~= 0
        or zone.id ~= names[(visit - 1) % #names + 1] or zone.radius ~= 160 or zone.above ~= 96 or zone.below ~= 16
        or snapshot.matchEndsAt ~= deadline or snapshot.zoneEndsAt ~= origin + visit * 60 then finish('zone') return end
    local batch = { encode('frame', { i = bin, t = t, tick = tick, wall = started - wallAt, late = t - bin,
        phase = 'LIVE', generation = generation, visit = visit, revision = snapshot.revision, zone = zone.id,
        center = assert(xyz(zone.pos)), radius = zone.radius, above = zone.above, below = zone.below,
        deadline = deadline, zoneDeadline = snapshot.zoneEndsAt, score = snapshot.scores,
        control = snapshot.control, contested = snapshot.contested, bots = expectedBots, observer = parked,
        scheduler = scheduler() }) }
    ---@type table<Entity,integer>
    local actorIds = {}
    for _, bot in ipairs(roster) do actorIds[studies[bot.id].actor] = bot.id end
    if bin > lastBin + 1 then goals = {} end
    for index, bot in ipairs(roster) do
        batch[#batch + 1] = encode('sample', sample(index, bot.id, now, t, tick, bin, actorIds))
    end
    if not store(batch, endReserve) then finish('overflow') return end
    lastBin, lastTick, frames, samples, shots, deaths = bin, tick, frames + 1, samples + expectedBots, {}, {}
    maxFrameMs = math.max(maxFrameMs, (SysTime() - started) * 1000)
end

local function tick()
    if game.GetMap() ~= 'de_port' then finish('map') return end
    if not dev:GetBool() then finish('dev_disabled') return end
    if stage == 'armed' then
        if SysTime() - armedAt > 120 then finish('arm_timeout') end
        if PW.Match.GetPhase() == 'LIVE' then finish('start_unobserved') end
        if admitted() then finish('observer') end
        return
    end
    local active, rt, origin, wallOrigin = mode, runtime, playAt, wallAt
    if not active or not rt or not origin or not wallOrigin then finish('runtime') return end
    if SysTime() - wallOrigin > 420 then finish('capture_timeout') return end
    if PW.Match.GetPhase() ~= 'LIVE' then finish('phase') return end
    if active ~= PW.ActiveMode or active._Hardpoint ~= rt or rt.state.generation ~= generation
        or rt.state.startedAt ~= origin or rt.state.matchEndsAt ~= deadline then finish('runtime') return end
    local now, sequence = CurTime(), engine.TickCount()
    local t = now - origin
    if t < 0 or (lastTick and sequence < lastTick) then finish('clock') return end
    if t >= bins then return end -- PW_MatchEnd, not a timer, is the result authority.
    local bin = math.floor(t)
    if bin < lastBin then finish('clock') return end
    if bin > lastBin and sequence ~= lastTick then tickFrame(now, t, sequence, bin) end
end

---@param value any
local function matchEnd(value)
    if stage ~= 'capturing' then finish('phase') return end
    if game.GetMap() ~= 'de_port' then finish('map') return end
    if not verifiedObserver() then finish('observer') return end
    if not readRoster(false) then finish('roster') return end
    local result = resultOf(value)
    local state, endsAt = assert(runtime).state, assert(deadline)
    if not result or not state.effects or not rawequal(state.effects.finish, value) then finish('no_result')
    elseif CurTime() < endsAt then finish('early_finish', result)
    elseif not state.lastAt or state.lastAt < endsAt then finish('deadline_unconfirmed', result)
    elseif frames ~= bins then finish('missing_bins', result)
    else finish(nil, result) end
end

local handle = {}
---@return HpCaptureStatus
function handle.Status()
    return { schema = 2, status = stage, reason = abortReason, run = run,
        pages = #pages, bytes = bytes, rows = rowCount,
        frames = frames, samples = samples }
end
---@param index integer
function handle.Page(index)
    assert(stage == 'ok' or stage == 'aborted', 'HP capture still active or discarded')
    return assert(pages[index], 'unknown HP page')
end
---@param expectedRun string
function handle.Abort(expectedRun)
    assert(expectedRun == run and rawget(_G, key) == handle, 'HP run mismatch')
    finish('manual')
end
---@param expectedRun string
function handle.Discard(expectedRun)
    assert(expectedRun == run and rawget(_G, key) == handle, 'HP run mismatch')
    assert(stage == 'ok' or stage == 'aborted', 'abort before discarding an active capture')
    pages, stage = {}, 'discarded'
    rawset(_G, key, nil)
end

local installed = pcall(function()
    observe('PW_PhaseChange', function(to, from)
        if stage == 'armed' and not prematch and from == 'LOBBY' and to == 'PREMATCH' then prematch = true return end
        if stage == 'armed' and prematch and from == 'PREMATCH' and to == 'LIVE' then return end
        finish('phase')
    end)
    observe('PW_MatchStart', start)
    observe('PW_MatchEnd', matchEnd)
    observe('PW_MatchStartRefused', function() finish('start_refused') end)
    observe('PW_RegistriesLoaded', function() finish('reload') end)
    observe('ShutDown', function() finish('shutdown') end)
    observe('PlayerDisconnected', function(ply) if ply == host then finish('observer') end end)
    observe('OnPlayerChangedTeam', function(ply, _, after)
        if ply == host and stage == 'capturing' and after ~= TEAM_SPECTATOR then finish('observer') end
    end)
    observe('PlayerSpawn', function(ply)
        ---@cast ply Player
        if ply == host then finish('observer_spawn') return end
        if stage ~= 'capturing' then return end
        local id = ply:UserID()
        local entry = studies[id]
        if entry and entry.actor == ply then entry.life, goals[id] = entry.life + 1, nil end
    end)
    observe('EntityFireBullets', function(ent)
        if stage ~= 'capturing' or not IsValid(ent) or not ent:IsPlayer() then return end
        local id = (ent --[[@as Player]]):UserID()
        local entry = studies[id]
        if entry and entry.actor == ent then shots[id] = (shots[id] or 0) + 1 end
    end)
    observe('DoPlayerDeath', function(ply)
        ---@cast ply Player
        if stage ~= 'capturing' then return end
        local id = ply:UserID()
        local entry = studies[id]
        if entry and entry.actor == ply then deaths[id], goals[id] = (deaths[id] or 0) + 1, nil end
    end)
    observe('Tick', tick)
end)
if not installed then
    finish('hook_install')
    error('HP capture could not install observers')
end
rawset(_G, key, handle)
print(util.TableToJSON(handle.Status(), false))
