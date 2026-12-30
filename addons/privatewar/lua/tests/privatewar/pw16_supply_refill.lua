-- A second trusted refill provider exercises equipment authority without Restock.

---@class PW.SupplyAmmoFixture
---@field ammo integer
---@field writes integer
---@field selects integer
---@field weapon Weapon?
---@field giveFails boolean?
---@field rejectAmmo boolean?

---@class PW.SupplyRefillFixture
---@field previous PW.EquipmentStore?
---@field ply Player
---@field other Player
---@field phase string
---@field observer integer
---@field now number
---@field alive boolean
---@field spends integer
---@field mirror PW.SupplyAmmoFixture
---@field providers PW.Instance[]
---@field handles PW.SupplyRedHandle[]
---@field stim PW.EquipmentItem

---@return PW.SupplyRedAPI
local function equipment()
    return assert(PW.Equipment) --[[@as PW.SupplyRedAPI]]
end

---@param state PW.SupplyRefillFixture
---@return Player, PW.SupplyAmmoFixture
local function actor(state)
    ---@type PW.SupplyAmmoFixture
    local mirror = { ammo = 0, writes = 0, selects = 0 }
    ---@type Player
    local ply
    local function weapon()
        return {
            IsValid = function() return true end, IsWeapon = function() return true end,
            GetClass = function() return "weapon_pw_frag" end,
            GetOwner = function() return ply end, PWGrenade = true, PWSlot = "lethal",
            SetDTFloat = function() end
        } --[[@as Weapon]]
    end
    mirror.weapon = weapon()
    ply = {
        IsValid = function() return true end, Alive = function() return state.alive end,
        IsPlayer = function() return true end, IsBot = function() return true end,
        GetObserverMode = function() return state.observer end,
        GetActiveWeapon = function() return mirror.weapon or NULL end,
        GetNW2Bool = function(_, _, default) return default end,
        GetWeapon = function() return mirror.weapon or NULL end,
        HasWeapon = function() return mirror.weapon ~= nil end,
        Give = function() if not mirror.giveFails then mirror.weapon = weapon() end return mirror.weapon end,
        StripWeapon = function() mirror.weapon = nil end,
        SelectWeapon = function() mirror.selects = mirror.selects + 1 end,
        SetAmmo = function(_, count)
            if not mirror.rejectAmmo then mirror.ammo = count end
        end,
        GetAmmoCount = function() return mirror.ammo end,
        SetNW2String = function() end,
        SetNW2Int = function() mirror.writes = mirror.writes + 1 end
    } --[[@as Player]]
    return ply, mirror
end

---@param state PW.SupplyRefillFixture
local function install(state)
    local lib = equipment()
    state.phase, state.now, state.alive, state.observer = "LIVE", 100, true, OBS_MODE_NONE
    state.ply, state.mirror = actor(state)
    state.other = actor(state)
    state.providers, state.handles = {}, {}
    state.spends = 0
    ---@type PW.EquipmentItem
    local stim = {
        ClassName = "pwt_restore_stim", Name = "Restore fixture", Count = 2, Category = "tactical",
        Refillable = true,
        OnUse = function() state.spends = state.spends + 1 end
    }
    state.stim = stim
    PW._Equipment = lib._NewStore({
        lookup = function(id) return id == "pwt_restore_stim" and stim or lib._Lookup(id) end,
        resolve = function() return { lethal = "frag", tactical = "pwt_restore_stim" } end,
        clock = function() return state.now end, phase = function() return state.phase end,
        alive = function() return state.alive end,
        afterThrow = function() end
    })
    for _, ply in ipairs({ state.ply, state.other }) do
        lib._Equip(ply)
        lib._GiveWeapons(ply)
    end
end

---@param state PW.SupplyRefillFixture
---@param owner Player
---@param authorize function
---@param bound integer?
---@return PW.SupplyRedHandle, PW.Instance
local function provider(state, owner, authorize, bound)
    local lib = equipment()
    local register = assert(lib.RegisterRefillSource, "server refill source registration is missing")
    local inst = PW.Instance({ ClassName = "pwt_server_provider" }, owner)
    state.providers[#state.providers + 1] = inst
    local handle = assert(register(inst, { max = bound or 2, authorize = authorize }))
    state.handles[#state.handles + 1] = handle
    return handle, inst
end

---@param handle PW.SupplyRedHandle
---@param ref any
---@return any
local function issue(handle, ref)
    return assert(handle:Issue(ref, {}), "current entry did not receive a server opportunity")
end

return {
    groupName = "PW16 supply trusted shared refill",
    beforeEach = function(state)
        ---@cast state PW.SupplyRefillFixture
        state.previous = PW._Equipment
    end,
    afterEach = function(state)
        ---@cast state PW.SupplyRefillFixture
        for _, handle in ipairs(state.handles or {}) do handle:Retire() end
        for _, inst in ipairs(state.providers or {}) do inst:Remove() end
        if state.ply ~= nil then equipment()._Clear(state.ply) end
        if state.other ~= nil then equipment()._Clear(state.other) end
        hook.Remove("PW_CanUseLoadoutKind", "PW16_RefillRole")
        PW._Equipment = state.previous
    end,
    cases = {
        {
            name = "Independent provider refills an opted-in weapon-less item without replaying its effect or cooldown",
            func = function(state)
                ---@cast state PW.SupplyRefillFixture
                install(state)
                local lib, ply = equipment(), state.ply
                expect(lib.Use(ply, "tactical")).to.beTrue()
                local charged = 0
                local handle = provider(state, ply, function() return 2 end)
                local ref = assert(lib.EntryRef(ply, "tactical"))
                local before = state.mirror.writes
                local delta = handle:TryRestore(ref, issue(handle, ref))
                charged = charged + delta
                expect(charged).to.equal(1)
                expect(lib.Count(ply, "tactical")).to.equal(2)
                expect(state.mirror.writes - before).to.equal(1)
                expect(state.spends).to.equal(1)
                expect(lib.Use(ply, "tactical")).to.beFalse()
                state.now = 101
                expect(lib.Use(ply, "tactical")).to.beTrue()
                expect(state.spends).to.equal(2)
            end
        },
        {
            name = "Foreign owners, forged refs and tokens, and reused evidence cannot mint extra charges",
            func = function(state)
                ---@cast state PW.SupplyRefillFixture
                install(state)
                local lib, ply = equipment(), state.ply
                for _, owner in ipairs({ ply, state.other }) do expect(lib.Use(owner, "tactical")).to.beTrue() end
                local handle = provider(state, ply, function() return 1 end)
                local otherHandle = provider(state, state.other, function() return 1 end)
                local ref = assert(lib.EntryRef(ply, "tactical"))
                local foreign = assert(lib.EntryRef(state.other, "tactical"))
                local receipt = {}
                local token = assert(handle:Issue(ref, receipt))
                local before = state.mirror.writes
                expect(handle:TryRestore(foreign, token)).to.equal(0)
                expect(otherHandle:TryRestore(ref, token)).to.equal(0)
                expect(handle:TryRestore({}, token)).to.equal(0)
                expect(handle:TryRestore(ref, "restock")).to.equal(0)
                expect(state.mirror.writes).to.equal(before)
                expect(handle:TryRestore(ref, token)).to.equal(1)
                state.now = 101
                expect(lib.Use(ply, "tactical")).to.beTrue()
                before = state.mirror.writes
                expect(handle:TryRestore(ref, token)).to.equal(0)
                local duplicate = handle:Issue(ref, receipt)
                if duplicate ~= nil then expect(handle:TryRestore(ref, duplicate)).to.equal(0) end
                expect(state.mirror.writes).to.equal(before)
                expect(lib.Count(ply, "tactical")).to.equal(1)
                expect(lib.Count(state.other, "tactical")).to.equal(1)
            end
        },
        {
            name = "Malformed, over-policy and nonfinite authorizations never mutate or publish a balance",
            func = function(state)
                ---@cast state PW.SupplyRefillFixture
                install(state)
                local lib, ply = equipment(), state.ply
                expect(lib.Use(ply, "tactical")).to.beTrue()
                ---@type any
                local amount
                local handle = provider(state, ply, function() return amount end, 1)
                local ref = assert(lib.EntryRef(ply, "tactical"))
                local before = state.mirror.writes
                for _, bad in ipairs({ 0, -1, 0.5, 2, math.huge, -math.huge, 0 / 0, "1", true }) do
                    amount = bad
                    local delta, reason = handle:TryRestore(ref, issue(handle, ref))
                    expect(delta).to.equal(0)
                    expect(isstring(reason)).to.beTrue()
                end
                expect(lib.Count(ply, "tactical")).to.equal(1)
                expect(state.spends).to.equal(1)
                expect(state.mirror.writes).to.equal(before)
            end
        },
        {
            name = "Competing eligible sources debit only the winner and never bank a full-inventory receipt",
            func = function(state)
                ---@cast state PW.SupplyRefillFixture
                install(state)
                local lib, ply = equipment(), state.ply
                expect(lib.Use(ply, "tactical")).to.beTrue()
                local a = provider(state, ply, function() return 1 end)
                local b = provider(state, ply, function() return 1 end)
                local ref = assert(lib.EntryRef(ply, "tactical"))
                local one, two = issue(a, ref), issue(b, ref)
                local before = state.mirror.writes
                expect(a:TryRestore(ref, one)).to.equal(1)
                expect(b:TryRestore(ref, two)).to.equal(0)
                expect(state.mirror.writes - before).to.equal(1)
                state.now = 101
                expect(lib.Use(ply, "tactical")).to.beTrue()
                expect(b:TryRestore(ref, two)).to.equal(0)
                expect(lib.Count(ply, "tactical")).to.equal(1)
            end
        },
        {
            name = "A source cannot reenter the transaction for the same entry or commit after removal in its callback",
            func = function(state)
                ---@cast state PW.SupplyRefillFixture
                install(state)
                local lib, ply = equipment(), state.ply
                expect(lib.Use(ply, "tactical")).to.beTrue()
                local ref = assert(lib.EntryRef(ply, "tactical"))
                local other = provider(state, ply, function() return 1 end)
                local second = issue(other, ref)
                ---@type integer?
                local nested
                ---@type PW.Instance
                local inst
                local handle
                handle, inst = provider(state, ply, function()
                    nested = other:TryRestore(ref, second)
                    inst:Remove()
                    return 1
                end)
                local before = state.mirror.writes
                expect(handle:TryRestore(ref, issue(handle, ref))).to.equal(0)
                expect(nested).to.equal(0)
                expect(state.mirror.writes).to.equal(before)
                expect(lib.Count(ply, "tactical")).to.equal(1)
            end
        },
        {
            name = "Dead, observer, role-denied, non-LIVE, and replaced entries refuse otherwise valid opportunities",
            func = function(state)
                ---@cast state PW.SupplyRefillFixture
                install(state)
                local lib, ply = equipment(), state.ply
                expect(lib.Use(ply, "tactical")).to.beTrue()
                local handle = provider(state, ply, function() return 1 end)
                local old = assert(lib.EntryRef(ply, "tactical"))
                local before = state.mirror.writes
                local token = issue(handle, old)
                state.alive = false
                expect(handle:TryRestore(old, token)).to.equal(0)
                state.alive = true
                token = issue(handle, old)
                state.observer = OBS_MODE_ROAMING
                expect(handle:TryRestore(old, token)).to.equal(0)
                state.observer = OBS_MODE_NONE
                token = issue(handle, old)
                state.phase = "PREMATCH"
                expect(handle:TryRestore(old, token)).to.equal(0)
                state.phase = "LIVE"
                token = issue(handle, old)
                hook.Add("PW_CanUseLoadoutKind", "PW16_RefillRole", function(owner, kind)
                    if owner == ply and kind == "equipment" then return false end
                end)
                expect(handle:TryRestore(old, token)).to.equal(0)
                hook.Remove("PW_CanUseLoadoutKind", "PW16_RefillRole")
                expect(state.mirror.writes).to.equal(before)
                token = issue(handle, old)
                lib._Equip(ply)
                lib._GiveWeapons(ply)
                expect(handle:TryRestore(old, token)).to.equal(0)
                expect(lib.Count(ply, "tactical")).to.equal(2)
            end
        },
        {
            name = "Grenade restore rolls back failed delivery or ammo mirror and restores only exact owned ammo",
            func = function(state)
                ---@cast state PW.SupplyRefillFixture
                install(state)
                local lib, ply, mirror = equipment(), state.ply, state.mirror
                local calls = 0
                local def = assert(lib._Lookup("frag"))
                stub(def, "OnUse")
                rawset(def, "OnUse", function() calls = calls + 1 end)
                expect(lib._Release(ply, assert(mirror.weapon))).to.beTrue()
                expect(mirror.ammo).to.equal(0)
                local handle = provider(state, ply, function() return 1 end)
                local ref = assert(lib.EntryRef(ply, "lethal"))
                local before = mirror.writes
                mirror.weapon, mirror.giveFails = nil, true
                expect(handle:TryRestore(ref, issue(handle, ref))).to.equal(0)
                expect(mirror.writes).to.equal(before)
                mirror.giveFails, mirror.rejectAmmo = false, true
                expect(handle:TryRestore(ref, issue(handle, ref))).to.equal(0)
                expect(mirror.weapon).to.beNil()
                expect(lib.Count(ply, "lethal")).to.equal(0)
                expect(mirror.writes).to.equal(before)
                mirror.rejectAmmo = false
                expect(handle:TryRestore(ref, issue(handle, ref))).to.equal(1)
                expect(ply:HasWeapon("weapon_pw_frag")).to.beTrue()
                expect(mirror.ammo).to.equal(1)
                expect(lib.Count(ply, "lethal")).to.equal(1)
                expect(mirror.selects).to.equal(0)
                expect(calls).to.equal(1)
            end
        },
        {
            name = "Failed grenade spend undoes the opt-in effect once without starting its cooldown",
            func = function(state)
                ---@cast state PW.SupplyRefillFixture
                install(state)
                local lib, ply, mirror = equipment(), state.ply, state.mirror
                local effects, undos, args = 0, 0, -1
                local def = assert(lib._Lookup("frag"))
                stub(def, "OnUse")
                rawset(def, "OnUse", function()
                    effects = effects + 1
                    return true, function(...)
                        effects, undos, args = effects - 1, undos + 1, select("#", ...)
                        error("fixture rollback error cannot escape the transaction")
                    end
                end)
                local weapon = assert(mirror.weapon)
                local published = mirror.writes
                mirror.rejectAmmo = true
                expect(lib._Release(ply, weapon)).to.beFalse()
                expect({ effects, undos, args }).to.deepEqual({ 0, 1, 0 })
                expect(lib.Count(ply, "lethal")).to.equal(1)
                expect(mirror.ammo).to.equal(1)
                expect(mirror.writes).to.equal(published)
                mirror.rejectAmmo = false
                expect(lib._Release(ply, weapon)).to.beTrue()
                expect({ effects, undos, mirror.ammo }).to.deepEqual({ 1, 1, 0 })
            end
        },
        {
            name = "Only explicit OnUse success can undo an effect when the exact equipped entry is replaced",
            func = function(state)
                ---@cast state PW.SupplyRefillFixture
                install(state)
                local lib, ply = equipment(), state.ply
                local calls = 0
                local verdict = "refuse"
                stub(state.stim, "OnUse")
                rawset(state.stim, "OnUse", function()
                    lib._Equip(ply)
                    local function undo() calls = calls + 1 end
                    if verdict == "refuse" then return false, undo end
                    if verdict == "legacy" then return nil, undo end
                    return true, undo
                end)
                for _, result in ipairs({ "refuse", "legacy", "accept" }) do
                    verdict = result
                    expect(lib.Use(ply, "tactical")).to.beFalse()
                    expect(calls).to.equal(result == "accept" and 1 or 0)
                    expect(lib.Count(ply, "tactical")).to.equal(2)
                end
            end
        },
        {
            name = "Unopted equipment and retired sources never receive an implicit entitlement",
            func = function(state)
                ---@cast state PW.SupplyRefillFixture
                install(state)
                local lib, ply = equipment(), state.ply
                state.stim.Refillable = nil
                lib._Equip(ply)
                lib._GiveWeapons(ply)
                expect(lib.Use(ply, "tactical")).to.beTrue()
                local handle = provider(state, ply, function() return 2 end)
                local ref = assert(lib.EntryRef(ply, "tactical"))
                local token = handle:Issue(ref, {})
                if token ~= nil then expect(handle:TryRestore(ref, token)).to.equal(0) end
                local grenade = assert(lib.EntryRef(ply, "lethal"))
                local old = handle:Issue(grenade, {})
                handle:Retire()
                expect(handle:Issue(grenade, {})).to.beNil()
                expect(handle:TryRestore(grenade, old)).to.equal(0)
                expect(lib.Count(ply, "tactical")).to.equal(1)
            end
        }
    }
}
