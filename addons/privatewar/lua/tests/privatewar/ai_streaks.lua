-- Selection, targeting and the activation transaction use the same server library as both definitions.
local function ai()
    return assert(assert(PW.Streaks)._AI)
end

---@param id string
---@return PW.Streak
local function definition(id)
    return assert(PW.Registries.streaks.Get(id)) --[[@as PW.Streak]]
end

---@param id string
---@param server boolean
---@param lib? table
---@return PW.Streak
local function loadDefinition(id, server, lib)
    local def = { ClassName = id }
    local chunk = assert(CompileFile("privatewar/streaks/" .. id .. ".lua"))
    setfenv(chunk, setmetatable({ STREAK = def, SERVER = server, PW = { Streaks = lib } }, { __index = _G }))()
    return def --[[@as PW.Streak]]
end

---@param fields table
---@return PW.StreakInstance
local function fixture(fields)
    return fields --[[@as PW.StreakInstance]]
end

---@type PW.StreaksStore?
local previous
---@type table<PW.StreakInstance, true>?
local active
---@type PW.RevealJam[]?
local jams
local owner = { IsValid = function() return true end, IsBot = function() return false end } --[[@as Player]]

return {
    groupName = "PW AI streaks",
    beforeEach = function()
        local lib = assert(PW.Streaks)
        previous, active = PW._Streaks, lib._Instances
        if PW._Reveal ~= nil then jams = PW._Reveal.jams end
        lib._Instances = {}
    end,
    afterEach = function()
        local lib = assert(PW.Streaks)
        for inst in pairs(assert(lib._Instances)) do inst:Remove() end
        lib._Instances = active
        if PW._Reveal ~= nil and jams ~= nil then PW._Reveal.jams = jams end
        PW._Streaks = previous
    end,
    cases = {
        {
            name = "Cold Blooded: slot three, no damage multiplier, no other owner or stale lock",
            func = function()
                local perk = assert(PW.Registries.perks.Get("cold_blooded")) --[[@as PW.Perk]]
                expect(perk.Group).to.equal(3)
                expect(perk.Cost).to.equal(1)
                expect(perk.Stats == nil).to.beTrue()
                local other = {} --[[@as Player]]
                local equipped = true
                stub(assert(PW.Perks), "Get").with(function(ply)
                    return equipped and ply == other and { "ghost", "cold_blooded" } or {}
                end)
                expect(ai().Protected(owner)).to.beFalse()
                expect(ai().Protected(other)).to.beTrue()
                equipped = false
                expect(ai().Protected(other)).to.beFalse()
            end
        },
        {
            name = "AI targeting: reject owner, ally, dead and protected even on a retained target; accept FFA enemy",
            func = function()
                local target = {} --[[@as Player]]
                local eligible = ai().Eligible
                expect(eligible(owner, owner, true, true, false)).to.beFalse()
                expect(eligible(owner, target, true, false, false)).to.beFalse()
                expect(eligible(owner, target, false, true, false)).to.beFalse()
                expect(eligible(owner, target, true, true, false)).to.beTrue()
                expect(eligible(owner, target, true, true, true)).to.beFalse()
            end
        },
        {
            name = "AI targeting: blocked candidates cannot starve a later visible opponent; bounded checks",
            func = function()
                local attempts = 0
                local function visible(index)
                    attempts = attempts + 1
                    return index == 7
                end
                local choose = ai().Choose
                local found, cursor = choose(9, 1, visible)
                expect(found == nil).to.beTrue()
                expect(attempts).to.equal(4)
                found = choose(9, cursor, visible)
                expect(found).to.equal(7)
                expect(choose(0, 1, visible) == nil).to.beTrue()
                expect(attempts).to.equal(7)
            end
        },
        {
            name = "AI targeting: retained LOS spends one of four probes; cover and Cold Blooded allow reacquisition",
            func = function()
                ---@type Player[]
                local players = {}
                for i = 1, 6 do
                    local center = Vector(100 * i, 0, 0)
                    players[i] = { WorldSpaceCenter = function() return center end } --[[@as Player]]
                end
                local npc = { EyePos = function() return Vector() end,
                    GetForward = function() return Vector(1, 0, 0) end } --[[@as NPC]]
                local inst = fixture({ _Owner = owner, AILock = players[1], AIRange = 1200 })
                local plan = { start = Vector(), station = Vector(), facing = Angle(), team = 1 }
                local seen, protected, probes, retainedProbes = 1, false, 0, 0
                stub(player, "GetAll").returns(players)
                stub(ai(), "Opponent").returns(true)
                stub(ai(), "Protected").with(function(ply) return protected and ply == players[1] end)
                stub(util, "TraceLine").with(function(trace)
                    probes = probes + 1
                    if trace.endpos.x == 100 then retainedProbes = retainedProbes + 1 end
                    return { Entity = trace.endpos.x == 100 * seen and players[seen] or nil }
                end)
                local target, cursor = ai().Scan(inst, npc, plan, 2)
                expect(target == players[1]).to.beTrue()
                expect(cursor).to.equal(2)
                expect(probes).to.equal(1)

                seen, probes = 5, 0
                target, cursor = ai().Scan(inst, npc, plan, cursor)
                expect(target == nil).to.beTrue()
                expect(cursor).to.equal(5)
                expect(probes).to.equal(4)
                inst.AILock, probes = nil, 0
                target = ai().Scan(inst, npc, plan, cursor)
                expect(target == players[5]).to.beTrue()
                expect(probes).to.equal(1)

                inst.AILock, probes, retainedProbes = players[1], 0, 0
                target = ai().Scan(inst, npc, plan, 1)
                expect(target == nil).to.beTrue()
                expect(probes <= 4).to.beTrue()
                expect(retainedProbes).to.equal(1)

                inst.AILock, protected, probes = players[1], true, 0
                target = ai().Scan(inst, npc, plan, 2)
                expect(target == players[5]).to.beTrue()
                expect(probes).to.equal(4)
            end
        },
        {
            name = "AI registration: absent provider preserves both definitions and refuses use without spending",
            func = function()
                local lib = assert(PW.Streaks)
                local defs = { sentry = loadDefinition("sentry", true, {}),
                    attack_helicopter = loadDefinition("attack_helicopter", true) }
                local required = { Name = "string", Kills = "number", OnEquip = "function" }
                PW._Streaks = assert(lib._NewStore)({ lookup = function(id) return defs[id] end,
                    phase = function() return "LIVE" end, alive = function() return true end,
                    publish = function() end })
                for _, id in ipairs({ "sentry", "attack_helicopter" }) do
                    local def = defs[id]
                    local valid = PW.Registry.ValidateRequired(def, required)
                    expect(valid).to.beTrue()
                    expect(assert(def.Prepare)(def, owner)).to.beFalse()
                    expect(assert(def.BotShouldUse)(def, owner)).to.beFalse()
                    expect(pcall(def.OnEquip, fixture({}), owner)).to.beTrue()
                    expect(assert(lib.Give)(owner, id)).to.beTrue()
                    expect(assert(lib.Use)(owner, id)).to.beFalse()
                end
                expect(lib.Inventory(owner)).to.deepEqual({ "sentry", "attack_helicopter" })
                expect(next(assert(lib._Instances)) == nil).to.beTrue()
            end
        },
        {
            name = "AI registration: the server capability binds callbacks without returning runtime state",
            func = function()
                local bind = assert(assert(PW.Streaks).BindAI)
                for _, id in ipairs({ "sentry", "attack_helicopter" }) do
                    ---@type PW.Streak?
                    local bound
                    ---@param candidate PW.Streak
                    local function provide(candidate)
                        bound = candidate
                        expect(bind(candidate) == nil).to.beTrue()
                    end
                    local def = loadDefinition(id, true, { BindAI = provide })
                    expect(bound == def).to.beTrue()
                    expect(def.Prepare == ai().Prepare and def.OnEquip == ai().Deploy).to.beTrue()
                    expect(def.OnUnequip == ai().Retire and def.BotShouldUse == ai().BotReady).to.beTrue()
                end
            end
        },
        {
            name = "AI catalogue: both costs and score equivalents, mounted models and presentation",
            func = function()
                for id, kills in pairs({ sentry = 5, attack_helicopter = 9 }) do
                    local def = definition(id)
                    expect(def.Kills).to.equal(kills)
                    expect(def.Score).to.equal(kills * assert(PW.Streaks).ScorePerKill)
                    expect(util.IsValidModel(assert(def.AIModel))).to.beTrue()
                    expect(#assert(def.Description) > 0).to.beTrue()
                    expect(assert(def.Duration) > 0).to.beTrue()
                end
            end
        },
        {
            name = "AI deployment: failed ground or flight preflight leaves inventory untouched",
            func = function()
                local lib = assert(PW.Streaks)
                PW._Streaks = assert(lib._NewStore)({ lookup = definition, phase = function() return "LIVE" end,
                    alive = function() return true end, publish = function() end })
                stub(ai(), "Sentry").returns(nil)
                stub(ai(), "Flight").returns(nil)
                for _, id in ipairs({ "sentry", "attack_helicopter" }) do
                    expect(assert(lib.Give)(owner, id)).to.beTrue()
                    expect(assert(lib.Use)(owner, id)).to.beFalse()
                end
                expect(lib.Inventory(owner)).to.deepEqual({ "sentry", "attack_helicopter" })
            end
        },
        {
            name = "AI damage is attributed inside the non-chaining streak context and restored after the hit",
            func = function()
                local lib = assert(PW.Streaks)
                local observed = ""
                local shot = { Src = Vector(1, 2, 3), Dir = Vector(1, 0, 0), Spread = Vector(0.05, 0.05, 0) }
                local inst = fixture({ ClassName = "sentry", AIDamage = 12, _Owner = owner })
                local npc = { FireBullets = function(self, bullet)
                    if bullet.Damage == 12 and bullet.Attacker == owner and bullet.Inflictor == self
                        and bullet.Src == shot.Src and bullet.Dir == shot.Dir and bullet.Spread == shot.Spread
                        and ai().Intercept(inst, self, bullet) == nil and assert(lib.IsDamage)() then
                        observed = assert(lib.DamageStreakId)() or ""
                    end
                end } --[[@as NPC]]
                inst.AINPC = npc
                stub(ai(), "CanFire").returns(true)
                expect(ai().Intercept(inst, owner, shot) == nil).to.beTrue()
                expect(ai().Intercept(inst, npc, shot)).to.beFalse()
                expect(observed).to.equal("")
                ai().Flush(inst, engine.TickCount())
                expect(observed).to.equal("")
                ai().Flush(inst, engine.TickCount() + 1)
                expect(observed).to.equal("sentry")
                expect(assert(lib.IsDamage)()).to.beFalse()
            end
        },
        {
            name = "AI rounds: preserve base damage and native ballistics, override only helicopter ammo",
            func = function()
                stub(ai(), "CanFire").returns(true)
                local npc = {} --[[@as NPC]]
                for _, id in ipairs({ "attack_helicopter", "sentry" }) do
                    local def = definition(id)
                    local inst = fixture({ AINPC = npc, _Owner = owner, AIFlight = def.AIFlight,
                        ClassName = id, AIDamage = def.AIDamage })
                    local ammo = def.AIFlight and "HelicopterGun" or "Pistol"
                    local shot = { AmmoType = ammo, Src = Vector(4, 5, 6), Dir = Vector(0, 1, 0),
                        Spread = Vector(0.17, 0.17, 0.17), Num = 5, Damage = 0 }
                    expect(ai().Intercept(inst, npc, shot)).to.beFalse()
                    local bullet = assert(inst.AIPending).bullet
                    expect(bullet.AmmoType).to.equal(def.AIFlight and "AR2" or "Pistol")
                    expect(bullet.Damage).to.equal(assert(def.AIDamage))
                    expect(bullet.Src == shot.Src and bullet.Dir == shot.Dir).to.beTrue()
                    expect(bullet.Num == shot.Num and bullet.Spread == shot.Spread).to.beTrue()
                    expect(shot.AmmoType).to.equal(ammo)
                end
            end
        },
        {
            name = "AI fire: recheck retained lock, native enemy, Cold Blooded, sight and actual bore",
            func = function()
                local enemy = { WorldSpaceCenter = function() return Vector(300, 0, 0) end } --[[@as Player]]
                local current, protected, obstacle = enemy, false, 0
                local npc = { GetEnemy = function() return current end } --[[@as NPC]]
                local inst = fixture({ AINPC = npc, AILock = enemy, _Owner = owner,
                    AIRange = 1200, AIReady = false, AIFlight = true })
                local shot = { Src = Vector(), Dir = Vector(1, 0, 0) }
                stub(ai(), "Live").returns(true)
                stub(ai(), "Opponent").returns(true)
                stub(ai(), "Protected").with(function() return protected end)
                local probes = 0
                stub(util, "TraceLine").with(function()
                    probes = probes + 1
                    return { Hit = true, Entity = probes == obstacle and owner or enemy }
                end)
                expect(ai().CanFire(inst, shot)).to.beFalse()
                inst.AIReady, current = true, owner
                expect(ai().CanFire(inst, shot)).to.beFalse()
                current, protected = enemy, true
                expect(ai().CanFire(inst, shot)).to.beFalse()
                expect(probes).to.equal(0)
                protected, obstacle = false, 1
                expect(ai().CanFire(inst, shot)).to.beFalse()
                probes, obstacle = 0, 2
                expect(ai().CanFire(inst, shot)).to.beFalse()
                expect(ai().CanFire(inst, shot)).to.beTrue()
                shot.Dir = Vector(-1, 0, 0)
                expect(ai().CanFire(inst, shot)).to.beFalse()
                shot.Dir, inst.AIFlight = Vector(1, 0, 0), false
                local proxy = { IsValid = function() return true end,
                    IsMarkedForDeletion = function() return false end } --[[@as NPC]]
                inst.AIProxy = proxy
                expect(ai().CanFire(inst, shot)).to.beFalse()
                current = proxy
                expect(ai().CanFire(inst, shot)).to.beTrue()
                protected = true
                expect(ai().CanFire(inst, shot)).to.beFalse()
                protected, inst.AILock = false, nil
                expect(ai().CanFire(inst, shot)).to.beFalse()
                inst.AILock, inst.AIProxy = enemy, nil
                expect(ai().CanFire(inst, shot)).to.beFalse()
            end
        },
        {
            name = "AI replay: lost authorization cancels a queued shot and cannot resurrect it",
            func = function()
                local fired = false
                local npc = { FireBullets = function() fired = true end } --[[@as NPC]]
                local inst = fixture({ AINPC = npc, _Owner = owner,
                    ClassName = "sentry", AIDamage = 12 })
                local allowed = true
                stub(ai(), "CanFire").with(function() return allowed end)
                local shot = { Src = Vector(), Dir = Vector(1, 0, 0), Spread = Vector() }
                expect(ai().Intercept(inst, npc, shot)).to.beFalse()
                allowed = false
                ai().Flush(inst, engine.TickCount() + 1)
                allowed = true
                ai().Flush(inst, engine.TickCount() + 2)
                expect(fired).to.beFalse()
            end
        },
        {
            name = "AI impact: allies and owner are safe; incidental enemy hits do not consult Cold Blooded",
            func = function()
                local enemy = { IsValid = function() return true end, IsPlayer = function() return true end,
                    Alive = function() return true end,
                    GetObserverMode = function() return OBS_MODE_NONE end } --[[@as Player]]
                local hostile = true
                stub(PW, "IsEnemy").with(function(a, b) return hostile and a == owner and b == enemy end)
                stub(ai(), "Protected").returns(true)
                expect(ai().Opponent(owner, owner)).to.beFalse()
                expect(ai().Opponent(owner, enemy)).to.beTrue()
                hostile = false
                expect(ai().Opponent(owner, enemy)).to.beFalse()
            end
        },
        {
            name = "AI armor: only enemy damage counts, contact is suppressed, lethal damage retires the NPC",
            func = function()
                local hp, removed = 70, false
                local npc = { SetHealth = function(_, n) hp = n end } --[[@as NPC]]
                local inst = fixture({ AINPC = npc, AIHP = hp, _Owner = owner,
                    Remove = function() removed = true end })
                local attacker = owner
                local damage = { GetAttacker = function() return attacker end,
                    GetInflictor = function() return attacker end,
                    GetDamage = function() return 40 end, SetDamage = function() end } --[[@as CTakeDamageInfo]]
                stub(ai(), "Opponent").with(function(_, other) return other ~= owner end)
                expect(ai().Damage(inst, npc, damage)).to.beTrue()
                expect(hp).to.equal(70)
                attacker = npc
                expect(ai().Damage(inst, owner, damage)).to.beTrue()
                attacker = {} --[[@as Player]]
                expect(ai().Damage(inst, npc, damage)).to.beTrue()
                expect(hp).to.equal(30)
                expect(removed).to.beFalse()
                expect(ai().Damage(inst, npc, damage)).to.beTrue()
                expect(removed).to.beTrue()
            end
        },
        {
            name = "AI cleanup: end and abort retire native NPCs, tracks and their instance owners",
            func = function()
                local lib = assert(PW.Streaks)
                local module = assert(PW.Modules.GetStored("streaks"))
                PW._Streaks = assert(lib._NewStore)({ lookup = definition, phase = function() return "LIVE" end,
                    alive = function() return true end, publish = function() end })
                local start = Vector(0, 0, 300)
                local plan = { start = start, station = start, facing = Angle(), team = 1 }
                stub(ai(), "Sentry").returns(plan)
                stub(ai(), "Flight").returns({ start = start, station = start + Vector(2400, 0, 0),
                    facing = Angle(), team = 1 })
                for _, id in ipairs({ "sentry", "attack_helicopter" }) do
                    expect(assert(lib.Give)(owner, id)).to.beTrue()
                    expect(assert(lib.Use)(owner, id)).to.beTrue()
                    local inst = assert(next(assert(lib._Instances)))
                    local npc, track, proxy = assert(inst.AINPC), inst.AITrack, inst.AIProxy
                    expect(IsValid(npc)).to.beTrue()
                    expect(npc:IsNPC()).to.beTrue()
                    expect(npc:Health()).to.equal(assert(inst.AIHealth))
                    expect(ai().Intercept(inst, npc, { Src = start, Dir = Vector(1, 0, 0) })).to.beFalse()
                    expect(inst.AIPending == nil).to.beTrue()
                    if id == "sentry" then
                        expect(npc:GetClass()).to.equal("npc_turret_floor")
                        expect(npc:GetPhysicsObject():IsMotionEnabled()).to.beFalse()
                        local marker = assert(proxy)
                        expect(marker:GetClass()).to.equal("npc_bullseye")
                        expect(marker:GetNoDraw()).to.beTrue()
                        expect(marker:IsSolid()).to.beFalse()
                        expect(marker:IsFlagSet(FL_NOTARGET)).to.beTrue()
                        expect(npc:Disposition(marker)).to.equal(D_NU)
                        local center = start + Vector(350, 0, 40)
                        local enemy = { WorldSpaceCenter = function() return center end } --[[@as Player]]
                        ai().Lock(inst, npc, enemy)
                        expect(npc:GetEnemy() == marker and inst.AILock == enemy).to.beTrue()
                        expect(npc:Disposition(marker)).to.equal(D_HT)
                        expect(marker:IsFlagSet(FL_NOTARGET)).to.beFalse()
                        local previousPoint = marker:GetPos()
                        center = center + Vector(0, 100, 0)
                        ai().Lock(inst, npc, enemy)
                        expect(marker == inst.AIProxy and previousPoint ~= marker:GetPos()).to.beTrue()
                        ai().Lock(inst, npc, nil)
                        expect(not IsValid(npc:GetEnemy()) and inst.AILock == nil).to.beTrue()
                        expect(npc:Disposition(marker)).to.equal(D_NU)
                        expect(marker:IsFlagSet(FL_NOTARGET)).to.beTrue()
                    else
                        expect(proxy == nil).to.beTrue()
                        expect(npc:GetClass()).to.equal("npc_helicopter")
                        expect(assert(track):GetClass()).to.equal("path_track")
                        expect(assert(track):GetPos():Distance(npc:GetPos()) > 1200).to.beTrue()
                        expect(npc:GetInternalVariable("m_bBombingSuppressed")).to.beTrue()
                        expect(npc:GetInternalVariable("m_bDeadlyShooting")).to.beTrue()
                        expect(inst.AIReady).to.beFalse()
                    end
                    if id == "sentry" then PW.Call(module, "PW_MatchEnd", {})
                    else PW.Call(module, "PW_MatchEnd", nil) end
                    expect(inst:IsValid()).to.beFalse()
                    expect(next(assert(lib._Instances)) == nil).to.beTrue()
                    inst:Remove()
                    expect(not IsValid(npc) or npc:IsMarkedForDeletion()).to.beTrue()
                    if track then expect(not IsValid(track) or track:IsMarkedForDeletion()).to.beTrue() end
                    if proxy then expect(not IsValid(proxy) or proxy:IsMarkedForDeletion()).to.beTrue() end
                end
            end
        }
    }
}
