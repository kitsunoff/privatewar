-- Native SWEP/ammo ownership and the exact-length, generation-bound equipment receiver.

local fragClass, flashClass = "weapon_pw_frag", "weapon_pw_flash"
local useName, legacyName = "pw_equipment_use_v2", "pw_equipment_use"

---@class PW.SupplyNativeFixture
---@field previousEquipment PW.EquipmentStore?
---@field previousNet PW.NetStore
---@field previousMode table?
---@field previousAbort string?
---@field bot Player?
---@field perk PW.Instance?
---@field now number
---@field uses any[][]

---@class PW.SupplyCookSWEP : Weapon
---@field PWCooks fun(self: PW.SupplyCookSWEP): boolean

---@type { bot: Player? }
local pool = {}

---@return PW.SupplyRedAPI
local function equipment()
    return assert(PW.Equipment) --[[@as PW.SupplyRedAPI]]
end

---@return Player
local function botOf()
    local bot = pool.bot
    if bot ~= nil and IsValid(bot) then return bot end
    bot = player.CreateNextBot("PW16 supply test")
    assert(IsValid(bot) and bot:IsBot(), "supply smoke requires a native bot slot")
    pool.bot = bot
    return bot
end

---@param state PW.SupplyNativeFixture
---@param stub fun(tbl: table, key: string): GLuaTest_Stub
---@param loadout PW.Loadout
local function install(state, stub, loadout)
    local lib, bot = equipment(), botOf()
    state.bot, state.now, state.uses = bot, 100, {}
    stub(assert(PW.Match), "GetPhase").returns("LIVE")
    PW.ActiveMode = assert(PW.Modes.Get("ffa"))
    PW._Match.abortReason = nil
    assert(assert(assert(PW.MatchRules).Spawn)(bot), "supply fixture needs a successful playable spawn")
    assert(bot:Alive() and bot:GetObserverMode() == OBS_MODE_NONE, "supply fixture did not spawn a combatant")
    lib.Revoke(bot)
    local original = lib._Lookup
    ---@type table<string, table<string, any>>
    local fixture = {
        pwt_cooking_tactical = { ClassName = "pwt_cooking_tactical", Name = "Cook fixture", Category = "tactical",
            Weapon = fragClass, Count = 1, Cook = true, Refillable = true },
        pwt_alias_class = { ClassName = "pwt_alias_class", Name = "Alias class", Category = "tactical",
            Weapon = flashClass, Count = 1 },
        pwt_position_stim = { ClassName = "pwt_position_stim", Name = "Stim fixture", Category = "tactical",
            Count = 2, Refillable = true }
    }
    for id, item in pairs(fixture) do
        item.OnUse = function(_, owner, opts) state.uses[#state.uses + 1] = { id, owner, opts } end
    end
    stub(lib, "_Lookup").with(function(id) return fixture[id] or original(id) end)
    PW._Equipment = lib._NewStore({
        resolve = function() return loadout end, phase = function() return "LIVE" end,
        clock = function() return state.now end
    })
    lib._Equip(bot)
    lib._GiveWeapons(bot)
end

---@param bot Player
---@param loadout PW.Loadout
local function apply(bot, loadout)
    local owner = assert(PW.Registries.modules.Get("equipment")) --[[@as table<string, any>]]
    owner:PW_LoadoutGiven(bot, loadout)
end

return {
    groupName = "PW16 supply native grenade ownership and wire",
    beforeEach = function(state)
        ---@cast state PW.SupplyNativeFixture
        state.previousEquipment, state.previousNet = PW._Equipment, PW._Net
        state.previousMode, state.previousAbort = PW.ActiveMode, PW._Match.abortReason
        state.bot, state.perk = nil, nil
    end,
    afterEach = function(state)
        ---@cast state PW.SupplyNativeFixture
        if state.perk ~= nil then state.perk:Remove() end
        local bot = state.bot
        if bot ~= nil and IsValid(bot) then
            assert(assert(PW.Perks).Revoke)(bot)
            equipment().Revoke(bot)
        end
        PW._Equipment, PW._Net = state.previousEquipment, state.previousNet
        PW.ActiveMode, PW._Match.abortReason = state.previousMode, state.previousAbort
    end,
    afterAll = function()
        local bot = pool.bot
        if bot ~= nil and IsValid(bot) then bot:Kick("PW16 supply smoke complete") end
    end,
    cases = {
        {
            name = "Native SWEP classes mirror distinct charges; release, cook and bot use target exact entries",
            func = function(state)
                ---@cast state PW.SupplyNativeFixture
                install(state, stub, { wildcard = "double_tactical", tactical = { "flash", "pwt_cooking_tactical" } })
                local lib, bot = equipment(), state.bot --[[@as Player]]
                local flash, frag = bot:GetWeapon(flashClass), bot:GetWeapon(fragClass)
                expect(IsValid(flash) and IsValid(frag)).to.beTrue()
                expect({ bot:GetAmmoCount("pw_flash"), bot:GetAmmoCount("pw_frag") }).to.deepEqual({ 1, 1 })
                local cook = (frag --[[@as PW.SupplyCookSWEP]]):PWCooks()
                expect(cook).to.beTrue()
                local action, selected = lib._PositionAction(bot, 2)
                expect({ action, selected }).to.deepEqual({ "select", fragClass })
                expect(#state.uses).to.equal(0)
                expect(bot:GetAmmoCount("pw_frag")).to.equal(1)
                ---@type function?
                local returnAfter
                stub(_G.timer, "Simple").with(function(delay, fn)
                    if delay == lib.SwitchDelay then returnAfter = fn end
                end)
                stub(_G.timer, "Create").with(function() end)
                stub(assert(PW.Throwables), "Throw").with(function() return game.GetWorld() end)
                bot:SelectWeapon(fragClass)
                expect(lib._Release(bot, frag, { cooked = 1 })).to.beTrue()
                expect(state.uses[1][1]).to.equal("pwt_cooking_tactical")
                expect(state.uses[1][3].weapon).to.equal(frag)
                expect(state.uses[1][3].cooked).to.equal(1)
                expect({ lib.Count(bot, "tactical"), lib.Count(bot, "tactical", 2) }).to.deepEqual({ 1, 0 })
                expect({ bot:GetAmmoCount("pw_flash"), bot:GetAmmoCount("pw_frag") }).to.deepEqual({ 1, 0 })
                expect(isfunction(returnAfter)).to.beTrue()
                expect(lib.Use(bot, "tactical", nil, 1)).to.beTrue()
                expect(bot:GetAmmoCount("pw_flash")).to.equal(0)
                expect(lib.Use(bot, "tactical", nil, 2)).to.beFalse()
            end
        },
        {
            name = "Trusted dual grenade grant refuses distinct item IDs with one SWEP or aliased ammo",
            func = function(state)
                ---@cast state PW.SupplyNativeFixture
                install(state, stub, { wildcard = "double_tactical", tactical = { "flash", "pwt_alias_class" } })
                local lib, bot = equipment(), state.bot --[[@as Player]]
                expect(lib.Item(bot, "tactical", 2)).to.beNil()
                expect(bot:GetAmmoCount("pw_flash")).to.equal(1)
                local original = lib._AmmoOf
                stub(lib, "_AmmoOf").with(function(class)
                    return class == fragClass and "pw_flash" or original(class)
                end)
                ---@type function?
                local give
                stub(_G.timer, "Simple").with(function(_, callback) give = callback end)
                apply(bot, { wildcard = "double_tactical", tactical = { "flash", "pwt_cooking_tactical" } })
                if give ~= nil then give() end
                expect(lib.Item(bot, "tactical", 2)).to.beNil()
                expect(bot:HasWeapon(fragClass)).to.beFalse()
                expect(bot:GetAmmoCount("pw_flash")).to.equal(1)
            end
        },
        {
            name = "Ordinary reserve excludes grenades; Restock mirrors ammo without selecting or throwing",
            func = function(state)
                ---@cast state PW.SupplyNativeFixture
                install(state, stub, { lethal = "frag" })
                local lib, bot = equipment(), state.bot --[[@as Player]]
                local frag = bot:GetWeapon(fragClass)
                expect(IsValid(frag)).to.beTrue()
                ---@type function?
                local wake
                local throws = 0
                stub(_G.timer, "Create").with(function(_, delay, _, fn) if delay >= 29 then wake = fn end end)
                stub(_G.timer, "Simple").with(function(delay, fn) if delay >= 29 then wake = fn end end)
                stub(assert(PW.Throwables), "Throw").with(function() throws = throws + 1 return game.GetWorld() end)
                state.perk = PW.Instance(assert(PW.Registries.perks.Get("restock"), "Restock is not registered"), bot)
                bot:SelectWeapon(fragClass)
                expect(lib._Release(bot, frag)).to.beTrue()
                expect(bot:GetAmmoCount("pw_frag")).to.equal(0)
                local reserve = assert(PW.WeaponAmmo).Resupply(bot, { frag })
                expect(next(reserve)).to.beNil()
                expect(bot:GetAmmoCount("pw_frag")).to.equal(0)
                expect(lib.Deadline(bot, "lethal")).to.equal(130)
                local held = bot:GetActiveWeapon()
                state.now = 130
                assert(wake, "missing Restock wake-up")()
                expect(lib.Count(bot, "lethal")).to.equal(1)
                expect(bot:GetAmmoCount("pw_frag")).to.equal(1)
                expect(bot:GetActiveWeapon()).to.equal(held)
                expect(throws).to.equal(1)
            end
        },
        {
            name = "Versioned receiver rejects malformed, legacy, stale and grenade requests before any spend",
            func = function(state)
                ---@cast state PW.SupplyNativeFixture
                install(state, stub, { wildcard = "double_tactical", tactical = { "flash", "pwt_position_stim" } })
                local lib, bot = equipment(), state.bot --[[@as Player]]
                local netLib = assert(PW.Net)
                local snapshot = assert(PW._Net)
                expect(net.Receivers[useName]).toNot.beNil()
                local def = assert(snapshot.defs[useName], "position receiver must register through PW.Net.Receive")
                PW._Net = netLib._NewStore({ clock = function() return state.now end,
                    phase = function() return "LIVE" end, log = function() end })
                PW._Net.defs[useName], PW._Net.defs[legacyName] = def, snapshot.defs[legacyName]
                local actual = assert(lib._Generation(bot))
                local position, token, reads = 1, actual, 0
                stub(net, "ReadUInt").with(function(bits)
                    reads = reads + 1
                    if bits == 1 then return position end
                    if bits == 32 then return token end
                    assert(bits == 2)
                    return 2
                end)
                for _, length in ipairs({ 32, 34 }) do netLib._Dispatch(useName, length, bot) end
                expect(reads).to.equal(0)
                netLib._Dispatch(legacyName, 2, bot)
                state.now, token = 101, actual == 1 and 2 or actual - 1
                netLib._Dispatch(useName, 33, bot)
                state.now, token, position = 102, actual, 0
                netLib._Dispatch(useName, 33, bot)
                expect(#state.uses).to.equal(0)
                expect({ lib.Count(bot, "tactical"), lib.Count(bot, "tactical", 2) }).to.deepEqual({ 1, 2 })
                ---@type function?
                local give
                stub(_G.timer, "Simple").with(function(_, callback) give = callback end)
                apply(bot, { wildcard = "double_tactical", tactical = { "pwt_position_stim", "flash" } })
                if give ~= nil then give() end
                local updated = assert(lib._Generation(bot))
                expect(updated).toNot.equal(actual)
                state.now = 103
                netLib._Dispatch(useName, 33, bot)
                expect(#state.uses).to.equal(0)
                state.now, token = 104, updated
                expect(netLib._Dispatch(useName, 33, bot)).to.beTrue()
                expect(#state.uses).to.equal(1)
                expect(state.uses[1][1]).to.equal("pwt_position_stim")
                expect(lib.Count(bot, "tactical")).to.equal(1)
            end
        },
        {
            name = "An armed owned remote allows empty selection but never a second primary spend",
            func = function(state)
                ---@cast state PW.SupplyNativeFixture
                install(state, stub, { lethal = "frag" })
                local lib, bot = equipment(), state.bot --[[@as Player]]
                local weapon = bot:GetWeapon(fragClass)
                expect(IsValid(weapon)).to.beTrue()
                local armed, throws = false, 0
                local remote = weapon --[[@as table<string, any>]]
                remote.PWCanSelectEmpty = function() return armed end
                stub(assert(PW.Throwables), "Throw").with(function() throws = throws + 1 return game.GetWorld() end)
                bot:SelectWeapon(fragClass)
                expect(lib._Release(bot, weapon)).to.beTrue()
                local empty = lib._PositionAction(bot, 1)
                expect(empty).to.beNil()
                armed = true
                expect({ lib._PositionAction(bot, 1) }).to.deepEqual({ "select", fragClass })
                expect(lib.Use(bot, "lethal")).to.beFalse()
                expect(lib._Release(bot, weapon)).to.beFalse()
                expect(lib.Count(bot, "lethal")).to.equal(0)
                expect(throws).to.equal(1)
            end
        }
    }
}
