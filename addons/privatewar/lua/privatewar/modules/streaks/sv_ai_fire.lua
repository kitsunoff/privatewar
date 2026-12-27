-- The NPC drives pose, cadence and ballistics. PW authorizes each shot, not just each target acquisition.
local lib = assert(PW.Streaks)
local ai = assert(lib._AI)

function ai.Opponent(owner, candidate)
    if candidate == owner or not IsValid(candidate) or not candidate:IsPlayer() then return false end
    local ply = candidate --[[@as Player]]
    return ai.Eligible(owner, ply, ply:Alive() and ply:GetObserverMode() == OBS_MODE_NONE,
        PW.IsEnemy ~= nil and PW.IsEnemy(owner, ply), false)
end

function ai.CanFire(inst, bullet)
    local npc, target = inst.AINPC, inst.AILock
    if not inst.AIReady or not npc or not target or inst.AIResume or not ai.Live(inst)
        or not ai.Opponent(inst._Owner, target) or ai.Protected(target) then
        return false
    end
    local proxy = inst.AIProxy
    if not inst.AIFlight and (not proxy or not IsValid(proxy) or proxy:IsMarkedForDeletion()) then return false end
    if npc:GetEnemy() ~= (proxy or target) then return false end
    local src, dir, center = bullet.Src, bullet.Dir, target:WorldSpaceCenter()
    local distance = src:Distance(center)
    if distance > assert(inst.AIRange) or dir:Dot((center - src):GetNormalized()) < 0.94 then return false end
    local los = util.TraceLine({ start = src, endpos = center, filter = npc, mask = MASK_SHOT })
    if los.StartSolid or los.Entity ~= target then return false end
    -- A native gun can still be traversing when it starts a burst. Reject a blocked bore as well.
    local bore = util.TraceLine({ start = src, endpos = src + dir * distance, filter = npc, mask = MASK_SHOT })
    return not bore.StartSolid and (not bore.Hit or bore.Entity == target)
end

function ai.Intercept(inst, source, bullet)
    if source ~= inst.AINPC or inst.AIReplay then return end
    if not inst.AIPending and ai.CanFire(inst, bullet) then
        -- Never retain the engine's borrowed bullet table or replay its callback.
        inst.AIPending = { tick = engine.TickCount(), target = inst.AILock, bullet = {
            Src = Vector(bullet.Src), Dir = Vector(bullet.Dir), Spread = Vector(bullet.Spread or vector_origin),
            Distance = bullet.Distance, Num = bullet.Num, Force = bullet.Force, Tracer = bullet.Tracer,
            -- HelicopterGun overrides base player damage. AR2 respects Damage before hitgroup scaling.
            AmmoType = inst.AIFlight and "AR2" or bullet.AmmoType,
            Damage = inst.AIDamage, Attacker = inst._Owner, Inflictor = source
        } }
    end
    return false
end

function ai.Flush(inst, tick)
    local pending = inst.AIPending
    if not pending or tick <= pending.tick then return end
    inst.AIPending = nil
    local npc, bullet = inst.AINPC, pending.bullet
    if not npc or pending.target ~= inst.AILock or not ai.CanFire(inst, bullet) then return end
    bullet.Callback = function(_, trace, dmg)
        -- Spread may hit a different opponent, even one with Cold Blooded. Never hurt allies or map entities.
        if not ai.Opponent(inst._Owner, trace.Entity) then
            dmg:SetDamage(0)
            return { damage = false }
        end
        dmg:SetAttacker(inst._Owner)
        dmg:SetInflictor(npc)
        return { damage = true }
    end
    -- StreakDamage protects the call and restores score attribution even if a foreign bullet hook throws.
    inst.AIReplay = true
    assert(lib.StreakDamage)(inst.ClassName, function() npc:FireBullets(bullet) end)
    inst.AIReplay = nil
    if inst.AIFlight or not inst.AINPC then return end
    inst.AIBurst = (inst.AIBurst or 0) + 1
    if inst.AIBurst >= 6 then
        inst.AIBurst, inst.AIResume = 0, CurTime() + 0.8
        npc:Input("DepleteAmmo")
    end
end

function ai.Damage(inst, victim, dmg)
    local npc, owner = inst.AINPC, inst._Owner
    local attacker, inflictor = dmg:GetAttacker(), dmg:GetInflictor()
    if victim == inst.AIProxy then dmg:SetDamage(0) return true end
    if victim == npc then
        -- Own health, not HL2's tip-over and helicopter crash scripts. Never deliver a lethal native hit.
        local amount = dmg:GetDamage()
        dmg:SetDamage(0)
        if amount > 0 and amount < math.huge and IsValid(owner) and ai.Opponent(owner, attacker) then
            local hp = assert(inst.AIHP) - amount
            inst.AIHP = hp
            if hp <= 0 then inst:Remove() else assert(npc):SetHealth(math.ceil(hp)) end
        end
        return true
    end
    if attacker ~= npc and inflictor ~= npc then return end
    if inst.AIReplay and attacker == owner and ai.Opponent(owner, victim) then return end
    dmg:SetDamage(0)
    return true
end

function ai.Guard(inst)
    inst:Hook("EntityFireBullets", function(_, source, bullet)
        if source ~= inst.AINPC then return end
        local ok, result = pcall(ai.Intercept, inst, source, bullet)
        if not ok then inst:Remove() ErrorNoHalt(tostring(result)) return false end
        return result
    end)
    inst:Hook("EntityTakeDamage", function(_, victim, dmg)
        local ok, result = pcall(ai.Damage, inst, victim, dmg)
        if not ok then inst:Remove() ErrorNoHalt(tostring(result)) return true end
        return result
    end)
end
