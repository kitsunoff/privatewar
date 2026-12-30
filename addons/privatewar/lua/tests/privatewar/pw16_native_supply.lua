-- Core equipment accounting with mounted SWEPs and a real player; ARC9 firing itself is tested separately.
local frag, claymore = "arc9_go_nade_frag", "arc9_fas_claymore"

---@class PW.NativeSupplyTestAPI : PW.EquipmentLib
---@field IsNativeOwned fun(ply: Player, wep: Weapon): boolean
---@field CanUseNative fun(ply: Player, wep: Weapon, armed?: boolean): boolean
---@field RecordNativeUse fun(ply: Player, wep: Weapon): boolean

---@class PW.NativeSupplyTestState
---@field previousEquipment PW.EquipmentStore?
---@field previousMode table?
---@field previousAbort string?
---@field bot Player?
---@field probe Entity?
---@field perks PW.Instance[]
---@field now number
---@field uses integer

---@type Player?
local sharedBot

---@return Player
local function botOf()
    local current = sharedBot
    if current ~= nil and IsValid(current) then return current end
    local bot = player.CreateNextBot("PW native supply test")
    assert(IsValid(bot) and bot:IsBot(), "native supply tests need a player slot")
    sharedBot = bot
    return bot
end

---@param state PW.NativeSupplyTestState
---@param stub fun(tbl: table, key: string): GLuaTest_Stub
---@return PW.NativeSupplyTestAPI, Player, Weapon
local function prepareActor(state, stub)
    local lib = assert(PW.Equipment) --[[@as PW.NativeSupplyTestAPI]]
    local bot = botOf()
    state.bot, state.now, state.uses = bot, 100, 0
    stub(assert(PW.Match), "GetPhase").returns("LIVE")
    PW.ActiveMode = assert(PW.Modes.Get("ffa"))
    PW._Match.abortReason = nil
    assert(assert(assert(PW.MatchRules).Spawn)(bot), "native supply tests require a playable spawn")
    assert(bot:Alive() and bot:GetObserverMode() == OBS_MODE_NONE, "fixture is not a combatant")
    assert(lib.Revoke)(bot)
    local pistol = bot:GetWeapon("weapon_pistol")
    if not IsValid(pistol) then pistol = assert(bot:Give("weapon_pistol", true)) end
    assert(IsValid(pistol), "fixture needs an ordinary weapon to test quiet grants")
    bot:SelectWeapon(pistol:GetClass())
    return lib, bot, pistol
end

---@param state PW.NativeSupplyTestState
---@param stub fun(tbl: table, key: string): GLuaTest_Stub
---@param class string
---@param ammo string
---@return PW.NativeSupplyTestAPI, Player, Weapon
local function prepare(state, stub, class, ammo)
    local lib, bot, pistol = prepareActor(state, stub)
    local definition = {
        ClassName = class, Name = class, Category = "lethal", Weapon = class, Count = 1,
        Refillable = true, NativeAmmo = ammo,
        OnUse = function() state.uses = state.uses + 1 return true end
    } --[[@as PW.EquipmentItem]]
    local original = lib._Lookup
    stub(lib, "_Lookup").with(function(id) return id == class and definition or original(id) end)
    PW._Equipment = assert(lib._NewStore)({ resolve = function() return { lethal = class } end,
        phase = function() return "LIVE" end, clock = function() return state.now end })
    return lib, bot, pistol
end

---@param state PW.NativeSupplyTestState
---@param id string
local function equipPerk(state, id)
    local perk = PW.Instance(assert(PW.Registries.perks.Get(id)), assert(state.bot))
    state.perks[#state.perks + 1] = perk
end

---@param lib PW.EquipmentLib
---@param owner Player
local function grant(lib, owner)
    assert(lib._Equip)(owner)
    assert(lib._GiveWeapons)(owner)
end

---@param stub fun(tbl: table, key: string): GLuaTest_Stub
---@param lib PW.NativeSupplyTestAPI
---@param bot Player
---@param kit PW.Loadout
---@return fun(): string[]
local function kitIssuer(stub, lib, bot, kit)
    local loadout = PW.Loadout
    local originalLookup = loadout._RegistryLookup
    stub(loadout, "_RegistryLookup").with(function(kind, id)
        if kind == "equipment" and id == frag then return lib._Lookup(id) end
        return originalLookup(kind, id)
    end)
    local simple = timer.Simple
    ---@type function[]
    local queued = {}
    stub(_G.timer, "Simple").with(function(delay, callback)
        if delay ~= 0 then simple(delay, callback) return end
        queued[#queued + 1] = callback
    end)
    return function()
        local given = loadout.Give(bot, kit)
        local pending = queued
        queued = {}
        for _, callback in ipairs(pending) do callback() end
        return given
    end
end

return {
    groupName = "PW16 native equipment reserve ownership",
    beforeEach = function(state)
        ---@cast state PW.NativeSupplyTestState
        state.previousEquipment, state.previousMode = PW._Equipment, PW.ActiveMode
        state.previousAbort, state.bot, state.probe = PW._Match.abortReason, nil, nil
        state.perks = {}
    end,
    afterEach = function(state)
        ---@cast state PW.NativeSupplyTestState
        for _, perk in ipairs(state.perks) do perk:Remove() end
        local probe = state.probe
        if probe ~= nil and IsValid(probe) then probe:Remove() end
        local bot = state.bot
        if bot ~= nil and IsValid(bot) then
            assert(assert(PW.Perks).Revoke)(bot)
            assert(assert(PW.Equipment).Revoke)(bot)
            bot:StripWeapon("weapon_slam")
            bot:SetAmmo(0, "slam")
        end
        PW._Equipment, PW.ActiveMode, PW._Match.abortReason = state.previousEquipment, state.previousMode,
            state.previousAbort
    end,
    afterAll = function()
        local bot = sharedBot
        if bot ~= nil and IsValid(bot) then bot:Kick("PW native supply smoke complete") end
    end,
    cases = {
        {
            name = "Revoked Flash is non-solid immediately while a still owned ordinary weapon is unchanged",
            func = function(state)
                ---@cast state PW.NativeSupplyTestState
                local lib, bot, pistol = prepareActor(state, stub)
                PW._Equipment = assert(lib._NewStore)({ resolve = function() return { tactical = "flash" } end })
                grant(lib, bot)
                local flash = bot:GetWeapon("weapon_pw_flash")
                expect(IsValid(flash) and flash:GetOwner() == bot).to.beTrue()
                local pistolSolid = pistol:GetSolid()

                assert(lib.Revoke)(bot)
                expect(bot:HasWeapon("weapon_pw_flash")).to.beFalse()
                if IsValid(flash) then
                    expect(flash:IsMarkedForDeletion()).to.beTrue()
                    expect(IsValid(flash:GetOwner())).to.beFalse()
                    expect(flash:IsSolid()).to.beFalse()
                end
                expect(bot:GetWeapon("weapon_pistol")).to.equal(pistol)
                expect(pistol:GetOwner()).to.equal(bot)
                expect(pistol:GetSolid()).to.equal(pistolSolid)
            end
        },
        {
            name = "Authorized same-kit Give keeps one native charge out of two without spending or refunding it",
            skip = function() return weapons.GetStored(frag) == nil end,
            func = function(state)
                ---@cast state PW.NativeSupplyTestState
                local lib, bot = prepare(state, stub, frag, frag)
                local issue = kitIssuer(stub, lib, bot, { primary = "weapon_smg1", lethal = frag,
                    wildcard = "perk_greed", perk1 = { "stockpile", "restock" } })
                expect(#issue()).to.equal(1)
                local original = bot:GetWeapon(frag)
                expect(IsValid(original)).to.beTrue()
                expect({ lib.Count(bot, "lethal"), lib.Capacity(bot, "lethal") }).to.deepEqual({ 2, 2 })
                bot:SelectWeapon(frag)
                expect(lib.CanUseNative(bot, original)).to.beTrue()
                original:SetClip1(1)
                bot:SetAmmo(0, frag)
                expect(lib.RecordNativeUse(bot, original)).to.beTrue()
                expect(lib.Deadline(bot, "lethal")).to.equal(130)

                state.now = 109
                expect(#issue()).to.equal(1)
                local reissued = bot:GetWeapon(frag)
                expect(IsValid(reissued) and reissued ~= original).to.beTrue()
                expect(lib.IsNativeOwned(bot, reissued)).to.beTrue()
                expect(lib.IsNativeOwned(bot, original)).to.beFalse()
                expect({ lib._PositionAction(bot, 1) }).to.deepEqual({ "select", frag })
                local total = bot:GetAmmoCount(frag) + math.max(0, reissued:Clip1())
                expect({ lib.Count(bot, "lethal"), lib.Capacity(bot, "lethal"), total, state.uses })
                    .to.deepEqual({ 1, 2, 1, 0 })
                expect(lib.Deadline(bot, "lethal")).to.equal(130)
                expect(bot:GetActiveWeapon()).toNot.equal(reissued)

                bot:StripWeapon(frag)
                assert(lib._GiveWeapons)(bot)
                expect(bot:HasWeapon(frag)).to.beFalse()
                expect(lib.Count(bot, "lethal")).to.equal(1)

                expect(#issue()).to.equal(1)
                expect(bot:HasWeapon(frag)).to.beFalse()
                expect(lib.Count(bot, "lethal")).to.equal(1)
                expect(lib.Deadline(bot, "lethal")).to.equal(130)
            end
        },
        {
            name = "Authorized same-kit Give does not resurrect a spent and stripped native SWEP",
            skip = function() return weapons.GetStored(frag) == nil end,
            func = function(state)
                ---@cast state PW.NativeSupplyTestState
                local lib, bot = prepare(state, stub, frag, frag)
                local issue = kitIssuer(stub, lib, bot, { primary = "weapon_smg1", lethal = frag })
                expect(#issue()).to.equal(1)
                local original = bot:GetWeapon(frag)
                expect(IsValid(original)).to.beTrue()
                expect(lib.Count(bot, "lethal")).to.equal(1)
                bot:SelectWeapon(frag)
                expect(lib.CanUseNative(bot, original)).to.beTrue()
                original:SetClip1(0)
                bot:SetAmmo(0, frag)
                expect(lib.RecordNativeUse(bot, original)).to.beTrue()
                bot:StripWeapon(frag)
                assert(lib._GiveWeapons)(bot)
                expect(bot:HasWeapon(frag)).to.beFalse()

                expect(#issue()).to.equal(1)
                expect(bot:HasWeapon(frag)).to.beFalse()
                expect(lib.Count(bot, "lethal")).to.equal(0)
                expect(lib.Capacity(bot, "lethal")).to.equal(1)
                expect(bot:GetAmmoCount(frag)).to.equal(0)
                expect(lib._PositionAction(bot, 1)).to.beNil()
                expect(state.uses).to.equal(0)
            end
        },
        {
            name = "Original native grant has Stockpile plus one and selection never spends or calls OnUse",
            skip = function() return weapons.GetStored(frag) == nil end,
            func = function(state)
                ---@cast state PW.NativeSupplyTestState
                local lib, bot, pistol = prepare(state, stub, frag, frag)
                equipPerk(state, "stockpile")
                grant(lib, bot)
                local wep = bot:GetWeapon(frag)
                expect(IsValid(wep)).to.beTrue()
                expect(wep:GetClass()).to.equal(frag)
                expect(bot:GetActiveWeapon()).to.equal(pistol)
                expect({ lib._PositionAction(bot, 1) }).to.deepEqual({ "select", frag })
                expect(assert(lib.Use)(bot, "lethal")).to.beFalse()
                expect(assert(lib._Release)(bot, wep)).to.beFalse()
                local charges = bot:GetAmmoCount(frag) + math.max(0, wep:Clip1())
                expect({ lib.Count(bot, "lethal"), lib.Capacity(bot, "lethal"), charges, state.uses })
                    .to.deepEqual({ 2, 2, 2, 0 })
                expect(lib.CanUseNative(bot, wep)).to.beFalse()

                bot:SelectWeapon(frag)
                expect(lib.IsNativeOwned(bot, wep)).to.beTrue()
                expect(lib.CanUseNative(bot, wep)).to.beTrue()
                expect(lib.RecordNativeUse(bot, wep)).to.beFalse()
                -- The base reports after consuming one use and can move the remaining reserve into its clip.
                wep:SetClip1(1)
                bot:SetAmmo(0, frag)
                expect(lib.RecordNativeUse(bot, wep)).to.beTrue()
                expect(lib.RecordNativeUse(bot, wep)).to.beFalse()
                expect(lib.CanUseNative(bot, wep)).to.beFalse()
                expect(lib.CanUseNative(bot, wep, true)).to.beTrue()
                assert(lib._GiveWeapons)(bot)
                expect({ lib.Count(bot, "lethal"), lib.Capacity(bot, "lethal"), bot:GetAmmoCount(frag),
                    wep:Clip1(), state.uses }).to.deepEqual({ 1, 2, 0, 1, 0 })
            end
        },
        {
            name = "Only a due Restock re-gives a spent native SWEP and never selects it",
            skip = function() return weapons.GetStored(frag) == nil end,
            func = function(state)
                ---@cast state PW.NativeSupplyTestState
                local lib, bot, pistol = prepare(state, stub, frag, frag)
                grant(lib, bot)
                local initial = bot:GetWeapon(frag)
                expect(IsValid(initial)).to.beTrue()
                ---@type function?
                local wake
                stub(_G.timer, "Create").with(function(_, delay, _, fn) if delay >= 29 then wake = fn end end)
                equipPerk(state, "restock")
                bot:SelectWeapon(frag)
                expect(lib.CanUseNative(bot, initial)).to.beTrue()
                local charges = bot:GetAmmoCount(frag) + math.max(0, initial:Clip1())
                expect(charges).to.equal(1)
                initial:SetClip1(0)
                bot:SetAmmo(0, frag)
                expect(lib.RecordNativeUse(bot, initial)).to.beTrue()
                expect(lib.Count(bot, "lethal")).to.equal(0)
                expect(next(assert(PW.WeaponAmmo).Resupply(bot, { initial }))).to.beNil()
                expect(bot:GetAmmoCount(frag)).to.equal(0)
                expect(lib.Deadline(bot, "lethal")).to.equal(130)
                bot:SelectWeapon(pistol:GetClass())
                bot:StripWeapon(frag)
                -- The engine can choose the primary when stripping before a native holster finishes.
                local held = bot:GetActiveWeapon()
                expect(IsValid(held) and held:GetOwner() == bot).to.beTrue()
                assert(lib._GiveWeapons)(bot)
                expect(bot:HasWeapon(frag)).to.beFalse()
                expect(bot:GetActiveWeapon()).to.equal(held)
                expect(lib.Deadline(bot, "lethal")).to.equal(130)

                state.now = 130
                assert(wake, "Restock never scheduled the verified native debit")()
                local restored = bot:GetWeapon(frag)
                expect(IsValid(restored)).to.beTrue()
                expect(restored).toNot.equal(initial)
                expect(bot:GetActiveWeapon()).to.equal(held)
                expect(lib.IsNativeOwned(bot, restored)).to.beTrue()
                expect(lib.RecordNativeUse(bot, initial)).to.beFalse()
                local restoredCharges = bot:GetAmmoCount(frag) + math.max(0, restored:Clip1())
                expect({ lib.Count(bot, "lethal"), restoredCharges, state.uses }).to.deepEqual({ 1, 1, 0 })
                expect(lib.Deadline(bot, "lethal")).to.beNil()
            end
        },
        {
            name = "A native item cannot claim an already owned weapon's reserve or overwrite it on refusal",
            skip = function() return weapons.GetStored(claymore) == nil end,
            func = function(state)
                ---@cast state PW.NativeSupplyTestState
                local lib, bot = prepare(state, stub, claymore, "slam")
                expect(IsValid(bot:Give("weapon_slam", true))).to.beTrue()
                bot:SetAmmo(2, "slam")
                grant(lib, bot)
                expect(lib.Item(bot, "lethal")).to.beNil()
                expect(bot:HasWeapon(claymore)).to.beFalse()
                expect(bot:HasWeapon("weapon_slam")).to.beTrue()
                expect(bot:GetAmmoCount("slam")).to.equal(2)
            end
        },
        {
            name = "An equipped native reserve rejects ordinary weapon pickup and does not get provisioned as a gun",
            skip = function() return weapons.GetStored(claymore) == nil end,
            func = function(state)
                ---@cast state PW.NativeSupplyTestState
                local lib, bot = prepare(state, stub, claymore, "slam")
                bot:StripWeapon("weapon_slam")
                grant(lib, bot)
                local device = bot:GetWeapon(claymore)
                expect(IsValid(device)).to.beTrue()
                local reserve, clip = bot:GetAmmoCount("slam"), device:Clip1()
                expect(reserve + math.max(0, clip)).to.equal(1)
                local probe = ents.Create("weapon_slam")
                state.probe = probe
                expect(IsValid(probe)).to.beTrue()
                expect(hook.Run("PlayerCanPickupWeapon", bot, probe)).to.beFalse()
                probe:Remove()
                local given = bot:Give("weapon_slam", true)
                local acquired = given ~= nil and IsValid(given) and given:GetOwner() == bot
                if given ~= nil and IsValid(given) and not acquired then given:Remove() end
                expect(acquired).to.beFalse()
                expect(bot:HasWeapon("weapon_slam")).to.beFalse()
                expect(assert(PW.WeaponAmmo).Give(bot, "weapon_slam")).to.beNil()
                expect({ bot:GetAmmoCount("slam"), device:Clip1() }).to.deepEqual({ reserve, clip })
            end
        },
        {
            name = "Save validation and repair see native ammo aliases even with empty Primary.Ammo",
            func = function()
                local first, second = "pwt_native_ammo_a", "pwt_native_ammo_b"
                local a = { Category = "lethal", Weapon = first, NativeAmmo = "SMG1" }
                local b = { Category = "lethal", Weapon = second, NativeAmmo = "smg1" }
                local getStored = weapons.GetStored
                stub(weapons, "GetStored").with(function(class)
                    if class == first or class == second then return { Ammo = "SMG1", Primary = { Ammo = "" } } end
                    return getStored(class)
                end)
                local loadout = PW.Loadout
                ---@type PW.LoadoutContext
                local ctx = { budget = 0, maxattachments = 5, lookup = function(kind, id)
                    if kind == "equipment" then return id == first and a or (id == second and b or nil) end
                    return loadout._RegistryLookup(kind, id)
                end }
                ---@type PW.Loadout
                local draft = { wildcard = "double_lethal", lethal = { first, second } }
                local slots = PW._Loadout.slots
                local ok, reason = loadout._Validate(slots, draft, ctx.lookup, ctx)
                expect(ok).to.beFalse()
                expect((reason or ""):find("ammo", 1, true)).to.exist()
                local repaired = loadout._RepairClass(slots, draft, ctx)
                expect(loadout._Items(repaired.lethal)).to.deepEqual({ first })
            end
        },
        {
            name = "The equipment HUD shows the native infinite item without a finite count or countdown",
            func = function()
                local source = assert(CompileFile("privatewar/hud/equipment.lua"))
                local actor = { GetActiveWeapon = function() return NULL end }
                local element = {} --[[@as table<string, function>]]
                ---@type string[]
                local lines = {}
                local env = setmetatable({
                    CLIENT = true, HUDELEMENT = element, LocalPlayer = function() return actor end,
                    IsValid = function(value) return value == actor end, CurTime = function() return 10 end,
                    GetConVar = function() return nil end,
                    draw = { SimpleText = function(text) lines[#lines + 1] = text end },
                    PW = {
                        HUD = { PlayerVisible = function() return true end, X = function(x) return x end,
                            Y = function(y) return y end, Font = function() return "fixture" end },
                        Equipment = {
                            Keys = assert(PW.Equipment).Keys,
                            Item = function(_, slot) return slot == "lethal" and "arc9_go_nade_rock" or nil end,
                            Count = function() return 1 end
                        },
                        Registries = { equipment = { Get = function()
                            return { Name = "Rock", Weapon = "arc9_go_nade_rock", NativeInfinite = true }
                        end } }
                    }
                }, { __index = _G })
                setfenv(source, env)()
                element:Draw()
                expect(lines).to.deepEqual({ "[G] ROCK ∞" })
            end
        }
    }
}
