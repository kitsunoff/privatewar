-- T-5.10 / T-11.6: preferences among viable combat positions, not new movement or objective owners.
local function spot(y, score)
    return { pos = Vector(0, y, 0), spot = true, pre = score, hidden = true, standOpen = true }
end

local threat = Vector(900, 0, 0)
local function choose(candidates, mates)
    local tactics = assert(PW.BotTactics)
    return assert(tactics._CoverChoice(candidates, threat, 10, mates))
end

return {
    groupName = "PW combat position spacing",
    cases = {
        {
            name = "A comparable firing position wins over an occupied stand peek without mutating candidates",
            func = function()
                local a, b = spot(0, 1), spot(140, 0.95)
                local list = { a, b }
                local choice = choose(list, { Vector(0, 32, 0) })
                expect(choice.pos).to.equal(b.pos)
                expect(choice.peek).to.equal(b.pos)
                expect(choice.standPeek).to.equal(true)
                expect(choose(list, {}).pos).to.equal(a.pos)
                expect(choose(list, { Vector(0, 600, 0) }).pos).to.equal(a.pos)
                expect(a.pre).to.equal(1)
                expect(#list).to.equal(2)
            end
        },
        {
            name = "A better guess cannot mask a comparable verified alternative to occupied cover",
            func = function()
                local tactics = assert(PW.BotTactics)
                local a, b, c = spot(373, 0), spot(50, 0), spot(-431, 0)
                a.spot, b.standOpen, c.spot = false, false, false
                for _, cand in ipairs({ a, b, c }) do
                    cand.pre = assert(tactics.PreScore(cand, Vector(), threat))
                end
                -- A scores 1.13 occupied, B 1.11 guessed, C 1.08 verified and free.
                expect(choose({ a, b, c }, {}).pos).to.equal(a.pos)
                expect(choose({ b, c }, {}).guessed).to.beTrue()
                expect(choose({ a, b, c }, { a.pos }).pos).to.equal(c.pos)
                expect(choose({ a, b }, { a.pos }).pos).to.equal(a.pos)
            end
        },
        {
            name = "A shared peek is avoided even if the hiding point itself is free",
            func = function()
                local hidden = spot(0, 1)
                hidden.standOpen = false
                local near, far = Vector(0, 100, 0), Vector(0, -120, 0)
                local list = { hidden, { pos = near, open = true }, { pos = far, open = true } }
                expect(choose(list, {}).peek).to.equal(near)
                expect(choose(list, { near }).peek).to.equal(far)
            end
        },
        {
            name = "Tight space, weak cover and an unverified angle keep the original usable position",
            func = function()
                local a, b = spot(0, 1), spot(140, 0.95)
                expect(choose({ a }, { a.pos }).pos).to.equal(a.pos)
                expect(choose({ a, b }, { a.pos, b.pos }).pos).to.equal(a.pos)
                expect(choose({ a, spot(140, 0.3) }, { a.pos }).pos).to.equal(a.pos)
                local guessed = spot(140, 1.45)
                guessed.standOpen = false
                expect(choose({ a, guessed }, { a.pos }).pos).to.equal(a.pos)
            end
        },
        {
            name = "Carrier restrictions retain the route-local fallback if the free cover is a detour",
            func = function()
                local a, b = spot(0, 1), spot(400, 0.95)
                local cover = choose({ a, b }, { a.pos })
                expect(cover.pos).to.equal(b.pos)
                local tactics = assert(PW.BotTactics)
                stub(tactics, "CarrierOf").with(function() return threat end)
                stub(tactics, "FactsOf").with(function() return { cover = cover, pos = Vector() } end)
                local ctx = assert(PW.BotBrain).NewState().ctx
                ctx.now = 10
                expect(assert(tactics.CoverFor(ctx, threat)).pos).to.equal(a.pos)
                ctx.now = 50
                expect(tactics.CoverFor(ctx, threat)).to.beNil()
            end
        },
        {
            name = "Safe strafes favour the free side; both occupied or both clear preserve randomness",
            func = function()
                local roll = assert(PW.BotTactics)._SpacingRoll
                local left, right = Vector(0, 60, 0), Vector(0, -60, 0)
                expect(roll(left, right, { left }, 0.1) >= 0.5).to.equal(true)
                expect(roll(left, right, { right }, 0.9) < 0.5).to.equal(true)
                expect(roll(left, right, { left, right }, 0.2)).to.equal(0.2)
                expect(roll(left, right, {}, 0.7)).to.equal(0.7)
                local f = { visible = true, grounded = true, nav = false, sliding = false, now = 1,
                    speed = 200, left = true, right = false, target = NULL }
                local plan = assert(PW.BotCombatMovement).Plan
                expect(plan(f, nil, roll(left, right, { left }, 0.1), 0).side).to.equal(-1)
                f.left = false
                expect(plan(f, nil, 0.2, 0).side).to.equal(0)
            end
        },
        {
            name = "Plan rechecks spacing on target change, never redirects a held leg or steers a slide",
            func = function()
                local def = assert(assert(PW.Registries.modules).Get("bots_combat_movement"))
                local sliding, alive, samples = false, true, 0
                local bot = { Alive = function() return true end, OnGround = function() return true end,
                    IsPlayer = function() return true end, Team = function() return 1 end,
                    GetMoveType = function() return MOVETYPE_WALK end, WaterLevel = function() return 0 end,
                    GetRunSpeed = function() return 320 end, GetVelocity = function() return Vector(0, 100, 0) end,
                    GetPos = function() return Vector() end, EyeAngles = function() return Angle() end,
                    GetSliding = function() return sliding end,
                    Crouching = function() return false end } --[[@as Player]]
                local mate = { Team = function() return 1 end, Alive = function() return alive end,
                    GetPos = function() return Vector(0, 90, 0) end }
                local a, b = { IsPlayer = function() return false end }, { IsPlayer = function() return false end }
                local valid, entity = IsValid, isentity
                stub(_G, "IsValid").with(function(v) return v == bot or v == a or v == b or valid(v) end)
                stub(_G, "isentity").with(function(v) return v == bot or entity(v) end)
                stub(player, "Iterator").with(function() samples = samples + 1 return ipairs({ mate }) end)
                stub(PW, "IsEnemy").returns(false)
                stub(assert(PW.BotTactics), "Random").returns(0)
                stub(assert(PW.BotCombatMovement), "Safe").returns(true)
                local frame, intent = {}, { buttons = IN_ATTACK }
                local ctx = assert(PW.BotBrain).NewState().ctx
                ctx.bot, ctx.state, ctx.now = bot, frame, 10
                ctx.board = { bot = bot, team = 1, _behaviorOwner = frame, intent = intent }
                ---@param previous PW.CombatMovePlan
                ---@return PW.CombatMovePlan
                local function plan(previous, target)
                    intent.drive = previous.drive
                    local contact = { ent = target, visible = true, pos = threat, vel = Vector(),
                        time = 10, source = "sight" }
                    return assert(PW.Call(def, "Plan", bot, ctx, previous, contact)) --[[@as PW.CombatMovePlan]]
                end
                local old = { side = -1, target = a, untilAt = 10.2, drive = Vector(0, -320, 0) }
                expect(plan(old, a).side).to.equal(-1)
                expect(samples).to.equal(0)
                local changed = plan(old, b)
                expect(changed.side).to.equal(1)
                expect(changed.untilAt > old.untilAt).to.beTrue()
                expect(samples).to.equal(1)
                sliding, old.slideAt = true, 9.9
                expect(plan(old, a).side).to.equal(-1)
                local stopped = plan(old, b)
                expect(stopped.drive).to.beNil()
                expect(samples).to.equal(1)
                sliding = false
                expect(plan(stopped, b).side).to.equal(1)
                alive, ctx.now = false, changed.untilAt
                expect(plan(changed, b).side).to.equal(-1)
                expect(samples).to.equal(3)
            end
        },
        {
            name = "Occupancy is a bounded fresh sample: no self, FFA, enemy, dead or departed positions",
            func = function()
                local sample = assert(assert(PW.BotTactics)._CombatMates)
                local alive, pos, reads = true, Vector(), 0
                local function actor(teamId)
                    return { Team = function() return teamId end, Alive = function() return alive end,
                        GetPos = function() reads = reads + 1 return pos end }
                end
                local bot, mate, enemy = actor(1), actor(1), actor(1)
                local list = { bot, mate, enemy, actor(2) }
                stub(player, "Iterator").with(function() return ipairs(list) end)
                stub(PW, "IsEnemy").with(function(_, other) return other == enemy end)
                local who = bot --[[@as Player]]
                expect(#sample(who, nil)).to.equal(0)
                expect(#sample(who, 1)).to.equal(1)
                expect(reads).to.equal(1)
                alive = false
                expect(#sample(who, 1)).to.equal(0)
                alive, pos = true, Vector(500, 0, 0)
                expect(sample(who, 1)[1]).to.equal(pos)
                list = {}
                expect(#sample(who, 1)).to.equal(0)
                for i = 1, 100 do list[i] = actor(1) end
                reads = 0
                expect(#sample(who, 1)).to.equal(32)
                expect(reads).to.equal(32)
            end
        }
    }
}
