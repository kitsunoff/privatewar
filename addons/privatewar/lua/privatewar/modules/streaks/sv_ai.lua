-- Never delegate target selection to an NPC: the gamemode owns hostility, line of fire and kill credit.
local lib = assert(PW.Streaks)
local ai = (lib._AI or {}) --[[@as PW.StreakAI]]
lib._AI = ai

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

-- Advance even across solid cover. Four probes per firing cycle, never an unbounded search for a clear shot.
---@param count integer
---@param cursor integer
---@param visible fun(index: integer): boolean
---@return integer?, integer
function ai.Choose(count, cursor, visible)
    if count == 0 then return nil, 1 end
    local limit = math.min(count, 4)
    for step = 0, limit - 1 do
        local index = (cursor - 1 + step) % count + 1
        if visible(index) then return index, index % count + 1 end
    end
    return nil, (cursor - 1 + limit) % count + 1
end

function ai.Hit(id, damage, owner, prop, victim)
    assert(lib.StreakDamage)(id, function() victim:TakeDamage(damage, owner, prop) end)
end

---@param owner Player
---@param def PW.Streak
---@return boolean
local function capacity(owner, def)
    local count = 0
    for inst in pairs(assert(lib._Instances)) do
        if inst.AIProp ~= nil then
            if inst._Owner == owner and inst.ClassName == def.ClassName then return false end
            count = count + 1
        end
    end
    return count < 8
end

---@type table<Player, number>
local retry = setmetatable({}, { __mode = "k" })

function ai.BotReady(def, owner)
    return (retry[owner] or 0) <= CurTime() and capacity(owner, def)
end

function ai.Prepare(def, owner)
    if owner:IsBot() then retry[owner] = CurTime() + 2 end
    if not capacity(owner, def) or not util.IsValidModel(assert(def.AIModel)) then return nil end
    if def.AIFlight then return ai.Flight(owner) end
    return ai.Sentry(owner)
end

---@param owner Player
---@param candidate Player
---@param prop Entity
---@param origin Vector
---@param range number
---@return boolean
local function clearShot(owner, candidate, prop, origin, range)
    if not IsValid(candidate) or not candidate:Alive() or candidate:GetObserverMode() ~= OBS_MODE_NONE then
        return false
    end
    local center = candidate:WorldSpaceCenter()
    if origin:DistToSqr(center) > range * range or PW.IsEnemy == nil then return false end
    if not ai.Eligible(owner, candidate, true, PW.IsEnemy(owner, candidate), ai.Protected(candidate)) then
        return false
    end
    local tr = util.TraceLine({ start = origin, endpos = center, mask = MASK_SHOT, filter = prop })
    return not tr.StartSolid and tr.Entity == candidate
end

---@param inst PW.StreakInstance
---@param owner Player
---@param prop Entity
---@param target Player
---@param origin Vector
local function shoot(inst, owner, prop, target, origin)
    local hit = target:WorldSpaceCenter()
    prop:SetAngles(Angle(0, (hit - origin):Angle().y, 0))
    local beam = EffectData()
    beam:SetStart(origin)
    beam:SetOrigin(hit)
    util.Effect("Tracer", beam, true, true)
    prop:EmitSound(inst.AIFlight and "weapons/ar2/fire1.wav" or "weapons/smg1/smg1_fire1.wav", 80, 100, 0.7)
    ai.Hit(inst.ClassName, assert(inst.AIDamage), owner, prop, target)
end

---@param inst PW.StreakInstance
---@param owner Player
---@param prop Entity
---@param plan PW.AIPlan
local function control(inst, owner, prop, plan)
    local cursor, nextFire = 1, 0
    local started = CurTime()
    local travel = math.Clamp(plan.start:Distance(plan.station) / 700, 3, 12)
    local approaching = inst.AIFlight == true
    local range = assert(inst.AIRange)
    local offset = Vector(0, 0, approaching and -60 or 46)
    ---@type Player?
    local locked
    inst:Timer(approaching and 0.05 or 0.25, 0, function()
        if not IsValid(prop) or not IsValid(owner) or owner:Team() ~= plan.team
            or not assert(PW.Modules.GetStored("streaks")):IsValid()
            or assert(PW.Match).GetPhase() ~= "LIVE" or PW.Ask("PW_CanUseLoadoutKind", owner, "streaks") == false then
            inst:Remove()
            return
        end
        local now = CurTime()
        if approaching then
            local point, ready = ai.Approach(plan.start, plan.station, (now - started) / travel)
            if not ai.Corridor(prop:GetPos(), point, prop) then inst:Remove() return end
            prop:SetPos(point)
            approaching = not ready
            if approaching then return end
        end
        if now < nextFire then return end
        nextFire = now + 0.25
        local origin = prop:GetPos() + offset
        if locked == nil or not clearShot(owner, locked, prop, origin, range) then
            local players = player.GetAll()
            local found
            found, cursor = ai.Choose(#players, cursor, function(index)
                return clearShot(owner, players[index], prop, origin, range)
            end)
            locked = found ~= nil and players[found] or nil
        end
        if locked ~= nil then shoot(inst, owner, prop, locked, origin) end
    end)
end

function ai.Deploy(inst, owner)
    local plan = inst.Activation --[[@as PW.AIPlan?]]
    if plan == nil or not capacity(owner, inst) then inst:Remove() return end
    local prop = ents.Create("prop_dynamic_override")
    if not IsValid(prop) then inst:Remove() return end
    inst.AIProp = prop
    prop:SetModel(assert(inst.AIModel))
    prop:SetPos(plan.start)
    prop:SetAngles(plan.facing)
    prop:SetKeyValue("solid", "0")
    prop:Spawn()
    if not IsValid(prop) then inst:Remove() return end
    prop:SetMoveType(MOVETYPE_NONE)
    prop:SetSolid(SOLID_NONE)
    prop:Activate()
    prop:Fire("SetDefaultAnimation", inst.AIFlight and "deploy" or "idlealert", 0)
    prop:Fire("SetAnimation", "deploy", 0)
    if inst.AIFlight then prop:EmitSound("npc/attack_helicopter/aheli_rotor_loop1.wav", 95) end
    control(inst, owner, prop, plan)
end

---@param inst PW.StreakInstance
function ai.Retire(inst)
    local prop = inst.AIProp
    inst.AIProp = nil
    if prop == nil or not IsValid(prop) then return end
    if inst.AIFlight then prop:StopSound("npc/attack_helicopter/aheli_rotor_loop1.wav") end
    prop:Remove()
end
