-- Spawns module, server glue (T-2.9; 03-mapdata.md d.7). Thin wrappers around the pure rules in shared.lua:
--   PW_SelectSpawn (module listener, LIVE only, real players only) -> PW.Spawns.Pick: a { pos, yaw } answer that
--     match_rules applies when the player spawns; nil keeps the base gamemode's choice.
--   Pick scores Budget.sample candidates against nearby players. Live selection also validates supported feet,
--     standing hulls and reserved space, then checks remaining candidates up to Budget.maxSafety on exhaustion.
--     Only the scored sample can incur LOS traces, capped by Budget.maxTraces.
--   PlayerSpawn during LIVE -> the player has spawned in this match; spawn protection for the spawns.protection
--     setting (0 = none). EntityTakeDamage blocks damage while it lasts; KeyPress IN_ATTACK (the player fires)
--     ends it. The end time is published as NW2 for a HUD.
-- The engine hooks go through PW.HookFor, so they run only while the module is enabled (01-extensibility.md d.16).

local lib = PW.Spawns --[[@as PW.SpawnsLib]]
PW._Spawns.overflow = {} -- Rebuild static geometry after pw_reload.

local hullMins, hullMaxs = Vector(-16, -16, 0), Vector(16, 16, 72)
local hullLift = Vector(0, 0, 8)
-- The CS:S map audit (§6.1) allows a short vertical landing from elevated native entities.
local floorDrop = Vector(0, 0, 128)

function lib._HullClear(pos, filter)
    local start = pos + hullLift
    local tr = util.TraceHull({ start = start, endpos = start, mins = hullMins, maxs = hullMaxs,
        mask = MASK_PLAYERSOLID, filter = filter })
    return not tr.StartSolid
end

---Strict placement for live spawns: snap the feet to supported ground before checking the full hull.
function lib._SafePoint(pos, ply, occupied, stats)
    if not util.IsInWorld(pos) then return nil end
    if stats ~= nil then stats.traces = stats.traces + 1 end
    local start = pos + hullLift
    local floor = util.TraceLine({ start = start, endpos = pos - floorDrop, mask = MASK_PLAYERSOLID_BRUSHONLY })
    if not floor.Hit or floor.StartSolid or floor.AllSolid or floor.HitNormal.z < 0.7 then return nil end
    local feet = floor.HitPos + Vector(0, 0, 1)
    if lib._Occupied(feet, occupied) then return nil end
    if stats ~= nil then stats.traces = stats.traces + 1 end
    local hull = util.TraceHull({ start = start, endpos = feet, mins = hullMins, maxs = hullMaxs,
        mask = MASK_PLAYERSOLID, filter = ply })
    if not hull.Hit and not hull.StartSolid and not hull.AllSolid then return feet end
end

---@param ply Player
---@return Vector[]
local function occupiedByOthers(ply)
    local rules = PW.MatchRules
    local occupied = rules ~= nil and rules._Reserved ~= nil and rules._Reserved(ply) or {}
    for _, other in ipairs(player.GetAll()) do
        if other ~= ply and other:Alive() and other:GetObserverMode() == OBS_MODE_NONE then
            occupied[#occupied + 1] = other:GetPos()
        end
    end
    return occupied
end

---@return boolean
local function live()
    local match = PW.Match
    return match ~= nil and match.GetPhase() == "LIVE"
end

---@return integer
local function teamCount()
    local mode = PW.ActiveMode
    if mode == nil then return 0 end
    local count = (mode --[[@as table<string, any>]]).Teams --[[@as any]]
    if not isnumber(count) or count < 0 then return 0 end
    return math.floor(count --[[@as number]])
end

---@param a Player
---@param b Player
---@return boolean
local function isEnemy(a, b)
    local check = PW.IsEnemy
    if check ~= nil then return check(a, b) end
    return a ~= b
end

---@param ply Player
---@return PW.SpawnActor
local function actorOf(ply)
    return { pos = ply:GetPos(), eye = ply:EyePos(), dir = ply:GetAimVector() }
end

---The living players other than ply, split into enemies (at most Budget.maxEnemies) and teammates.
---@param ply Player
---@return PW.SpawnActor[] enemies
---@return PW.SpawnActor[] mates
local function gather(ply)
    ---@type PW.SpawnActor[]
    local enemies = {}
    ---@type PW.SpawnActor[]
    local mates = {}
    for _, other in ipairs(player.GetAll()) do
        if other ~= ply and other:Alive() and other:Team() ~= TEAM_SPECTATOR then
            if not isEnemy(ply, other) then
                mates[#mates + 1] = actorOf(other)
            elseif #enemies < lib.Budget.maxEnemies then
                enemies[#enemies + 1] = actorOf(other)
            end
        end
    end
    return enemies, mates
end

---@param enemies PW.SpawnActor[]
---@param pos Vector
---@return PW.SpawnActor[]
local function nearestFirst(enemies, pos)
    ---@type PW.SpawnActor[]
    local sorted = {}
    for i, e in ipairs(enemies) do sorted[i] = e end
    table.sort(sorted, function(a, b) return a.pos:DistToSqr(pos) < b.pos:DistToSqr(pos) end)
    return sorted
end

---@param ply Player
---@param enemies PW.SpawnActor[]
---@param stats PW.SpawnStats
---@return PW.SpawnProbe
local function makeProbe(ply, enemies, stats)
    local lift = Vector(0, 0, lib.Weights.eyeHeight)
    local los = 0
    return {
        clear = function(c)
            stats.probed = stats.probed + 1
            stats.traces = stats.traces + 1
            return lib._HullClear(c.pos, ply)
        end,
        sees = function(c)
            ---@type Vector
            local target = c.pos + lift
            for _, e in ipairs(nearestFirst(enemies, c.pos)) do
                if los >= lib.Budget.maxTraces then return true end
                los, stats.traces = los + 1, stats.traces + 1
                local tr = util.TraceLine({ start = e.eye or (e.pos + lift), endpos = target, mask = MASK_VISIBLE })
                if not tr.Hit then return true end
            end
            return false
        end
    }
end

---@param ply Player
---@param opts PW.SpawnPickOpts
---@return PW.SpawnCandidate[]
---@return PW.SpawnContext
---@return PW.SpawnCandidate[]
---@return PW.MapSpawns
---@return integer?
local function prepare(ply, opts)
    local store = PW._Spawns
    local n = teamCount()
    local first = opts.first
    if first == nil then first = not store.spawned[ply] end
    local all = opts.all
    if all == nil then all = n == 0 or not first end
    local teamBonus = opts.teamBonus
    if teamBonus == nil then teamBonus = n > 0 end
    local firstTeam = first and n > 0 and not all and ply:Team() or nil
    local team = ply:Team()
    local spawns = opts.spawns or assert(PW.Map).GetSpawns(firstTeam)
    if opts.sideOnly then spawns, all = { [team] = spawns[team] }, false end
    if #(spawns[team] or {}) == 0 then firstTeam = nil end
    local pool = lib._Pool(spawns, team, all)
    local sample = opts.sample or lib.Budget.sample
    if opts.safe then sample = math.Clamp(sample, 0, lib.Budget.sample) end
    local cands = lib._Sample(pool, sample, math.random)
    for _, c in ipairs(cands) do c.jitter = math.random() * lib.Weights.jitter end
    local enemies, mates = opts.enemies, opts.mates
    if enemies == nil or mates == nil then
        local e, m = gather(ply)
        enemies, mates = enemies or e, mates or m
    end
    return cands, { enemies = enemies, mates = mates, teamBonus = teamBonus, now = CurTime(), used = store.used },
        pool, spawns, firstTeam
end

---@param pos Vector
---@param anchors { team: integer, pos: Vector }[]
---@param side integer?
---@return Vector?
local function nearestAnchor(pos, anchors, side)
    local distance = 256 ^ 2
    ---@type Vector?
    local best
    ---@type integer?
    local bank
    for _, anchor in ipairs(anchors) do
        local d = anchor.pos:DistToSqr(pos)
        if d < distance or (d == distance and best == nil) then best, distance, bank = anchor.pos, d, anchor.team
        elseif d == distance and bank ~= anchor.team then bank = nil end
    end
    if side == nil or bank == side then return best end
end

---@param pos Vector
---@return CNavArea?
local function project(pos)
    local area = navmesh.GetNearestNavArea(pos, false, 64, true, true)
    if IsValid(area) and pos:DistToSqr(area:GetClosestPointOnArea(pos)) <= 64 ^ 2 then return area end
end

---@param spawns PW.MapSpawns
---@param side integer?
---@return PW.SpawnCandidate[]
local function overflow(spawns, side)
    local key, cache = side or 0, PW._Spawns.overflow
    if cache[key] ~= nil then return cache[key] end
    ---@type PW.SpawnCandidate[]
    local out = {}
    cache[key] = out
    local load = assert(PW.Map).GetNavSamples
    if load == nil then return out end
    local samples = load()
    ---@type { team: integer, pos: Vector }[]
    local anchors = {}
    for team, bank in pairs(spawns) do
        for _, spawn in ipairs(bank) do
            if #anchors >= lib.Budget.maxSafety then return out end
            anchors[#anchors + 1] = { team = team, pos = spawn.pos }
        end
    end
    -- Only the same area or a reciprocal edge; never infer a reverse route or cross a first-spawn bank.
    for i = 1, math.min(200, #samples) do
        local point = samples[i]
        local anchor = nearestAnchor(point.pos, anchors, side)
        if anchor == nil then continue end
        local a, b = project(anchor), project(point.pos)
        if a ~= nil and b ~= nil and (a == b or (a:IsConnected(b) and b:IsConnected(a))) then
            out[#out + 1] = { pos = point.pos, yaw = point.yaw, key = lib._Key(point.pos) }
        end
    end
    return out
end

---@param pool PW.SpawnCandidate[]
---@param probe PW.SpawnProbe
---@param stats PW.SpawnStats
---@return PW.SpawnCandidate?
local function firstClear(pool, probe, stats)
    for _, candidate in ipairs(pool) do
        if stats.probed >= lib.Budget.maxSafety then return nil end
        if probe.clear(candidate) then return candidate end
    end
end

---@param ply Player
---@param cands PW.SpawnCandidate[]
---@param pool PW.SpawnCandidate[]
---@param ctx PW.SpawnContext
---@param stats PW.SpawnStats
---@param extra? fun(): PW.SpawnCandidate[]
---@return PW.SpawnCandidate?
local function pickSafe(ply, cands, pool, ctx, stats, extra)
    local occupied = occupiedByOthers(ply)
    ---@type table<string, true>
    local checked = {}
    ---@type table<string, Vector>
    local snapped = {}
    local probe = makeProbe(ply, ctx.enemies, stats)
    probe.clear = function(candidate)
        if checked[candidate.key] or stats.probed >= lib.Budget.maxSafety then return false end
        checked[candidate.key] = true
        stats.probed = stats.probed + 1
        local pos = lib._SafePoint(candidate.pos, ply, occupied, stats)
        if pos == nil then return false end
        snapped[candidate.key] = pos
        return true
    end
    -- Exhaustion passes: reuse the original pool before considering nearby nav samples, without LOS probes.
    local result = lib._Choose(cands, ctx, probe) or firstClear(pool, probe, stats)
    if result == nil and extra ~= nil and stats.probed < lib.Budget.maxSafety then
        result = firstClear(extra(), probe, stats)
    end
    if result == nil then return nil end
    ---@cast result PW.SpawnCandidate
    return { pos = snapped[result.key], yaw = result.yaw, key = result.key }
end

function lib.Pick(ply, opts)
    local map = PW.Map
    if map == nil or map.GetSpawns == nil then return nil end
    local started = SysTime()
    opts = opts or {}
    local cands, ctx, pool, spawns, side = prepare(ply, opts)
    ---@type PW.SpawnStats
    local stats = { candidates = #cands, probed = 0, traces = 0, ms = 0 }
    ---@type PW.SpawnCandidate?
    local best
    if opts.safe then
        local extra = not opts.sideOnly and opts.spawns == nil
            and function() return overflow(spawns, side) end or nil
        best = pickSafe(ply, cands, pool, ctx, stats, extra)
    else
        best = lib._Choose(cands, ctx, makeProbe(ply, ctx.enemies, stats))
    end
    stats.ms = (SysTime() - started) * 1000
    PW._Spawns.stats = stats
    if best == nil then return nil end
    PW._Spawns.used[best.key] = ctx.now
    return { pos = best.pos, yaw = best.yaw }
end

---@param ply any
---@return PW.SpawnPoint|false|nil
function MODULE:PW_SelectSpawn(ply)
    if not isentity(ply) or not IsValid(ply) or not (ply --[[@as Entity]]):IsPlayer() then return nil end
    if not live() and not (PW.MatchIntro ~= nil and PW.MatchIntro._Spawning(ply --[[@as Player]])) then return nil end
    local mode = PW.ActiveMode
    if mode ~= nil and isfunction(mode.PW_SelectSpawn) then return PW.Call(mode, "PW_SelectSpawn", ply) end
    return lib.Pick(ply --[[@as Player]], { safe = true }) or false
end

---@param phase PW.PhaseName
---@param oldPhase PW.PhaseName
function MODULE:PW_PhaseChange(phase, oldPhase)
    if phase ~= "LOBBY" and not (phase == "LIVE" and oldPhase == "PREMATCH" and PW._Match.introActors == nil) then
        return
    end
    lib._ResetLife()
end

function lib._ResetLife()
    for ply in pairs(PW._Spawns.protect) do
        if IsValid(ply) then (ply --[[@as Player]]):SetNW2Float(lib._ProtectKey, 0) end
    end
    PW._Spawns = lib._NewStore()
end

---@param ply Player
function lib._ProtectLife(ply)
    local store = PW._Spawns
    store.spawned[ply] = true
    local untilTime = lib._ProtectUntil(CurTime(), lib._ProtectionTime())
    store.protect[ply] = untilTime
    ply:SetNW2Float(lib._ProtectKey, untilTime or 0)
end

PW.HookFor(MODULE, "PlayerSpawn", function(_, ply)
    if live() then lib._ProtectLife(ply) end
end)

PW.HookFor(MODULE, "EntityTakeDamage", function(_, target)
    local store = PW._Spawns
    local untilTime = store.protect[target]
    if untilTime == nil then return end
    if lib._Protected(untilTime, CurTime()) then return true end
    store.protect[target] = nil
end)

PW.HookFor(MODULE, "KeyPress", function(_, ply, key)
    if key ~= IN_ATTACK then return end
    local store = PW._Spawns
    if store.protect[ply] == nil then return end
    store.protect[ply] = nil
    ply:SetNW2Float(lib._ProtectKey, 0)
end)
