-- Opt-in server eval. Observe existing game state for 30 seconds; never starts a match or changes settings.
-- Use run-game-with-lua's fresh console artifact, PW_GAME_LUA_MARKER='[PW] runtime-complete'.
if not SERVER or not PW or not PW.Match then error('runtime-sample needs the Private War server realm') end
local tag = 'privatewar_dev_runtime_sample'
if timer.Exists(tag) then error('runtime-sample already active') end
local run = game.GetMap() .. ':' .. tostring(os.time()) .. ':' .. tostring(engine.TickCount())
---@type string[]
local hooks = {}
---@type table<integer,integer>
local shots = {}
local match, round, frames, rows, dropped = 0, 0, 0, 0, 0
-- Ordinals are scoped to this window. Zero means an already-running or as-yet-unobserved boundary.
---@param kind string
---@param fields? table<string,any>
local function emit(kind, fields)
    if rows >= 1200 and kind ~= 'end' then dropped = dropped + 1 return end
    fields = fields or {}
    fields.schema, fields.kind, fields.run, fields.match, fields.round = 1, kind, run, match, round
    fields.time, fields.tick, fields.phase = CurTime(), engine.TickCount(), PW.Match.GetPhase()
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
    if board and PW.BotDebug then
        -- Reuse the overlay's bounded snapshot, not an extra path search or perception trace.
        local entry = PW.BotDebug.BuildEntry(ply:EntIndex(), '', board, function(e) return tostring(e:EntIndex()) end)
        row.behavior, row.reason, row.target, row.goal, row.path = entry.behavior, entry.reason, entry.target, entry.goal, entry.path
    end
    return row
end
emit('begin', { map = game.GetMap(), seconds = 30, mode = PW.ActiveMode and PW.ActiveMode.ClassName })
observe('PW_PhaseChange', function(to, from)
    if to == 'PREMATCH' and from ~= 'PREMATCH' then match, round = match + 1, 0 end
    emit('phase', { from = from, to = to })
end)
observe('PW_RoundPreparing', function() round = round + 1 emit('round_preparing') end)
for _, event in ipairs({'PW_RoundStart', 'PW_RoundPrepared', 'PW_MatchStart', 'PW_MatchStartRefused'}) do
    local name = event
    observe(name, function() emit(name) end)
end
for _, event in ipairs({'PlayerSpawn', 'PW_PlayerSpawned'}) do
    local name = event
    observe(name, function(ply) if identity(ply) then emit(name, state(ply)) end end)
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
    emit('frame', { frame = frames, bots = #bots, scheduler = sched and {
        lastTickMs = sched.lastTickMs, maxTickMs = sched.maxTickMs, brainRuns = sched.brainRuns,
        deferred = sched.deferred, queued = sched.queued, overBudgetTicks = sched.overBudgetTicks, errors = sched.errors
    } or nil })
    for i, bot in ipairs(bots) do
        if i > 16 then break end
        local row = state(bot)
        row.bulletHookCalls = shots[row.player] or 0
        emit('sample', row)
    end
    shots = {}
    if frames == 30 then
        cleanup()
        emit('end', { frames = frames, dropped = dropped })
    end
end))
