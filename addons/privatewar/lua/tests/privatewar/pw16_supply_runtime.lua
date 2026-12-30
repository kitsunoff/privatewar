-- Applied equipment, indexed input, independent Restock and the once-per-life Stockpile increment.

---@class PW.SupplyRedHandle
---@field Issue fun(self: PW.SupplyRedHandle, ref: any, evidence: any): any
---@field TryRestore fun(self: PW.SupplyRedHandle, ref: any, token: any): integer, string?
---@field Retire fun(self: PW.SupplyRedHandle)

---@class PW.SupplyRedAPI
---@field SwitchDelay number
---@field Item fun(ply: Player, slot: string, index?: number): string?
---@field Count fun(ply: Player, slot: string, index?: number): integer
---@field Capacity fun(ply: Player, slot: string, index?: number): integer
---@field Deadline fun(ply: Player, slot: string, index?: number): number?
---@field Use fun(ply: Player, slot: string, opts?: PW.EquipmentUse, index?: number): boolean
---@field Position fun(ply: Player, bind: integer): string?, integer?
---@field _PositionAction fun(ply: Player, bind: integer): string?, string?
---@field _Generation fun(ply: Player): integer?
---@field _Equip fun(ply: Player)
---@field _Clear fun(ply: Player)
---@field _GiveWeapons fun(ply: Player)
---@field _Lookup fun(id: string): PW.EquipmentItem?
---@field _AmmoOf fun(class: string): string?
---@field _Release fun(ply: Player, wep: Weapon, opts?: PW.EquipmentUse): boolean
---@field _NewStore fun(opts: PW.EquipmentStoreOptions): PW.EquipmentStore
---@field Revoke fun(ply: Player)
---@field EntryRef fun(ply: Player, slot: string, index?: number): any
---@field RegisterRefillSource fun(inst: PW.Instance, policy: table): PW.SupplyRedHandle?

---@class PW.SupplyTimerFixture
---@field due number
---@field delay number?
---@field reps integer
---@field fn function

---@class PW.SupplyRuntimeFixture
---@field previous PW.EquipmentStore?
---@field human Player
---@field bot Player
---@field loadout PW.Loadout
---@field alive boolean?
---@field now number
---@field phase string
---@field onUse (fun(ply: Player, id: string): boolean?)?
---@field items table<string, PW.EquipmentItem>
---@field uses any[][]
---@field removed any[][]
---@field publications any[][]
---@field perks PW.Instance[]
---@field timers table<string, PW.SupplyTimerFixture>
---@field sequence integer

---@return PW.SupplyRedAPI
local function equipment()
    return assert(PW.Equipment) --[[@as PW.SupplyRedAPI]]
end

---@return table<string, any>
local function equipmentModule()
    return assert(PW.Registries.modules.Get("equipment")) --[[@as table<string, any>]]
end

---@param bot boolean
---@return Player
local function actor(bot)
    return {
        IsValid = function() return true end, Alive = function() return true end,
        IsPlayer = function() return true end, IsBot = function() return bot end,
        GetObserverMode = function() return OBS_MODE_NONE end,
        GetNW2Bool = function(_, _, default) return default end
    } --[[@as Player]]
end

---@param state PW.SupplyRuntimeFixture
---@param id string
---@param category string
---@param count integer
---@return PW.EquipmentItem
local function item(state, id, category, count)
    return {
        ClassName = id, Name = id, Category = category, Count = count, Refillable = true,
        OnUse = function(self, ply, opts)
            state.uses[#state.uses + 1] = { id, ply, self, opts }
            if state.onUse ~= nil then return state.onUse(ply, id) end
        end,
        OnUnequip = function(_, ply) state.removed[#state.removed + 1] = { id, ply } end
    } --[[@as PW.EquipmentItem]]
end

---@param state PW.SupplyRuntimeFixture
---@param stub fun(tbl: table, key: string): GLuaTest_Stub
---@param loadout PW.Loadout?
local function install(state, stub, loadout)
    local lib = equipment()
    state.human, state.bot = actor(false), actor(true)
    state.now, state.phase = 100, "LIVE"
    state.loadout = loadout or { lethal = "pwt_lethal_a", tactical = "pwt_tactical_a" }
    state.uses, state.removed, state.publications, state.perks = {}, {}, {}, {}
    state.items = {
        pwt_lethal_a = item(state, "pwt_lethal_a", "lethal", 1),
        pwt_lethal_b = item(state, "pwt_lethal_b", "lethal", 1),
        pwt_tactical_a = item(state, "pwt_tactical_a", "tactical", 1),
        pwt_tactical_b = item(state, "pwt_tactical_b", "tactical", 2)
    }
    PW._Equipment = lib._NewStore({
        lookup = function(id) return state.items[id] or lib._Lookup(id) end,
        resolve = function() return state.loadout end,
        publish = function(ply, slot, id, count)
            state.publications[#state.publications + 1] = { ply, slot, id, count }
        end,
        clock = function() return state.now end, phase = function() return state.phase end,
        alive = function() return state.alive ~= false end
    })
    state.timers, state.sequence = {}, 0
    stub(_G, "CurTime").with(function() return state.now end)
    stub(timer, "Create").with(function(id, delay, reps, fn)
        state.timers[id] = { due = state.now + delay, delay = delay, reps = reps, fn = fn }
    end)
    stub(timer, "Remove").with(function(id) state.timers[id] = nil end)
    stub(timer, "Exists").with(function(id) return state.timers[id] ~= nil end)
    stub(timer, "Simple").with(function(delay, fn)
        state.sequence = state.sequence + 1
        state.timers["simple_" .. state.sequence] = { due = state.now + delay, reps = 1, fn = fn }
    end)
end

---@param state PW.SupplyRuntimeFixture
---@param now number
local function advance(state, now)
    state.now = now
    local ids = table.GetKeys(state.timers) --[[@as string[] ]]
    for _, id in ipairs(ids) do
        local job = state.timers[id]
        if job == nil or job.due > now then continue end
        if job.reps == 1 then
            state.timers[id] = nil
        else
            job.due = now + assert(job.delay)
            if job.reps > 1 then job.reps = job.reps - 1 end
        end
        job.fn()
    end
end

---@param state PW.SupplyRuntimeFixture
---@param ply Player
---@param id string
---@return PW.Instance
local function perk(state, ply, id)
    local def = assert(PW.Registries.perks.Get(id), id .. " is not registered")
    local instance = PW.Instance(def, ply)
    state.perks[#state.perks + 1] = instance
    return instance
end

---@param ply Player
local function grant(ply)
    equipment()._Equip(ply)
    equipment()._GiveWeapons(ply)
end

---@param slot string
---@param a string
---@param b string
---@return PW.Loadout
local function doubled(slot, a, b)
    return { [slot] = { a, b }, wildcard = "double_" .. slot }
end

---@param state PW.SupplyRuntimeFixture
---@param ply Player
---@param loadout PW.Loadout
local function applied(state, ply, loadout)
    local owner = equipmentModule()
    owner:PW_LoadoutGiven(ply, loadout)
    advance(state, state.now)
end

return {
    groupName = "PW16 supply applied equipment and Restock",
    beforeEach = function(state)
        ---@cast state PW.SupplyRuntimeFixture
        state.previous = PW._Equipment
        state.alive, state.onUse = nil, nil
    end,
    afterEach = function(state)
        ---@cast state PW.SupplyRuntimeFixture
        for _, inst in ipairs(state.perks or {}) do inst:Remove() end
        if state.human ~= nil then equipment()._Clear(state.human) end
        if state.bot ~= nil then equipment()._Clear(state.bot) end
        hook.Remove("PW_CanUseLoadoutKind", "PW16_SupplyRole")
        hook.Remove("PW_EquipmentRevoked", "PW16_SupplyRevoked")
        PW._Equipment = state.previous
    end,
    cases = {
        {
            name = "Dual applied tactical entries have independent indexed counts, instances and cooldowns",
            func = function(state)
                ---@cast state PW.SupplyRuntimeFixture
                install(state, stub, doubled("tactical", "pwt_tactical_a", "pwt_tactical_b"))
                local lib, bot = equipment(), state.bot
                grant(bot)
                expect(lib.Item(bot, "tactical")).to.equal("pwt_tactical_a")
                expect(lib.Item(bot, "tactical", 2)).to.equal("pwt_tactical_b")
                expect(lib.Item(bot, "lethal")).to.beNil()
                expect(lib.Count(bot, "tactical", 2)).to.equal(2)
                local opts = { cooked = 0 }
                expect(lib.Use(bot, "tactical", opts, 2)).to.beTrue()
                expect(lib.Use(bot, "tactical", nil, 2)).to.beFalse()
                expect(lib.Use(bot, "tactical")).to.beTrue()
                expect(lib.Use(bot, "tactical")).to.beFalse()
                expect({ lib.Count(bot, "tactical"), lib.Count(bot, "tactical", 2) }).to.deepEqual({ 0, 1 })
                expect(#state.uses).to.equal(2)
                expect(state.uses[1][1]).to.equal("pwt_tactical_b")
                expect(state.uses[1][4]).to.equal(opts)
                expect(state.uses[1][3]).toNot.equal(state.uses[2][3])
                for _, index in ipairs({ 0, 3, 1.5, math.huge, 0 / 0 }) do
                    expect(lib.Item(bot, "tactical", index)).to.beNil()
                    expect(lib.Count(bot, "tactical", index)).to.equal(0)
                    expect(lib.Use(bot, "tactical", nil, index)).to.beFalse()
                end
            end
        },
        {
            name = "Physical position projection: ordinary, double lethal and double tactical without fallback",
            func = function(state)
                ---@cast state PW.SupplyRuntimeFixture
                install(state, stub)
                local lib, ply = equipment(), state.human
                grant(ply)
                expect({ lib.Position(ply, 1) }).to.deepEqual({ "lethal", 1 })
                expect({ lib.Position(ply, 2) }).to.deepEqual({ "tactical", 1 })
                applied(state, ply, doubled("lethal", "pwt_lethal_a", "pwt_lethal_b"))
                expect({ lib.Position(ply, 1) }).to.deepEqual({ "lethal", 1 })
                expect({ lib.Position(ply, 2) }).to.deepEqual({ "lethal", 2 })
                applied(state, ply, doubled("tactical", "pwt_tactical_a", "pwt_tactical_b"))
                expect({ lib.Position(ply, 1) }).to.deepEqual({ "tactical", 1 })
                expect({ lib.Position(ply, 2) }).to.deepEqual({ "tactical", 2 })
                expect(lib.Position(ply, 3)).to.beNil()
                expect(lib.Use(ply, "tactical")).to.beTrue()
                expect(lib._PositionAction(ply, 1)).to.beNil()
                local action = lib._PositionAction(ply, 2)
                expect(action).to.equal("use")
                expect(lib.Count(ply, "tactical", 2)).to.equal(2)
            end
        },
        {
            name = "Trusted equipment issue refuses extra, duplicate and wrong-category positions",
            func = function(state)
                ---@cast state PW.SupplyRuntimeFixture
                install(state, stub)
                local lib, ply = equipment(), state.human
                grant(ply)
                applied(state, ply, { wildcard = "double_tactical", lethal = "pwt_lethal_a",
                    tactical = { "pwt_tactical_a", "pwt_tactical_b", "flash" } })
                expect(lib.Item(ply, "lethal")).to.beNil()
                expect(lib.Item(ply, "tactical", 3)).to.beNil()
                applied(state, ply, doubled("tactical", "pwt_tactical_a", "pwt_tactical_a"))
                expect(lib.Item(ply, "tactical", 2)).to.beNil()
                applied(state, ply, doubled("tactical", "pwt_tactical_a", "pwt_lethal_b"))
                expect(lib.Item(ply, "tactical", 2)).to.beNil()
            end
        },
        {
            name = "Applied payload replaces resolved class; queued class and same-kit issue never refund a spend",
            func = function(state)
                ---@cast state PW.SupplyRuntimeFixture
                install(state, stub)
                local lib, ply = equipment(), state.human
                grant(ply)
                expect(lib.Use(ply, "lethal")).to.beTrue()
                state.loadout = { lethal = "pwt_lethal_b" }
                applied(state, ply, { lethal = "pwt_lethal_a", tactical = "pwt_tactical_a" })
                expect(lib.Item(ply, "lethal")).to.equal("pwt_lethal_a")
                expect(lib.Count(ply, "lethal")).to.equal(0)
                expect(#state.removed).to.equal(0)
                applied(state, ply, { lethal = "pwt_lethal_b" })
                expect(lib.Item(ply, "lethal")).to.equal("pwt_lethal_b")
                expect(lib.Count(ply, "lethal")).to.equal(1)
                expect(#state.removed).to.equal(2)
                ---@type table<string, Player>
                local ended = {}
                for _, removed in ipairs(state.removed) do ended[removed[1]] = removed[2] end
                expect(ended).to.deepEqual({ pwt_lethal_a = ply, pwt_tactical_a = ply })
            end
        },
        {
            name = "Restock: exact independent 30-second deadlines in one category, never postponed by another spend",
            func = function(state)
                ---@cast state PW.SupplyRuntimeFixture
                local draft = doubled("tactical", "pwt_tactical_a", "pwt_tactical_b")
                draft.perk1 = { "restock", "stockpile" }
                draft.wildcard = { "double_tactical", "perk_greed" }
                install(state, stub, draft)
                local lib, ply = equipment(), state.human
                perk(state, ply, "restock")
                perk(state, ply, "restock")
                perk(state, ply, "stockpile")
                grant(ply)
                expect({ lib.Capacity(ply, "tactical"), lib.Capacity(ply, "tactical", 2) }).to.deepEqual({ 2, 3 })
                expect(lib.Use(ply, "tactical")).to.beTrue()
                advance(state, 105)
                expect(lib.Use(ply, "tactical", nil, 2)).to.beTrue()
                advance(state, 110)
                expect(lib.Use(ply, "tactical")).to.beTrue()
                expect({ lib.Deadline(ply, "tactical"), lib.Deadline(ply, "tactical", 2) }).to.deepEqual({ 130, 135 })
                expect(table.Count(state.timers) <= 2).to.beTrue()
                advance(state, 129.999)
                expect({ lib.Count(ply, "tactical"), lib.Count(ply, "tactical", 2) }).to.deepEqual({ 0, 2 })
                advance(state, 130)
                expect({ lib.Count(ply, "tactical"), lib.Count(ply, "tactical", 2) }).to.deepEqual({ 1, 2 })
                expect(lib.Deadline(ply, "tactical")).to.equal(160)
                advance(state, 135)
                expect(lib.Count(ply, "tactical", 2)).to.equal(3)
                expect(lib.Deadline(ply, "tactical", 2)).to.beNil()
                advance(state, 160)
                expect(lib.Count(ply, "tactical")).to.equal(2)
                expect(lib.Deadline(ply, "tactical")).to.beNil()
                expect(next(state.timers)).to.beNil()
                expect(#state.uses).to.equal(3)
            end
        },
        {
            name = "Simultaneous spends refill both entries and another owner without banking or catch-up bursts",
            func = function(state)
                ---@cast state PW.SupplyRuntimeFixture
                install(state, stub, doubled("tactical", "pwt_tactical_a", "pwt_tactical_b"))
                local lib, ply, bot = equipment(), state.human, state.bot
                for _, owner in ipairs({ ply, bot }) do
                    perk(state, owner, "restock")
                    grant(owner)
                    expect(lib.Use(owner, "tactical")).to.beTrue()
                    expect(lib.Use(owner, "tactical", nil, 2)).to.beTrue()
                end
                advance(state, 101)
                expect(lib.Use(ply, "tactical", nil, 2)).to.beTrue()
                advance(state, 220)
                expect({ lib.Count(ply, "tactical"), lib.Count(ply, "tactical", 2) }).to.deepEqual({ 1, 1 })
                expect({ lib.Count(bot, "tactical"), lib.Count(bot, "tactical", 2) }).to.deepEqual({ 1, 2 })
                expect(lib.Deadline(ply, "tactical", 2)).to.equal(250)
                expect(lib.Deadline(bot, "tactical", 2)).to.beNil()
                advance(state, 250)
                expect(lib.Count(ply, "tactical", 2)).to.equal(2)
                expect(next(state.timers)).to.beNil()
            end
        },
        {
            name = "Refused, throwing-error and replaced-in-OnUse entries have no committed spend or Restock deadline",
            func = function(state)
                ---@cast state PW.SupplyRuntimeFixture
                install(state, stub)
                local lib, ply = equipment(), state.human
                perk(state, ply, "restock")
                grant(ply)
                local published = #state.publications
                rawset(state, "onUse", function() return false end)
                expect(lib.Use(ply, "tactical")).to.beFalse()
                expect(lib.Count(ply, "tactical")).to.equal(1)
                expect(#state.publications).to.equal(published)
                expect(lib.Deadline(ply, "tactical")).to.beNil()
                rawset(state, "onUse", function() error("equipment fixture failure") end)
                expect(lib.Use(ply, "tactical")).to.beFalse()
                expect(lib.Deadline(ply, "tactical")).to.beNil()
                rawset(state, "onUse", function() lib._Clear(ply) end)
                expect(lib.Use(ply, "lethal")).to.beFalse()
                expect(lib.Item(ply, "lethal")).to.beNil()
                expect(lib.Deadline(ply, "lethal")).to.beNil()
                expect(next(state.timers)).to.beNil()
            end
        },
        {
            name = "A reentrant use cannot spend or replay the same instance twice",
            func = function(state)
                ---@cast state PW.SupplyRuntimeFixture
                install(state, stub, { tactical = "pwt_tactical_b" })
                local lib, ply = equipment(), state.human
                grant(ply)
                ---@type boolean?
                local nested
                state.onUse = function()
                    if #state.uses == 1 then nested = lib.Use(ply, "tactical") end
                end
                expect(lib.Use(ply, "tactical")).to.beTrue()
                expect(nested).to.beFalse()
                expect(#state.uses).to.equal(1)
                expect(lib.Count(ply, "tactical")).to.equal(1)
            end
        },
        {
            name = "Deferred first grant composes capacity without undoing an earlier successful weapon-less spend",
            func = function(state)
                ---@cast state PW.SupplyRuntimeFixture
                install(state, stub, { tactical = "pwt_tactical_a" })
                local lib, ply = equipment(), state.human
                lib._Equip(ply)
                expect(lib.Use(ply, "tactical")).to.beTrue()
                expect(lib.Count(ply, "tactical")).to.equal(0)
                perk(state, ply, "stockpile")
                lib._GiveWeapons(ply)
                expect(lib.Capacity(ply, "tactical")).to.equal(2)
                expect(lib.Count(ply, "tactical")).to.equal(1)
                lib._GiveWeapons(ply)
                expect(lib.Count(ply, "tactical")).to.equal(1)
            end
        },
        {
            name = "Earned Stockpile updates spent and full entries once and preserves the Restock deadline",
            func = function(state)
                ---@cast state PW.SupplyRuntimeFixture
                install(state, stub, doubled("tactical", "pwt_tactical_a", "pwt_tactical_b"))
                local lib, ply = equipment(), state.human
                perk(state, ply, "restock")
                grant(ply)
                expect(lib.Use(ply, "tactical")).to.beTrue()
                advance(state, 108)
                local stockpile = assert(PW.Registries.perks.Get("stockpile"))
                local onEquip = assert(stockpile.OnEquip)
                -- PW.Call requires a real function; keep GLuaTest's stub only to restore the original.
                stub(stockpile, "OnEquip")
                rawset(stockpile, "OnEquip", function(inst, owner)
                    rawset(inst, "PerkSource", "specialist")
                    return onEquip(inst, owner)
                end)
                local earned = perk(state, ply, "stockpile")
                local active = assert(PW.Perks) --[[@as table<string, any>]]
                stub(active, "IsEarned")
                rawset(active, "IsEarned", function(owner, inst) return owner == ply and inst == earned end)
                local owner = equipmentModule()
                owner:PW_SpecialistPerkEarned(ply, "stockpile", earned)
                expect({ lib.Count(ply, "tactical"), lib.Capacity(ply, "tactical") }).to.deepEqual({ 1, 2 })
                expect({ lib.Count(ply, "tactical", 2), lib.Capacity(ply, "tactical", 2) }).to.deepEqual({ 3, 3 })
                expect(lib.Deadline(ply, "tactical")).to.equal(130)
                owner:PW_SpecialistPerkEarned(ply, "stockpile", earned)
                lib._GiveWeapons(ply)
                expect({ lib.Count(ply, "tactical"), lib.Capacity(ply, "tactical") }).to.deepEqual({ 1, 2 })
                advance(state, 130)
                expect(lib.Count(ply, "tactical")).to.equal(2)
                expect(#state.uses).to.equal(1)
            end
        },
        {
            name = "Restock starts on late acquisition, retires with its perk, and leaves committed charges alone",
            func = function(state)
                ---@cast state PW.SupplyRuntimeFixture
                install(state, stub)
                local lib, ply = equipment(), state.human
                grant(ply)
                expect(lib.Use(ply, "tactical")).to.beTrue()
                advance(state, 110)
                local first = perk(state, ply, "restock")
                expect(lib.Deadline(ply, "tactical")).to.equal(140)
                advance(state, 139)
                expect(lib.Count(ply, "tactical")).to.equal(0)
                advance(state, 140)
                expect(lib.Count(ply, "tactical")).to.equal(1)
                expect(lib.Use(ply, "lethal")).to.beTrue()
                first:Remove()
                expect(lib.Deadline(ply, "lethal")).to.beNil()
                advance(state, 170)
                expect(lib.Count(ply, "lethal")).to.equal(0)
                expect(lib.Count(ply, "tactical")).to.equal(1)
            end
        },
        {
            name = "Role denial, round end and replacement cannot inherit a prior entry timer",
            func = function(state)
                ---@cast state PW.SupplyRuntimeFixture
                install(state, stub)
                local lib, ply = equipment(), state.human
                perk(state, ply, "restock")
                grant(ply)
                expect(lib.Use(ply, "tactical")).to.beTrue()
                applied(state, ply, { tactical = "pwt_tactical_b" })
                expect(lib.Deadline(ply, "tactical")).to.beNil()
                expect(lib.Use(ply, "tactical")).to.beTrue()
                hook.Add("PW_CanUseLoadoutKind", "PW16_SupplyRole", function(owner, kind)
                    if owner == ply and kind == "equipment" then return false end
                end)
                advance(state, 130)
                expect(lib.Count(ply, "tactical")).to.equal(1)
                expect(lib.Deadline(ply, "tactical")).to.beNil()
                hook.Remove("PW_CanUseLoadoutKind", "PW16_SupplyRole")
                expect(lib.Use(ply, "tactical")).to.beTrue()
                local owner = equipmentModule()
                owner:PW_RoundEnd()
                expect(lib.Deadline(ply, "tactical")).to.beNil()
                advance(state, 160)
                expect(lib.Count(ply, "tactical")).to.equal(0)
            end
        },
        {
            name = "Full revoke notifies for an already dead empty owner, but ordinary death does not",
            func = function(state)
                ---@cast state PW.SupplyRuntimeFixture
                install(state, stub)
                local lib, ply = equipment(), state.human
                grant(ply)
                local notified = 0
                hook.Add("PW_EquipmentRevoked", "PW16_SupplyRevoked", function(owner)
                    if owner ~= ply then return end
                    expect(lib.Item(owner, "tactical")).to.beNil()
                    notified = notified + 1
                end)
                state.alive = false
                local module = equipmentModule()
                local listeners = hook.GetTable().PostPlayerDeath --[[@as table<any, function>]]
                assert(listeners[module])(module, ply)
                expect(notified).to.equal(0)
                lib.Revoke(ply)
                expect(notified).to.equal(1)
            end
        }
    }
}
