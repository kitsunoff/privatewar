-- Opt-in server eval. Observe existing game state for 30 seconds; never starts a match or changes settings.
-- Use run-game-with-lua's fresh console artifact, PW_GAME_LUA_MARKER='[PW] runtime-complete'.
-- v1: times are simulation seconds. matchElapsed is absent until this observer sees PREMATCH; runElapsed always exists.
-- Missing cached fields mean unavailable, not zero. Cache age is not LOS or evidence of current cover or a reload.
-- behaviorObservedFor and behaviorChanged compare adjacent 1 Hz snapshots, not every brain transition. No human IDs
-- beyond session-local indices, no private profile contents, no adapter queries, additional traces or path searches.
-- Frame botsSkipped counts roster entries above 16; end.dropped counts rows lost to the separate output cap.
if not SERVER or not PW or not PW.Match then error('runtime-sample needs the Private War server realm') end
local tag = 'privatewar_dev_runtime_sample'
if timer.Exists(tag) then error('runtime-sample already active') end
---@type {profile:string,build:string}?, function?
local config, startLong = ...
if config ~= nil then
    assert(config.profile == 'hp' and type(startLong) == 'function', 'unknown runtime profile or missing HP payload')
    startLong(config, tag)
    return
end
local long = rawget(_G, 'PWDevHPCapture') --[[@as HpCaptureHandle?]]
if long then
    local status = long.Status().status
    assert(status ~= 'armed' and status ~= 'capturing', 'runtime-sample already active')
end
local run = game.GetMap() .. ':' .. tostring(os.time()) .. ':' .. tostring(engine.TickCount())
---@type string[]
local hooks = {}
---@type table<integer,integer>
local shots = {}
local match, round, frames, rows, dropped = 0, 0, 0, 0, 0
local map, runAt = game.GetMap(), CurTime()
---@type number?
local matchAt
---@type table<integer,{id:string,since:number}>
local previous = {}
-- Only adjacent capped samples imply object continuity. Never recycle an ordinal after a gap or reset.
---@type table<integer,{goal:PW.BotGoal, instance:integer, entity:integer}>
local goals = {}
-- Ordinals are scoped to this window. Zero means an already-running or as-yet-unobserved boundary.
---@param kind string
---@param fields? table<string,any>
local function emit(kind, fields)
    if rows >= 1200 and kind ~= 'end' then dropped = dropped + 1 return end
    fields = fields or {}
    fields.schema, fields.kind, fields.run, fields.match, fields.round = 1, kind, run, match, round
    fields.time, fields.tick, fields.phase = CurTime(), engine.TickCount(), PW.Match.GetPhase()
    fields.map, fields.mode = map, PW.ActiveMode and PW.ActiveMode.ClassName
    fields.runElapsed, fields.matchElapsed = fields.time - runAt, matchAt and fields.time - matchAt
    rows = rows + 1
    print((kind == 'end' and '[PW] runtime-complete ' or '[PW] runtime ') .. util.TableToJSON(fields))
end
local function cleanup()
    for _, event in ipairs(hooks) do hook.Remove(event, tag) end
    timer.Remove(tag)
end
---@param fn fun(...)
local function guarded(fn)
    return function(...)
        local ok, diagnostic = pcall(fn, ...)
        if not ok then
            cleanup()
            print('[PW] runtime-failed ' .. run .. ' ' .. tostring(diagnostic))
        end
    end
end
---@param event string
---@param fn fun(...)
local function observe(event, fn)
    hooks[#hooks + 1] = event
    hook.Add(event, tag, guarded(fn))
end
---@param ply Entity
---@return integer?
local function identity(ply)
    return IsValid(ply) and ply:IsPlayer() and (ply --[[@as Player]]):UserID() or nil
end
---@param ply Player
---@return table<string,any>
---@return PW.BotBoard?
local function state(ply)
    local weapon = ply:GetActiveWeapon()
    local board = PW.Bot and PW.Bot.Get(ply)
    ---@type table<string,any>
    local row = { player = ply:UserID(), entity = ply:EntIndex(), bot = ply:IsBot(), alive = ply:Alive(),
        team = ply:Team(), observer = ply:GetObserverMode(), pos = tostring(ply:GetPos()),
        speed = ply:GetVelocity():Length(), attackHeld = ply:KeyDown(IN_ATTACK), reloadHeld = ply:KeyDown(IN_RELOAD) }
    if IsValid(weapon) then
        local ammo = weapon:GetPrimaryAmmoType()
        row.weapon, row.clip, row.ammoType = weapon:GetClass(), weapon:Clip1(), ammo
        if ammo >= 0 then row.reserve = ply:GetAmmoCount(ammo) end
    end
    if board then
        local now, facts = CurTime(), board.tactics
        if facts and row.weapon and facts.active == row.weapon then
            row.tacticsAge, row.cachedCapacity, row.cachedReserve = now - facts.at, facts.capacity, facts.reserve
            row.cachedReloading, row.coverAge = facts.reloading, facts.cover and now - facts.cover.at
        end
        local contact = (board.target and board.memory and board.memory[board.target]) --[[@as PW.BotContact?]]
        if contact and contact.ent == board.target then
            row.contactSource, row.targetVisible, row.contactAge = contact.source, contact.visible, now - contact.time
        end
        if board.intent then row.intentJump = bit.band(board.intent.buttons, IN_JUMP) ~= 0 end
        if board.goal then row.goalReason, row.repaths = board.goal.reason, board.goal.repaths end
        row.difficulty = board.difficulty and board.difficulty.ClassName
        row.personality = board.personality and board.personality.ClassName
        row.behavior = board.behavior and board.behavior.id
    end
    if board and PW.BotDebug then
        -- Reuse the overlay's bounded snapshot, not an extra path search or perception trace.
        local entry = PW.BotDebug.BuildEntry(ply:EntIndex(), '', board, function(e) return tostring(e:EntIndex()) end)
        row.behavior, row.reason, row.target, row.goal, row.path = entry.behavior, entry.reason, entry.target, entry.goal, entry.path
    end
    return row, board
end
emit('begin', { map = game.GetMap(), seconds = 30, mode = PW.ActiveMode and PW.ActiveMode.ClassName })
observe('PW_PhaseChange', function(to, from)
    if to == 'PREMATCH' and from ~= 'PREMATCH' then match, round, matchAt, previous, goals = match + 1, 0, CurTime(), {}, {} end
    emit('phase', { from = from, to = to })
end)
observe('PW_RoundPreparing', function() round = round + 1 emit('round_preparing') end)
for _, event in ipairs({'PW_RoundStart', 'PW_RoundPrepared', 'PW_MatchStart', 'PW_MatchStartRefused'}) do
    local name = event
    observe(name, function() emit(name) end)
end
for _, event in ipairs({'PlayerSpawn', 'PW_PlayerSpawned'}) do
    local name = event
    observe(name, function(ply)
        local id = identity(ply)
        if id then previous[id], goals[id] = nil, nil emit(name, (state(ply))) end
    end)
end
observe('DoPlayerDeath', function(ply, attacker) emit('death', { player = identity(ply), attacker = identity(attacker) }) end)
observe('EntityFireBullets', function(ent)
    local id = identity(ent)
    if id then shots[id] = (shots[id] or 0) + 1 end
end)
timer.Create(tag, 1, 30, guarded(function()
    frames = frames + 1
    local bots = player.GetBots()
    local sched = PW.BotScheduler and PW.BotScheduler.Default.GetCounters()
    emit('frame', { frame = frames, bots = #bots, botsSkipped = math.max(0, #bots - 16), scheduler = sched and {
        lastTickMs = sched.lastTickMs, maxTickMs = sched.maxTickMs, brainRuns = sched.brainRuns,
        deferred = sched.deferred, queued = sched.queued, overBudgetTicks = sched.overBudgetTicks, errors = sched.errors
    } or nil })
    ---@type table<integer,{id:string,since:number}>
    local current = {}
    ---@type table<integer,{goal:PW.BotGoal, instance:integer, entity:integer}>
    local observed = {}
    for i, bot in ipairs(bots) do
        if i > 16 then break end
        local row, board = state(bot)
        local move = board and board.intent and board.intent.move
        row.intentMove = move and move:Length()
        ---@type PW.BotGoal?
        local goal = board and board.goal
        if goal then
            local prior = goals[row.player]
            if not prior or prior.entity ~= row.entity or not rawequal(prior.goal, goal) then
                -- Each capped frame slot is unique in this run, including after spawn and phase resets.
                prior = { goal = goal, instance = (frames - 1) * 16 + i, entity = row.entity }
            end
            observed[row.player], row.goalInstance = prior, prior.instance
            local follower = PW._BotGoal and PW._BotGoal.states[bot]
            if goal.status == 'moving' and follower then row.stuckRung = follower.stuck.level end
        end
        if row.alive and row.behavior and row.behavior ~= '' then
            local prev, now = previous[row.player], CurTime()
            local since = prev and prev.id == row.behavior and prev.since or now
            row.behaviorObservedFor = now - since
            if prev then row.behaviorChanged = prev.id ~= row.behavior end
            current[row.player] = { id = row.behavior, since = since }
        end
        row.bulletHookCalls = shots[row.player] or 0
        emit('sample', row)
    end
    shots, previous, goals = {}, current, observed
    if frames == 30 then
        cleanup()
        emit('end', { frames = frames, dropped = dropped })
    end
end))
