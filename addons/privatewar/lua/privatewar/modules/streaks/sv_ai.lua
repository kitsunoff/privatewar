-- PW owns the relationship policy; the native NPC owns movement, aiming and firing.
local lib = assert(PW.Streaks)
local ai = (lib._AI or {}) --[[@as PW.StreakAI]]
lib._AI = ai
local probesPerScan = 4

function ai.Protected(ply)
    if PW.Perks == nil then return false end
    for _, id in ipairs(PW.Perks.Get(ply)) do
        if id == "cold_blooded" then return true end
    end
    return false
end

function ai.Eligible(owner, candidate, alive, hostile, protected)
    return candidate ~= owner and alive and hostile and not protected
end

-- Advance even across solid cover, without visiting more candidates than the remaining budget.
function ai.Choose(count, cursor, visible, budget)
    if count == 0 then return nil, 1 end
    local limit = math.min(count, budget or probesPerScan)
    for step = 0, limit - 1 do
        local index = (cursor - 1 + step) % count + 1
        if visible(index) then return index, index % count + 1 end
    end
    return nil, (cursor - 1 + limit) % count + 1
end

---@param owner Player
---@param def PW.Streak
---@return boolean
local function capacity(owner, def)
    local count = 0
    for inst in pairs(assert(lib._Instances)) do
        if inst.AINPC ~= nil then
            if inst._Owner == owner and inst.ClassName == def.ClassName then return false end
            count = count + 1
        end
    end
    return count < 8
end

local disabled, ignore = GetConVar("ai_disabled"), GetConVar("ai_ignoreplayers")
local function enabled()
    return not disabled:GetBool() and not ignore:GetBool()
end

---@type table<Player, number>
local retry = setmetatable({}, { __mode = "k" })

function ai.BotReady(def, owner)
    return enabled() and (retry[owner] or 0) <= CurTime() and capacity(owner, def)
end

function ai.Prepare(def, owner)
    if owner:IsBot() then retry[owner] = CurTime() + 2 end
    if not enabled() or not capacity(owner, def) or not util.IsValidModel(assert(def.AIModel)) then return nil end
    if def.AIFlight then return ai.Flight(owner) end
    return ai.Sentry(owner)
end

function ai.Live(inst)
    local plan = inst.Activation --[[@as PW.AIPlan]]
    local owner, npc = inst._Owner, inst.AINPC
    local module = PW.Modules.GetStored("streaks")
    local support = inst.AIFlight and inst.AITrack or inst.AIProxy
    return inst:IsValid() and enabled() and CurTime() < assert(inst.AIExpires)
        and npc ~= nil and IsValid(npc) and not npc:IsMarkedForDeletion()
        and support ~= nil and IsValid(support) and not support:IsMarkedForDeletion()
        and IsValid(owner) and owner:Team() == plan.team and module ~= nil and module:IsValid()
        and PW.Match ~= nil and PW.Match.GetPhase() == "LIVE"
        and PW.Ask("PW_CanUseLoadoutKind", owner, "streaks") ~= false
end

---@param npc NPC
---@param entity Entity
local function neutral(npc, entity)
    if entity ~= npc and IsValid(entity) and (entity:IsPlayer() or entity:IsNPC() or entity:IsNextBot()) then
        npc:AddEntityRelationship(entity, D_NU, 99)
    end
end

-- A floor turret reselects its enemy during native aim and can discard even a visible player bot.
-- Keep the real player lock for PW checks and expose only its sightline to the turret's native senses.
function ai.AimPoint(origin, center)
    local delta = center - origin
    return center - delta:GetNormalized() * math.min(40, delta:Length() / 2)
end

function ai.Lock(inst, npc, target)
    local current, old, proxy = npc:GetEnemy(), inst.AILock, inst.AIProxy
    if not target and not old and not IsValid(current) then return end
    local previous = old and (proxy or old) or nil
    local enemy = target and (proxy or target) or nil
    if old ~= target or current ~= enemy then
        inst.AIPending = nil
        if IsValid(current) then
            npc:SetEnemy(NULL)
            neutral(npc, current)
            npc:ClearEnemyMemory(current)
        end
        if old ~= target and previous and previous ~= current and IsValid(previous) then
            neutral(npc, previous)
            npc:ClearEnemyMemory(previous)
        end
        if inst.AIFlight and old ~= target then npc:Input(target and "GunOn" or "GunOff") end
    end
    inst.AILock = target
    if not target or not enemy then
        if proxy then proxy:AddFlags(FL_NOTARGET) end
        return
    end
    if proxy then
        local muzzle = npc:GetAttachment(npc:LookupAttachment("eyes"))
        proxy:SetPos(ai.AimPoint(muzzle and muzzle.Pos or npc:EyePos(), target:WorldSpaceCenter()))
        if old ~= target then proxy:RemoveFlags(FL_NOTARGET) end
    end
    if old ~= target or current ~= enemy then npc:AddEntityRelationship(enemy, D_HT, 99) end
    npc:UpdateEnemyMemory(enemy, enemy:GetPos())
    if old ~= target or current ~= enemy then npc:SetEnemy(enemy) end
end

---@param inst PW.StreakInstance
---@param npc NPC
---@param plan PW.AIPlan
---@param candidate Player
---@return boolean visible
---@return boolean traced
local function visible(inst, npc, plan, candidate)
    if not ai.Opponent(inst._Owner, candidate) or ai.Protected(candidate) then return false, false end
    local range = assert(inst.AIRange)
    local center = candidate:WorldSpaceCenter()
    local origin = inst.AIFlight and npc:GetPos() - Vector(0, 0, 60) or npc:EyePos()
    if origin:DistToSqr(center) > range * range then return false, false end
    if inst.AIFlight and plan.station:DistToSqr(center) > range * range then return false, false end
    if not inst.AIFlight and npc:GetForward():Dot((center - origin):GetNormalized()) < 0.4 then return false, false end
    local tr = util.TraceLine({ start = origin, endpos = center, mask = MASK_SHOT, filter = npc })
    return not tr.StartSolid and tr.Entity == candidate, true
end

function ai.Scan(inst, npc, plan, cursor)
    local retained, budget = inst.AILock, probesPerScan
    if retained then
        local keep, traced = visible(inst, npc, plan, retained)
        if keep then return retained, cursor end
        if traced then budget = budget - 1 end
    end
    local players = player.GetAll()
    local found, nextCursor = ai.Choose(#players, cursor, function(index)
        local candidate = players[index]
        return candidate ~= retained and visible(inst, npc, plan, candidate)
    end, budget)
    return found and players[found] or nil, nextCursor
end

---@param inst PW.StreakInstance
---@param npc NPC
---@param plan PW.AIPlan
local function control(inst, npc, plan)
    local cursor, nextScan = 1, 0
    local best, progress, checkRoute = plan.start:Distance(plan.station), CurTime(), CurTime() + 2
    ---@param now number
    local function onStation(now)
        local position = npc:GetPos()
        local distance = position:Distance(plan.station)
        if distance < best - 40 then best, progress = distance, now end
        if not ai.Ahead(npc, position, npc:GetVelocity()) then inst:Remove() return false end
        if ai.Arrived(position, plan.station, plan.speed) then inst.AIReady = true end
        if inst.AIReady then
            if distance > 1400 then inst:Remove() return false end
            return true
        end
        if now - progress > 6 then inst:Remove() return false end
        if now >= checkRoute then
            checkRoute = now + 2
            local track = assert(inst.AITrack)
            if npc:GetInternalVariable("m_pCurrentPathTarget") ~= track then
                npc:Fire("FlyToSpecificTrackViaPath", track:GetName())
            end
        end
        if IsValid(npc:GetEnemy()) then ai.Lock(inst, npc) end
        return false
    end
    inst:Timer(0, 0, function()
        if inst.AIPending then ai.Flush(inst, engine.TickCount()) end
        local now = CurTime()
        if now < nextScan then return end
        nextScan = now + (inst.AILock and not inst.AIFlight and 0.075 or 0.15)
        if not ai.Live(inst) then inst:Remove() return end
        if inst.AIResume and now >= inst.AIResume then
            inst.AIResume = nil
            npc:Input("RestoreAmmo")
        end
        if inst.AIFlight and not onStation(now) then return end
        local target
        target, cursor = ai.Scan(inst, npc, plan, cursor)
        ai.Lock(inst, npc, target)
    end)
end

---@param inst PW.StreakInstance
---@param npc NPC
---@param plan PW.AIPlan
---@return boolean
local function route(inst, npc, plan)
    local track = ents.Create("path_track")
    if not IsValid(track) then return false end
    inst.AITrack = track
    local name = "pw_air_" .. npc:GetCreationID()
    npc:SetName(name)
    track:SetName(name .. "_station")
    track:SetPos(plan.station)
    track:Spawn()
    if not IsValid(track) then return false end
    track:Activate()
    npc:SetKeyValue("target", track:GetName())
    npc:SetKeyValue("PatrolSpeed", tostring(plan.speed or 950))
    npc:SetKeyValue("GracePeriod", "1")
    return true
end

---@param inst PW.StreakInstance
---@param npc NPC
---@return boolean
local function marker(inst, npc)
    local proxy = ents.Create("npc_bullseye") --[[@as NPC]]
    if not IsValid(proxy) then return false end
    inst.AIProxy = proxy
    npc:DeleteOnRemove(proxy)
    proxy:SetPos(npc:EyePos())
    proxy:SetKeyValue("spawnflags", "65536")
    proxy:Spawn()
    if not IsValid(proxy) or proxy:IsMarkedForDeletion() then return false end
    proxy:Activate()
    proxy:SetNotSolid(true)
    proxy:SetNoDraw(true)
    proxy:SetMoveType(MOVETYPE_NONE)
    proxy:AddFlags(FL_NOTARGET)
    proxy:AddEntityRelationship(npc, D_NU, 99)
    npc:AddEntityRelationship(proxy, D_NU, 99)
    return true
end

function ai.Deploy(inst, owner)
    local plan = inst.Activation --[[@as PW.AIPlan?]]
    if plan == nil or not capacity(owner, inst) then inst:Remove() return end
    local npc = ents.Create(inst.AIFlight and "npc_helicopter" or "npc_turret_floor") --[[@as NPC]]
    if not IsValid(npc) then inst:Remove() return end
    inst.AINPC, inst.AIReady = npc, not inst.AIFlight
    inst.AIExpires = CurTime() + assert(inst.Duration)
    ai.Guard(inst)
    inst:Hook("PW_EntityDisabled", function(_, kind, id)
        if kind == "modules" and id == "streaks" then inst:Remove() end
    end)
    if inst.AIFlight and not route(inst, npc, plan) then inst:Remove() return end
    npc:SetPos(plan.start)
    npc:SetAngles(plan.facing)
    npc:SetKeyValue("spawnflags", inst.AIFlight and "96" or "320")
    npc:Spawn()
    if not IsValid(npc) or npc:IsMarkedForDeletion() then inst:Remove() return end
    npc:Activate()
    inst.AIHP = assert(inst.AIHealth)
    npc:SetMaxHealth(inst.AIHP)
    npc:SetHealth(inst.AIHP)
    for _, entity in ipairs(ents.GetAll()) do neutral(npc, entity) end
    inst:Hook("OnEntityCreated", function(_, entity)
        if IsValid(npc) then neutral(npc, entity) end
    end)
    npc:SetEnemy(NULL)
    if inst.AIFlight then
        npc:Input("GunOff")
        -- Request a native aimed lead shot rather than replacing the gun's trajectory or spread.
        npc:Input("EnableDeadlyShooting")
        npc:Input("MissileOff")
        npc:Input("StopCarpetBombing")
        npc:Fire("DropBombDelay", tostring(assert(inst.Duration) + 20))
        npc:SetSaveValue("m_bBombingSuppressed", true)
        npc:Fire("Activate", "", 0.2)
        -- Map paths can override the target keyvalue at activation. Reassert our isolated node afterwards.
        npc:Fire("FlyToSpecificTrackViaPath", assert(inst.AITrack):GetName(), 0.7)
    else
        local phys = npc:GetPhysicsObject()
        if not IsValid(phys) or not marker(inst, npc) then inst:Remove() return end
        phys:EnableMotion(false)
        npc:Input("Enable")
        npc:Input("RestoreAmmo")
    end
    control(inst, npc, plan)
end

function ai.Retire(inst)
    local npc, track, proxy = inst.AINPC, inst.AITrack, inst.AIProxy
    inst.AIProxy = nil
    inst.AINPC, inst.AITrack, inst.AILock, inst.AIPending = nil, nil, nil, nil
    assert(lib._Instances)[inst] = nil
    if npc and IsValid(npc) then npc:Remove() end
    if track and IsValid(track) then track:Remove() end
    if proxy and IsValid(proxy) and not proxy:IsMarkedForDeletion() then proxy:Remove() end
end

---Bind the native AI streak callbacks on a server definition before registration.
---@param def PW.Streak
function lib.BindAI(def)
    def.Prepare = ai.Prepare
    def.OnEquip = ai.Deploy
    def.OnUnequip = ai.Retire
    def.BotShouldUse = ai.BotReady
end
