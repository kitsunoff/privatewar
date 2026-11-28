-- S&D carrier focus (07-bots.md d.17, maintainer decision 2026-11-28): while a bot carries the bomb in Search and
-- Destroy it stays on task. It never runs search or third_party, takes only short cover near its way to the site,
-- and does not flank back to a threat after a reload; it still fights back. Pure cases: the brain's Think over the
-- real behaviour files with fixture facts (board.tactics, contacts, the objective facts of the ctx api) and a fake
-- bot; the carrier rules themselves are pure functions of PW.BotTactics (sh_carrier.lua).

local now = 1000
local botId = 7
local site = Vector(4000, 0, 0)

---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.BotTacticsLib
local function tactics()
    return must(PW.BotTactics)
end

local ids = { "fight", "take_cover", "reload_cover", "retaliate", "search", "third_party", "throw_equipment", "idle" }

---@return PW.BotBehavior[]
local function behaviors()
    local registry = must(PW.BotBehaviors)
    ---@type PW.BotBehavior[]
    local list = {}
    for _, id in ipairs(ids) do list[#list + 1] = must(registry.Get(id)) --[[@as PW.BotBehavior]] end
    return list
end

---The S&D plant objective of the round: only the carrier (botId) is eligible.
---@param carrier integer?
---@return PW.BotObjective
local function plant(carrier)
    return { id = "snd_A_plant", action = "plant", revision = 1, pos = site, radius = 160, weight = 1, want = 1,
        eligible = { [carrier or botId] = true }, zone = { pos = site, radius = 160, above = 96, below = 16 } }
end

---@param over table<string, any>?
---@return PW.BotCombatFacts
local function facts(over)
    ---@type table<string, any>
    local f = { at = now, pos = Vector(0, 0, 0), health = 100, maxHealth = 100, clip = 30, capacity = 30,
        reserve = 90, reloading = false, lethal = 0, profile = tactics().ProfileFor(nil, nil, "regular") }
    for k, v in pairs(over or {}) do f[k] = v end
    return f --[[@as PW.BotCombatFacts]]
end

---@param name string
---@return Entity
local function enemy(name)
    return { name = name } --[[@as Entity]]
end

---@param ent Entity
---@param pos Vector
---@param visible boolean
---@param source string
---@param age number?
---@return PW.BotContact
local function contact(ent, pos, visible, source, age)
    return { ent = ent, pos = pos, vel = Vector(0, 0, 0), time = now - (age or 0), visible = visible, source = source }
end

local fakeBot = { IsValid = function() return true end, Alive = function() return true end,
    UserID = function() return botId end, GetPos = function() return Vector(0, 0, 0) end } --[[@as Player]]

---@param f PW.BotCombatFacts
---@param contacts PW.BotContact[]?
---@return PW.BotBoard
local function board(f, contacts)
    ---@type table<Entity, PW.BotContact>
    local memory = {}
    for _, c in ipairs(contacts or {}) do memory[c.ent] = c end
    return { bot = fakeBot, tactics = f, contacts = contacts or {}, memory = memory, intent = { buttons = 0 } }
end

---A fake ctx api: goals land on the board (status "moving"), the objective facts are a fixture.
---@param b PW.BotBoard
---@param mode string
---@param objectives PW.BotObjective[]
---@return PW.BotBrainApi, table<string, any[]>
local function fakeApi(b, mode, objectives)
    ---@type table<string, any[]>
    local calls = { setGoal = {} }
    ---@type PW.BotBrainApi
    local api = {
        mode = mode,
        facts = function()
            return { pos = b.tactics.pos, team = 1, mode = mode, objectives = objectives, mates = {}, deaths = {},
                candidates = {}, stationary = false, teamwork = 1 }
        end,
        setGoal = function(_, point, radius, priority)
            calls.setGoal[#calls.setGoal + 1] = { point = point, radius = radius, priority = priority }
            b.goal = { point = point, projected = point, radius = radius, priority = priority, status = "moving",
                since = now }
            return true, "moving"
        end,
        clearGoal = function() b.goal = nil end,
        searchPlan = function()
            return { Vector(500, 0, 0), Vector(800, 0, 0), Vector(500, 300, 0), Vector(500, -300, 0),
                Vector(1300, 0, 0) }
        end,
        useEquipment = function() return true end
    }
    return api, calls
end

---One brain tick; carrier selects the objective fixture (the carrier's plant objective, else a defender's hold).
---@param b PW.BotBoard
---@param carrier boolean
---@param mode string?
---@return string, PW.BotBrainState, PW.BotBrainEnv, table<string, any[]>
local function think(b, carrier, mode)
    local brain = must(PW.BotBrain)
    local state = brain.NewState()
    local objectives = carrier and { plant() } or { plant(botId + 1) }
    local api, calls = fakeApi(b, mode or "snd", objectives)
    ---@type PW.BotBrainEnv
    local env = { bot = fakeBot, board = b, behaviors = behaviors(), random = function() return 0 end, api = api }
    brain.Think(state, env, now)
    local top = state.stack[#state.stack]
    return top and top.id or "-", state, env, calls
end

---@param state PW.BotBrainState
---@return string
local function topOf(state)
    local top = state.stack[#state.stack]
    return top and top.id or "-"
end

---A cover fixture searched against a threat ahead on the way to the site.
---@param pos Vector
---@param peek Vector?
---@return PW.BotCover
local function coverAt(pos, peek)
    return { pos = pos, peek = peek or pos, standPeek = peek == nil, threatPos = Vector(900, 0, 0), at = now - 0.5,
        score = 1 }
end

local routeCover = coverAt(Vector(100, 150, 0)) -- beside the bot, on the way to the site
local behindCover = coverAt(Vector(-200, 150, 0)) -- back, away from the site
local sideCover = coverAt(Vector(0, 500, 0)) -- far to the side (another room)

---Ticks the brain every 0.25 s up to `untilT` seconds after now; the first goal is reached at once.
---@param state PW.BotBrainState
---@param env PW.BotBrainEnv
---@param untilT number
local function run(state, env, untilT)
    local b = env.board
    for t = 0.25, untilT, 0.25 do
        if b.goal ~= nil then b.goal.status = "arrived" end
        must(PW.BotBrain).Think(state, env, now + t)
    end
end

return {
    groupName = "PW S&D carrier focus",
    cases = {
        {
            name = "SND carrier focus: only the eligible attacker's plant objective in S&D marks a carrier",
            func = function()
                local lib = tactics()
                expect(lib.CarrierSite(true, { plant() }, botId)).to.equal(site)
                expect(lib.CarrierSite(true, { plant() }, botId + 1)).to.beNil()
                expect(lib.CarrierSite(false, { plant() }, botId)).to.beNil()
                local hold = plant()
                hold.action = "hold"
                expect(lib.CarrierSite(true, { hold }, botId)).to.beNil()
                local open = plant()
                open.eligible = nil
                expect(lib.CarrierSite(true, { open }, botId)).to.beNil()
                expect(lib.CarrierSite(true, {}, botId)).to.beNil()
                expect(lib.CarrierSite(true, { plant() }, 0)).to.beNil()
            end
        },
        {
            name = "SND carrier focus: route cover is near the carrier and costs little detour toward the site",
            func = function()
                local lib = tactics()
                local pos = Vector(0, 0, 0)
                expect(lib.RouteLocal(pos, routeCover.pos, site)).to.beTrue()
                expect(lib.RouteLocal(pos, Vector(300, 0, 0), site)).to.beTrue()
                expect(lib.RouteLocal(pos, behindCover.pos, site)).to.beFalse()
                expect(lib.RouteLocal(pos, sideCover.pos, site)).to.beFalse()
                expect(lib.RouteLocal(pos, Vector(lib.Config.carrierCoverRadius + 50, 0, 0), site)).to.beFalse()
                expect(lib.CarrierCover(routeCover, pos, site)).to.beTrue()
                expect(lib.CarrierCover(coverAt(routeCover.pos, Vector(-300, 300, 0)), pos, site)).to.beFalse()
                expect(lib.CarrierCover(behindCover, pos, site)).to.beFalse()
            end
        },
        {
            name = "SND carrier focus: the carrier never searches; a lost enemy is still searched by other bots",
            func = function()
                local a = enemy("a")
                local lost = { contact(a, Vector(500, 0, 0), false, "sight", 3) }
                expect(think(board(facts(), lost), false)).to.equal("search")
                local id, _, _, calls = think(board(facts(), lost), true)
                expect(id ~= "search").to.beTrue()
                expect(#calls.setGoal).to.equal(0)
                expect(think(board(facts(), lost), true, "tdm")).to.equal("search")
            end
        },
        {
            name = "SND carrier focus: the carrier never joins a heard fight; other bots still third-party",
            func = function()
                local a = enemy("a")
                local heard = { contact(a, Vector(1500, 0, 0), false, "gunfire", 1) }
                expect(think(board(facts(), heard), false)).to.equal("third_party")
                expect(think(board(facts(), heard), true) ~= "third_party").to.beTrue()
            end
        },
        {
            name = "SND carrier focus: the carrier still fights a visible enemy",
            func = function()
                local a = enemy("a")
                expect(think(board(facts(), { contact(a, Vector(900, 0, 0), true, "sight") }), true))
                    .to.equal("fight")
            end
        },
        {
            name = "SND carrier focus: the carrier takes only cover near its way to the site",
            func = function()
                local a = enemy("a")
                local seen = { contact(a, Vector(900, 0, 0), true, "sight") }
                local function hurt(cover)
                    return facts({ health = 40, hurtAt = now - 0.5, attacker = a, cover = cover })
                end
                local id, _, _, calls = think(board(hurt(routeCover), seen), true)
                expect(id).to.equal("take_cover")
                expect(must(calls.setGoal[1]).point).to.equal(routeCover.pos)
                expect(think(board(hurt(behindCover), seen), false)).to.equal("take_cover")
                expect(think(board(hurt(behindCover), seen), true)).to.equal("fight")
                expect(think(board(hurt(sideCover), seen), true)).to.equal("fight")
                local peekAway = coverAt(routeCover.pos, Vector(-300, 300, 0))
                expect(think(board(hurt(peekAway), seen), true)).to.equal("fight")
            end
        },
        {
            name = "SND carrier focus: the carrier's cover run ends within its cap; an ordinary bot's runs on",
            func = function()
                local a = enemy("a")
                local seen = { contact(a, Vector(900, 0, 0), true, "sight") }
                local cap = tactics().Config.carrierCoverTime
                local f = facts({ health = 40, hurtAt = now - 0.5, attacker = a, cover = routeCover })
                local id, state, env = think(board(f, seen), false)
                expect(id).to.equal("take_cover")
                run(state, env, cap + 0.5)
                expect(topOf(state)).to.equal("take_cover")
                f = facts({ health = 40, hurtAt = now - 0.5, attacker = a, cover = routeCover })
                id, state, env = think(board(f, seen), true)
                expect(id).to.equal("take_cover")
                run(state, env, cap + 0.5)
                expect(topOf(state) ~= "take_cover").to.beTrue()
            end
        },
        {
            name = "SND carrier focus: after a reload the carrier does not flank back toward the threat",
            func = function()
                local a = enemy("a")
                for _, carrier in ipairs({ false, true }) do
                    local b = board(facts({ clip = 3 }), { contact(a, Vector(900, 0, 0), true, "sight") })
                    local id, state, env, calls = think(b, carrier)
                    expect(id).to.equal("reload_cover")
                    b.tactics = facts({ clip = 30 })
                    local lost = contact(a, Vector(900, 0, 0), false, "sight", 0.1)
                    b.contacts, b.memory = { lost }, { [a] = lost }
                    must(PW.BotBrain).Think(state, env, now + 0.1)
                    local flanked = false
                    for _, call in ipairs(calls.setGoal) do
                        if call.radius == 64 then flanked = true end
                    end
                    expect(flanked).to.equal(not carrier)
                end
            end
        }
    }
}
