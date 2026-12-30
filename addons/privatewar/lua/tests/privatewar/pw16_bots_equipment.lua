-- Exercise the real facts refresh and behavior lifecycle with an indexed equipment boundary.
local now = 1000
local lost = { ent = {} --[[@as Entity]], pos = Vector(900, 0, 0), vel = vector_origin,
    time = now - 1, visible = false, source = "sight" }

---@class PW.TestBotEquipmentEntry
---@field id string
---@field count integer

---@class PW.TestBotEquipmentUse
---@field owner Player
---@field slot string
---@field index? integer
---@field item? string

---@param id string
---@param count integer
---@return PW.TestBotEquipmentEntry
local function entry(id, count)
    return { id = id, count = count }
end

---@param id string
---@return PW.BotBehavior
local function behavior(id)
    return assert(assert(PW.BotBehaviors).Get(id)) --[[@as PW.BotBehavior]]
end

---@param id string
---@param weapon string
---@param throwable boolean?
---@return PW.Entity
local function profile(id, weapon, throwable)
    return { ClassName = id, Category = "lethal", Weapon = weapon, BotThrowable = throwable,
        IsValid = function() return true end } --[[@as PW.Entity]]
end

---@param stub fun(tbl: table, key: string): GLuaTest_Stub
---@param stock table<string, table<integer, PW.TestBotEquipmentEntry>>
---@param health integer
---@return PW.BotBoard, PW.TestBotEquipmentUse[], { refuse: boolean }
local function setup(stub, stock, health)
    local equipment = assert(PW.Equipment)
    local registry = assert(PW.Registries).equipment
    local get = registry.Get
    local profiles = {
        fixture_device = profile("fixture_device", "weapon_fixture_device"),
        fixture_throwable = profile("fixture_throwable", "weapon_fixture_throwable", true),
        fixture_other = profile("fixture_other", "weapon_fixture_other", true)
    }
    stub(registry, "Get").with(function(id) return profiles[id] or get(id) end)
    local bot = {
        GetPos = function() return vector_origin end,
        Health = function() return health end,
        GetMaxHealth = function() return 100 end,
        GetActiveWeapon = function() return NULL end,
        GetWeapons = function() return {} end,
        GetVelocity = function() return vector_origin end,
        GetRunSpeed = function() return 250 end,
        OnGround = function() return true end,
        Crouching = function() return false end
    } --[[@as Player]]
    ---@type PW.TestBotEquipmentUse[]
    local calls = {}
    local policy = { refuse = false }
    ---@param ply Player
    ---@param slot string
    ---@param index integer?
    ---@return PW.TestBotEquipmentEntry?
    local function at(ply, slot, index)
        local items = ply == bot and stock[slot] or nil
        return items ~= nil and items[index or 1] or nil
    end
    stub(equipment, "Item").with(function(ply, slot, index)
        local item = at(ply, slot, index)
        return item ~= nil and item.id or nil
    end)
    stub(equipment, "Count").with(function(ply, slot, index)
        local item = at(ply, slot, index)
        return item ~= nil and item.count or 0
    end)
    ---@type table<PW.TestBotEquipmentEntry, table>
    local refs = {}
    ---@param ply Player
    ---@param slot string
    ---@param index integer?
    ---@return table?
    local function entryRef(ply, slot, index)
        local item = at(ply, slot, index)
        if item == nil then return nil end
        local ref = refs[item] or {}
        refs[item] = ref
        return ref
    end
    rawset(equipment, "EntryRef", entryRef)
    ---@param ply Player
    ---@param slot string
    ---@param _ PW.EquipmentUse?
    ---@param index integer?
    local function recordUse(ply, slot, _, index)
        local item = at(ply, slot, index)
        calls[#calls + 1] = { owner = ply, slot = slot, index = index, item = item ~= nil and item.id or nil }
        if policy.refuse or item == nil or item.count <= 0 then return false end
        item.count = item.count - 1
        return true
    end
    stub(equipment, "Use").with(recordUse)
    local board = { bot = bot, intent = { buttons = 0 }, contacts = {}, memory = {} } --[[@as PW.BotBoard]]
    assert(PW.BotTactics).Refresh(bot, board)
    return board, calls, policy
end

---@param board PW.BotBoard
---@param contacts PW.BotContact[]
---@return PW.BotBrainCtx
local function context(board, contacts)
    local ctx = assert(PW.BotBrain).NewState().ctx
    ctx.bot, ctx.board, ctx.now, ctx.state, ctx.contacts = board.bot, board, now, {}, contacts
    return ctx
end

---@param board PW.BotBoard
---@param def PW.BotBehavior
---@return PW.BotBrainEnv
local function environment(board, def)
    return { bot = board.bot, board = board, behaviors = { def }, random = function() return 0 end }
end

---@param ctx PW.BotBrainCtx
---@return PW.BotTransition
local function finishThrow(ctx)
    local def = behavior("throw_equipment")
    ctx.now = now + 1
    return assert(def:Update(ctx.bot, ctx))
end

local function stimsAbsent()
    return not file.Exists("privatewar/bot_behaviors/use_stim.lua", "LUA")
end

return {
    groupName = "PW 1.6 indexed bot equipment",
    beforeEach = function(state)
        state.equipment = assert(PW.Equipment)
        state.oldEntryRef = rawget(state.equipment, "EntryRef")
    end,
    afterEach = function(state)
        rawset(state.equipment, "EntryRef", state.oldEntryRef)
        if state.hideStims then rawset(PW, "Stims", state.oldStims) end
    end,
    cases = {
        {
            name = "Built-in Frag opts into the existing lethal bot throw; Flash does not",
            func = function()
                local registry = assert(PW.Registries).equipment
                expect(rawget(assert(registry.Get("frag")), "BotThrowable")).to.beTrue()
                expect(rawget(assert(registry.Get("flash")), "BotThrowable") == true).to.beFalse()
            end
        },
        {
            name = "Without stims, a bot aims then spends only charged lethal index two and keeps its brain cooldown",
            func = function(state)
                state.hideStims, state.oldStims = true, rawget(PW, "Stims")
                rawset(PW, "Stims", nil)
                local lethal = { entry("frag", 0), entry("fixture_throwable", 2) }
                local board, calls = setup(stub, { lethal = lethal }, 100)
                board.contacts, board.memory = { lost }, { [lost.ent] = lost }
                local def = behavior("throw_equipment")
                expect(def:Rank(board.bot, context(board, { lost }))).to.equal("combat")
                local brain = assert(PW.BotBrain)
                local run = brain.NewState()
                local env = environment(board, def)
                brain.Think(run, env, now)
                expect(board.target).to.equal(lost.ent)
                expect(#calls).to.equal(0)
                brain.Think(run, env, now + 0.5)
                expect(#calls).to.equal(0)
                brain.Think(run, env, now + 1)
                expect(#calls).to.equal(1)
                expect(calls[1].owner).to.equal(board.bot)
                expect(calls[1].slot).to.equal("lethal")
                expect(calls[1].index).to.equal(2)
                expect(calls[1].item).to.equal("fixture_throwable")
                expect(lethal[1].count).to.equal(0)
                expect(lethal[2].count).to.equal(1)
                expect(board.target).to.beNil()
                expect(run.cooldowns.throw_equipment).to.equal(now + 13)
                brain.Think(run, env, now + 2)
                expect(#calls).to.equal(1)
                expect(#run.stack).to.equal(0)
            end
        },
        {
            name = "A charged non-opt-in device and tactical Flash do not qualify for the throw",
            func = function()
                local board, calls = setup(stub, { lethal = { entry("fixture_device", 2), entry("frag", 0) },
                    tactical = { entry("flash", 1) } }, 100)
                local def = behavior("throw_equipment")
                local ctx = context(board, { lost })
                expect(def:Rank(board.bot, ctx)).to.beFalse()
                def:Update(board.bot, ctx)
                expect(board.target).to.beNil()
                expect(#calls).to.equal(0)
            end
        },
        {
            name = "A charged device is skipped for index two without changing the remembered-sighting policy",
            func = function()
                local lethal = { entry("fixture_device", 2), entry("fixture_throwable", 1) }
                local board, calls = setup(stub, { lethal = lethal }, 100)
                local def = behavior("throw_equipment")
                ---@type table<string, any>[]
                local rejected = { { visible = true }, { time = now - 5 }, { source = "gunfire" },
                    { pos = Vector(150, 0, 0) }, { pos = Vector(1900, 0, 0) } }
                for _, patch in ipairs(rejected) do
                    local bad = table.Copy(lost)
                    table.Merge(bad, patch)
                    expect(def:Rank(board.bot, context(board, { bad }))).to.beFalse()
                end
                local ctx = context(board, { lost })
                expect(def:Rank(board.bot, ctx)).to.equal("combat")
                def:Update(board.bot, ctx)
                expect(finishThrow(ctx).reason).to.equal("grenade thrown")
                expect(#calls).to.equal(1)
                expect(calls[1].index).to.equal(2)
                expect(lethal[1].count).to.equal(2)
                expect(lethal[2].count).to.equal(0)
            end
        },
        {
            name = "A stale aimed throw does not spend a replaced generation, a charged sibling, or an empty pick",
            func = function()
                local lethal = { entry("fixture_other", 0), entry("fixture_throwable", 1) }
                local board, calls = setup(stub, { lethal = lethal }, 100)
                local def = behavior("throw_equipment")
                local replacements = { entry("fixture_other", 1), entry("fixture_throwable", 0),
                    entry("fixture_throwable", 1) }
                for _, replacement in ipairs(replacements) do
                    lethal[1], lethal[2] = entry("fixture_other", 0), entry("fixture_throwable", 1)
                    assert(PW.BotTactics).Refresh(board.bot, board)
                    local ctx = context(board, { lost })
                    expect(def:Rank(board.bot, ctx)).to.equal("combat")
                    def:Update(board.bot, ctx)
                    lethal[1], lethal[2] = entry("frag", 1), replacement
                    local result = finishThrow(ctx)
                    expect(result.reason).to.equal("no grenade")
                    expect(#calls).to.equal(0)
                    expect(lethal[1].count).to.equal(1)
                end
            end
        },
        {
            name = "Equipment owner refusal of an exact throw ends the run without trying a sibling",
            func = function()
                local lethal = { entry("fixture_throwable", 1), entry("fixture_other", 1) }
                local board, calls, policy = setup(stub, { lethal = lethal }, 100)
                policy.refuse = true
                local def = behavior("throw_equipment")
                local ctx = context(board, { lost })
                def:Update(board.bot, ctx)
                expect(finishThrow(ctx).reason).to.equal("no grenade")
                expect(#calls).to.equal(1)
                expect(calls[1].slot).to.equal("lethal")
                expect(calls[1].item).to.equal(lethal[calls[1].index or 1].id)
                expect(lethal[1].count).to.equal(1)
                expect(lethal[2].count).to.equal(1)
            end
        },
        {
            name = "Optional Heal Stim keeps the survival rank and spends the exact entry in either order",
            skip = stimsAbsent,
            func = function()
                local tactical = { entry("stim_heal", 1), entry("flash", 1) }
                local board, calls = setup(stub, { tactical = tactical }, 50)
                local def = behavior("use_stim")
                local brain = assert(PW.BotBrain)
                for index = 1, 2 do
                    tactical[index], tactical[3 - index] = entry("stim_heal", 1), entry("flash", 1)
                    assert(PW.BotTactics).Refresh(board.bot, board)
                    expect(def:Rank(board.bot, context(board, {}))).to.equal("survival")
                    local run = brain.NewState()
                    brain.Think(run, environment(board, def), now)
                    expect(#calls).to.equal(index)
                    expect(calls[index].slot).to.equal("tactical")
                    expect(calls[index].index or 1).to.equal(index)
                    expect(calls[index].item).to.equal("stim_heal")
                    expect(tactical[index].count).to.equal(0)
                    expect(tactical[3 - index].count).to.equal(1)
                    expect(run.cooldowns.use_stim).to.equal(now + 6)
                end
            end
        },
        {
            name = "Optional Heal Stim at index two keeps the health, sight and charge gates",
            skip = stimsAbsent,
            func = function()
                local tactical = { entry("flash", 1), entry("stim_heal", 1) }
                local board, calls = setup(stub, { tactical = tactical }, 50)
                local def = behavior("use_stim")
                local visible = table.Copy(lost)
                visible.visible = true
                expect(def:Rank(board.bot, context(board, { visible }))).to.beFalse()
                local facts = assert(board.tactics)
                facts.health = 51
                expect(def:Rank(board.bot, context(board, {}))).to.beFalse()
                tactical[2].count = 0
                assert(PW.BotTactics).Refresh(board.bot, board)
                expect(def:Rank(board.bot, context(board, {}))).to.beFalse()
                expect(#calls).to.equal(0)
            end
        },
        {
            name = "Optional Heal Stim never falls back to Speed, Armor or Flash on missing or stale facts",
            skip = stimsAbsent,
            func = function()
                local tactical = { entry("flash", 1), entry("stim_heal", 1) }
                local board, calls = setup(stub, { tactical = tactical }, 50)
                local def = behavior("use_stim")
                for _, id in ipairs({ "stim_speed", "stim_armor", "flash" }) do
                    tactical[2] = entry("stim_heal", 1)
                    assert(PW.BotTactics).Refresh(board.bot, board)
                    local ctx = context(board, {})
                    expect(def:Rank(board.bot, ctx)).to.equal("survival")
                    tactical[2] = entry(id, 2)
                    expect(assert(def:Update(board.bot, ctx)).reason).to.equal("no stim")
                    expect(tactical[2].count).to.equal(2)
                    assert(PW.BotTactics).Refresh(board.bot, board)
                    expect(def:Rank(board.bot, context(board, {}))).to.beFalse()
                end
                expect(#calls).to.equal(0)
                expect(tactical[1].count).to.equal(1)
            end
        }
    }
}
