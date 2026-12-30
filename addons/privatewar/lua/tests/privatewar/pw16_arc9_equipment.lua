-- Private War 1.6: ARC9 equipment exposes the mounted SWEP, not a PW surrogate.

---@class PW16Arc9ProfileTest
---@field category string
---@field behavior string
---@field projectile string

---@type table<string, PW16Arc9ProfileTest>
local expected = {
    arc9_fas_claymore = { category = "lethal", behavior = "remote_trap", projectile = "fas_nade_claymore_thrown" },
    arc9_fas_flare = { category = "lethal", behavior = "support_fire", projectile = "fas_nade_flare_thrown" },
    arc9_fas_m18 = { category = "tactical", behavior = "throw", projectile = "fas_nade_m18_thrown" },
    arc9_fas_m67 = { category = "lethal", behavior = "throw", projectile = "fas_nade_m67_thrown" },
    arc9_fas_m84 = { category = "tactical", behavior = "throw", projectile = "fas_nade_m84_thrown" },
    arc9_go_nade_breach = { category = "lethal", behavior = "remote", projectile = "arc9_gsr_breach" },
    arc9_go_nade_c4 = { category = "lethal", behavior = "timed_place", projectile = "arc9_gsr_c4_ent" },
    arc9_go_nade_claymores = { category = "lethal", behavior = "trap", projectile = "arc9_gsr_thrownclaymore" },
    arc9_go_nade_decoy = { category = "tactical", behavior = "throw", projectile = "arc9_gsr_throwndecoy" },
    arc9_go_nade_flashbang = { category = "tactical", behavior = "throw", projectile = "arc9_gsr_thrownflash" },
    arc9_go_nade_frag = { category = "lethal", behavior = "throw", projectile = "arc9_gsr_thrownfrag" },
    arc9_go_nade_incendiary = { category = "lethal", behavior = "throw", projectile = "arc9_gsr_thrownincen" },
    arc9_go_nade_landmines = { category = "lethal", behavior = "trap", projectile = "arc9_gsr_thrownlandmines" },
    arc9_go_nade_mines = { category = "tactical", behavior = "trap", projectile = "arc9_gsr_thrownbumpmine" },
    arc9_go_nade_molotov = { category = "lethal", behavior = "throw", projectile = "arc9_gsr_thrownmolotov" },
    arc9_go_nade_rock = { category = "lethal", behavior = "throw", projectile = "arc9_gsr_thrownrock" },
    arc9_go_nade_smoke = { category = "tactical", behavior = "throw", projectile = "arc9_gsr_thrownsmoke" },
    arc9_go_nade_sonar = { category = "tactical", behavior = "reveal", projectile = "arc9_gsr_thrownsonar" }
}

local frag, sonar, rock = "arc9_go_nade_frag", "arc9_go_nade_sonar", "arc9_go_nade_rock"
local claymore, breach = "arc9_fas_claymore", "arc9_go_nade_breach"
local observe = "PW16 ARC9 Equipment Test"

---@class PW16Arc9SourceTest
---@field baseAvailable boolean
---@field adapterEnabled boolean
---@field nadeBase boolean
---@field ammoRegistered boolean
---@field projectileRegistered boolean
---@field sonarSafe? boolean
---@field swep? table<string, any>

---@class PW16Arc9EquipmentTestApi
---@field _EquipmentProfiles fun(): table<string, PW16Arc9ProfileTest>
---@field _EquipmentOffer fun(id: string, src: PW16Arc9SourceTest): PW.EquipmentItem?

---@class PW16NativeGrenadeTest : Weapon
---@field ThrowGrenade fun(self: PW16NativeGrenadeTest, throwType: number, delay: number)
---@field SetGrenadePrimedTime fun(self: PW16NativeGrenadeTest, time: number)
---@field GetValue fun(self: PW16NativeGrenadeTest, name: string): any
---@field GetProcessedValue fun(self: PW16NativeGrenadeTest, name: string): any
---@field GetDetonatorEntity fun(self: PW16NativeGrenadeTest): Entity
---@field SetDetonatorEntity fun(self: PW16NativeGrenadeTest, ent: Entity)

---@class PW16Arc9EquipmentState
---@field store PW.EquipmentStore?
---@field mode table?
---@field abortReason string?
---@field bot Player?
---@field projectile Entity?
---@field replacement Entity?

---@return PW16Arc9EquipmentTestApi
local function api()
    return assert(rawget(PW, "Arc9")) --[[@as PW16Arc9EquipmentTestApi]]
end

---@param class string
---@return string
local function ammoFor(class)
    return class == claymore and "slam" or class
end

---@param plan PW16Arc9ProfileTest
---@return boolean
local function remote(plan)
    return plan.behavior == "remote" or plan.behavior == "remote_trap"
end

---@param class? string
---@return PW16Arc9SourceTest
local function source(class)
    class = class or frag
    local plan = assert(expected[class])
    return { baseAvailable = true, adapterEnabled = true, nadeBase = true,
        ammoRegistered = true, projectileRegistered = true,
        swep = { Spawnable = true, Throwable = true, PrintName = "Fixture", Primary = { Ammo = "" },
            Ammo = ammoFor(class), ShootEnt = plan.projectile, Detonator = remote(plan),
            InfiniteAmmo = class == rock } }
end

---@return boolean
local function adapterActive()
    local adapter = PW.WeaponAdapters.Get("arc9") --[[@as PW.Adapter?]]
    return rawget(_G, "ARC9") ~= nil and adapter ~= nil and adapter:IsValid()
        and PW.Adapters.Call(adapter, "IsAvailable") == true
end

---@param class string
---@return table<string, any>?
local function mountedGrenade(class)
    if weapons.GetStored(class) == nil or not weapons.IsBasedOn(class, "arc9_base_nade") then return nil end
    local swep = weapons.Get(class) --[[@as table<string, any>?]]
    if swep == nil or swep.Spawnable ~= true or swep.Throwable ~= true
        or swep.AdminOnly == true or swep.NotAWeapon == true then return nil end
    return swep
end

---@return string?
local function nativeSmokeClass()
    if not adapterActive() then return nil end
    for _, class in ipairs({ frag, "arc9_fas_m67" }) do
        if mountedGrenade(class) ~= nil then return class end
    end
end

---@param class string
---@return PW.EquipmentItem?
local function registered(class)
    local item = assert(PW.Registries.equipment).Get(class) --[[@as PW.EquipmentItem?]]
    return item ~= nil and item:IsValid() and item or nil
end

---@return boolean
local function mountedSonar()
    return adapterActive() and mountedGrenade(sonar) ~= nil
        and scripted_ents.GetStored("arc9_gsr_thrownsonar") ~= nil
        and file.Exists("privatewar/modules/arc9/sh_sonar.lua", "LUA")
end

---@param owner Player
---@param wep PW16NativeGrenadeTest
---@param class string
---@return string
local function debitSample(owner, wep, class)
    if not IsValid(wep) then return "invalid SWEP" end
    return string.format("reserve=%d clip=%d cap=%s perShot=%s exactOwner=%s active=%s", owner:GetAmmoCount(class),
        wep:Clip1(), tostring(wep:GetValue("ClipSize")), tostring(wep:GetProcessedValue("AmmoPerShot")),
        tostring(wep:GetOwner() == owner), tostring(owner:GetActiveWeapon() == wep))
end

---@param owner Player
---@param wep Weapon
---@param ammo string
---@return integer
local function nativeRounds(owner, wep, ammo)
    -- Bottomless ARC9 grenades can move one charge into Clip1 before consuming the shot.
    return owner:GetAmmoCount(ammo) + (IsValid(wep) and math.max(0, wep:Clip1()) or 0)
end

---@param class string
---@return table<string, any>
local function remoteCase(class)
    return {
        name = "ARC9 remote survives only the exact authorized device becoming ownerless: " .. class,
        skip = function() return not adapterActive() or mountedGrenade(class) == nil end,
        async = true,
        timeout = 3,
        func = function(state)
            ---@cast state PW16Arc9EquipmentState
            local item = assert(registered(class), "mounted remote must be an equipment item")
            local selectable = assert(rawget(item, "CanSelectEmpty")) --[[@as fun(wep: Weapon): boolean]]
            state.store, state.mode, state.abortReason = PW._Equipment, PW.ActiveMode, PW._Match.abortReason
            local bot = player.CreateNextBot("PW16 ARC9 remote smoke")
            assert(IsValid(bot), "native ARC9 remote smoke requires a bot slot")
            state.bot = bot
            local lib = assert(PW.Equipment)
            stub(assert(PW.Match), "GetPhase").returns("LIVE")
            PW.ActiveMode, PW._Match.abortReason = assert(PW.Modes.Get("ffa")), nil
            assert(assert(assert(PW.MatchRules).Spawn)(bot), "native remote smoke needs a playable spawn")
            lib.Revoke(bot)
            PW._Equipment = assert(lib._NewStore)({ resolve = function() return { lethal = class } end,
                phase = function() return "LIVE" end })
            assert(lib._Equip)(bot)
            assert(lib._GiveWeapons)(bot)
            local wep = bot:GetWeapon(class) --[[@as PW16NativeGrenadeTest]]
            assert(IsValid(wep), "native remote grant did not issue " .. class)
            expect(nativeRounds(bot, wep, ammoFor(class))).to.equal(1)
            bot:SelectWeapon(class)
            local observedOwner = false
            hook.Add("ARC9_Hook_GrenadeCreated", observe, function(weapon, batch)
                if weapon ~= wep then return end
                local ent = batch[1] --[[@as Entity]]
                state.projectile = ent
                observedOwner = IsValid(ent) and ent:GetOwner() == bot
            end)
            local function checkDevice()
                local device = state.projectile
                expect(observedOwner and device ~= nil and IsValid(device) and IsValid(wep)).to.beTrue()
                if not observedOwner or device == nil or not IsValid(device) or not IsValid(wep) then
                    done()
                    return
                end
                expect(wep:GetDetonatorEntity()).to.equal(device)
                expect(lib.Count(bot, "lethal")).to.equal(0)
                device:SetOwner(NULL)
                expect(device:GetOwner()).to.equal(NULL)
                expect(selectable(wep)).to.beTrue()
                expect({ lib._PositionAction(bot, 1) }).to.deepEqual({ "select", class })

                local replacement = ents.Create(assert(expected[class]).projectile)
                expect(IsValid(replacement)).to.beTrue()
                if not IsValid(replacement) then done() return end
                state.replacement = replacement
                replacement:SetOwner(bot)
                wep:SetDetonatorEntity(replacement)
                expect(selectable(wep)).to.beFalse()
                wep:SetDetonatorEntity(device)
                device:SetOwner(bot)
                expect(selectable(wep)).to.beTrue()

                local entryRef = assert(lib.EntryRef)
                local other = {} --[[@as PW.EquipmentEntryRef]]
                local stale = true
                stub(lib, "EntryRef").with(function(ply, slot, index)
                    if stale and ply == bot then return other end
                    return entryRef(ply, slot, index)
                end)
                expect(selectable(wep)).to.beFalse()
                stale = false
                device:SetOwner(wep)
                expect(device:GetOwner()).to.equal(wep)
                expect(selectable(wep)).to.beFalse()
                device:SetOwner(NULL)
                expect(selectable(wep)).to.beFalse()
                done()
            end
            timer.Simple(0.6, function()
                expect(bot:GetActiveWeapon()).to.equal(wep)
                if not IsValid(wep) or bot:GetActiveWeapon() ~= wep then done() return end
                wep:SetGrenadePrimedTime(CurTime())
                local arc = assert(rawget(_G, "ARC9")) --[[@as table<string, number>]]
                wep:ThrowGrenade(assert(arc.NADETHROWTYPE_NORMAL), 0)
                timer.Simple(0.2, checkDevice)
            end)
        end
    }
end

return {
    groupName = "PW 1.6 ARC9 equipment",
    skip = function()
        if rawget(PW, "Arc9") ~= nil then return false end
        print("[PW] ARC9 equipment cases SKIPPED: privatewar-arc9 is not mounted")
        return true
    end,
    afterEach = function(state)
        ---@cast state PW16Arc9EquipmentState
        hook.Remove("ARC9_Hook_GrenadeThrown", observe)
        hook.Remove("ARC9_Hook_GrenadeCreated", observe)
        local projectile = state.projectile
        if projectile ~= nil and IsValid(projectile) then projectile:Remove() end
        local replacement = state.replacement
        if replacement ~= nil and IsValid(replacement) then replacement:Remove() end
        local bot = state.bot
        if bot == nil then return end
        if IsValid(bot) then
            local lib = assert(PW.Equipment)
            lib.CountSource(bot, observe)
            lib.Revoke(bot)
            bot:Kick("PW16 ARC9 equipment smoke complete")
        end
        PW._Equipment = state.store
        PW.ActiveMode, PW._Match.abortReason = state.mode, state.abortReason
    end,
    cases = {
        {
            name = "ARC9 profiles cover exactly the 18 curated classes and distinguish device behavior from throws",
            func = function()
                local profiles = api()._EquipmentProfiles()
                expect(table.Count(profiles)).to.equal(18)
                for class, plan in pairs(expected) do
                    local actual = assert(profiles[class], "missing ARC9 equipment profile: " .. class)
                    expect(actual.category).to.equal(plan.category)
                    expect(actual.behavior).to.equal(plan.behavior)
                    expect(actual.projectile).to.equal(plan.projectile)
                end
            end
        },
        {
            name = "ARC9 native admission requires a known mounted SWEP, enabled adapter and original resources",
            func = function()
                local offer = api()._EquipmentOffer
                expect(offer("arc9_base_nade", source())).to.beNil()
                expect(offer("arc9_go_nade_unlisted", source())).to.beNil()
                expect(offer("arc9_go_ak47", source())).to.beNil()
                for _, field in ipairs({ "baseAvailable", "adapterEnabled", "nadeBase", "ammoRegistered",
                    "projectileRegistered" }) do
                    local facts = source()
                    rawset(facts, field, false)
                    expect(offer(frag, facts)).to.beNil()
                end
                local missing = source()
                missing.swep = nil
                expect(offer(frag, missing)).to.beNil()
                local invalid = { Spawnable = false, AdminOnly = true, NotAWeapon = true, Throwable = false,
                    Ammo = "slam", ShootEnt = "pw_grenade", Detonator = true, InfiniteAmmo = true }
                for key, value in pairs(invalid) do
                    local facts = source()
                    assert(facts.swep)[key] = value
                    expect(offer(frag, facts)).to.beNil()
                end
                expect(offer(frag, source())).toNot.beNil()
            end
        },
        {
            name = "ARC9 offers original weapon IDs and cannot spend through an item callback",
            func = function()
                local offer = api()._EquipmentOffer
                for class, plan in pairs(expected) do
                    if class == sonar then continue end
                    local item = assert(offer(class, source(class)), "expected original native offer for " .. class)
                    expect(item.ClassName).to.equal(class)
                    expect(item.Weapon).to.equal(class)
                    expect(item.Category).to.equal(plan.category)
                    expect(rawget(item, "NativeAmmo")).to.equal(ammoFor(class))
                    expect(isfunction(rawget(item, "CanSelectEmpty"))).to.equal(remote(plan))
                    expect(item:OnUse(NULL --[[@as Player]])).to.beFalse()
                    if plan.category ~= "lethal" or plan.behavior ~= "throw" or class == rock then
                        expect(item.BotThrowable == true).to.beFalse()
                    end
                end
            end
        },
        {
            name = "ARC9 Rock stays natively infinite without refill or bot use",
            func = function()
                local offer = api()._EquipmentOffer
                local unlimited = assert(offer(rock, source(rock)), "expected the native infinite Rock")
                expect(rawget(unlimited, "NativeInfinite")).to.beTrue()
                expect(unlimited.Refillable == true).to.beFalse()
                expect(unlimited.BotThrowable == true).to.beFalse()
                local limited = assert(offer(frag, source()))
                expect(rawget(limited, "NativeInfinite") == true).to.beFalse()
                expect(limited.Refillable).to.beTrue()
                local facts = source(rock)
                assert(facts.swep).InfiniteAmmo = false
                expect(offer(rock, facts)).to.beNil()
            end
        },
        {
            name = "ARC9 sonar cannot be offered without the guarded reveal integration",
            func = function()
                local facts = source(sonar)
                expect(api()._EquipmentOffer(sonar, facts)).to.beNil()
                facts.sonarSafe = true
                local item = assert(api()._EquipmentOffer(sonar, facts), "missing guarded native Sonar offer")
                expect(item.Weapon).to.equal(sonar)
                expect(rawget(item, "NativeAmmo")).to.equal(sonar)
                expect(item.BotThrowable == true).to.beFalse()
                if mountedSonar() then
                    expect(scripted_ents.GetStored("pw_arc9_sonar")).toNot.beNil()
                    expect(registered(sonar)).toNot.beNil()
                else
                    expect(registered(sonar)).to.beNil()
                end
            end
        },
        {
            name = "ARC9 mounted registry offers every supported source with exact native ammo and no wrapper",
            func = function()
                local active = adapterActive()
                ---@type table<integer, boolean>
                local ammoIds = {}
                for class, plan in pairs(expected) do
                    local swep = mountedGrenade(class)
                    local item = registered(class)
                    expect(weapons.GetStored("weapon_pw_" .. class)).to.beNil()
                    if not active or swep == nil or (class == sonar and not mountedSonar()) then
                        expect(item).to.beNil()
                        continue
                    end
                    local ammo = ammoFor(class)
                    expect(swep.Ammo).to.equal(ammo)
                    expect(swep.ShootEnt).to.equal(plan.projectile)
                    expect(scripted_ents.GetStored(plan.projectile)).toNot.beNil()
                    local ammoId = game.GetAmmoID(ammo)
                    expect(ammoId >= 0 and ammoIds[ammoId] ~= true).to.beTrue()
                    ammoIds[ammoId] = true
                    local offered = assert(item, "missing mounted native equipment: " .. class)
                    expect(offered.Weapon).to.equal(class)
                    expect(offered.Category).to.equal(plan.category)
                    expect(rawget(offered, "NativeAmmo")).to.equal(ammo)
                    expect(rawget(offered, "NativeInfinite") == true).to.equal(class == rock)
                    expect(offered.Refillable == true).to.equal(class ~= rock)
                end
            end
        },
        remoteCase(breach),
        remoteCase(claymore),
        {
            name = "ARC9 mounted frag throws one original projectile with no second debit",
            skip = function()
                if nativeSmokeClass() ~= nil then return false end
                print("[PW] ARC9 native grenade smoke SKIPPED: neither GO Frag nor FAS M67 is mounted")
                return true
            end,
            async = true,
            timeout = 3,
            func = function(state)
                ---@cast state PW16Arc9EquipmentState
                local class = assert(nativeSmokeClass())
                local item = assert(registered(class), "mounted native grenade must be an equipment item")
                expect(item.Weapon).to.equal(class)
                state.store, state.mode, state.abortReason = PW._Equipment, PW.ActiveMode, PW._Match.abortReason
                local bot = player.CreateNextBot("PW16 ARC9 equipment smoke")
                assert(IsValid(bot) and bot:IsBot(), "native ARC9 equipment smoke requires one bot slot")
                state.bot = bot
                local lib = assert(PW.Equipment)
                stub(assert(PW.Match), "GetPhase").returns("LIVE")
                PW.ActiveMode, PW._Match.abortReason = assert(PW.Modes.Get("ffa")), nil
                assert(assert(assert(PW.MatchRules).Spawn)(bot), "native ARC9 smoke needs a playable spawn")
                lib.Revoke(bot)
                PW._Equipment = assert(lib._NewStore)({ resolve = function() return { lethal = class } end,
                    phase = function() return "LIVE" end })
                lib.CountSource(bot, observe, function() return 1 end)
                assert(lib._Equip)(bot)
                assert(lib._GiveWeapons)(bot)
                local wep = bot:GetWeapon(class) --[[@as PW16NativeGrenadeTest]]
                assert(IsValid(wep), "native equipment grant did not issue " .. class)
                expect(wep:GetOwner()).to.equal(bot)
                expect(hook.Run("PlayerCanPickupWeapon", bot, wep)).to.beFalse()
                expect(nativeRounds(bot, wep, class)).to.equal(2)
                expect(lib.Count(bot, "lethal")).to.equal(2)
                expect(lib.Use(bot, "lethal")).to.beFalse()
                bot:SelectWeapon(class)
                local thrown, records, payloads = 0, 0, 0
                local eventSample, recordSample, recorded = "no native hook", "not called", false
                local record = assert(rawget(lib, "RecordNativeUse")) --[[@as fun(ply: Player, wep: Weapon): boolean]]
                local owns = assert(rawget(lib, "IsNativeOwned")) --[[@as fun(ply: Player, wep: Weapon): boolean]]
                stub(lib, "RecordNativeUse").with(function(ply, weapon)
                    if ply ~= bot or weapon ~= wep then return record(ply, weapon) end
                    records = records + 1
                    local entry = lib._Entry(bot, "lethal", 1)
                    recordSample = string.format("%s bound=%s entry=%s ledger=%d", debitSample(bot, wep, class),
                        tostring(owns(bot, wep)), entry ~= nil and entry.id or "nil",
                        entry ~= nil and entry.count or -1)
                    recorded = record(ply, weapon)
                    return recorded
                end)
                hook.Add("ARC9_Hook_GrenadeThrown", observe, function(weapon)
                    if weapon ~= wep then return end
                    thrown = thrown + 1
                    eventSample = debitSample(bot, wep, class)
                end)
                hook.Add("ARC9_Hook_GrenadeCreated", observe, function(weapon, batch)
                    if weapon ~= wep then return end
                    payloads = payloads + #batch
                    state.projectile = batch[1]
                end)
                timer.Simple(0.6, function()
                    assert(IsValid(wep), "native equipment SWEP was removed before the throw")
                    expect(bot:GetActiveWeapon()).to.equal(wep)
                    expect(nativeRounds(bot, wep, class)).to.equal(2)
                    expect(hook.Run("ARC9_HookP_BlockFire", wep)).to.beNil()
                    wep:SetGrenadePrimedTime(CurTime())
                    local arc = assert(rawget(_G, "ARC9")) --[[@as table<string, number>]]
                    local before = debitSample(bot, wep, class)
                    wep:ThrowGrenade(assert(arc.NADETHROWTYPE_NORMAL), 0)
                    local remaining = nativeRounds(bot, wep, class)
                    if remaining ~= 1 or not recorded or thrown ~= 1 or records ~= 1 then
                        print(string.format("[PW] ARC9 smoke %s: before[%s], event(%d)[%s], record(%d, %s)[%s]",
                            class, before, thrown, eventSample, records, tostring(recorded), recordSample))
                    end
                    expect({ thrown, records }).to.deepEqual({ 1, 1 })
                    expect(recorded).to.beTrue()
                    expect(remaining).to.equal(1)
                    expect(lib.Count(bot, "lethal")).to.equal(1)
                    expect(hook.Run("ARC9_HookP_BlockFire", wep)).to.beTrue()
                    timer.Simple(0.2, function()
                        expect(payloads).to.equal(1)
                        local projectile = state.projectile
                        expect(projectile ~= nil and IsValid(projectile)).to.beTrue()
                        if projectile == nil or not IsValid(projectile) then
                            done()
                            return
                        end
                        expect(projectile:GetClass()).to.equal(assert(expected[class]).projectile)
                        expect(projectile:GetOwner()).to.equal(bot)
                        expect(nativeRounds(bot, wep, class)).to.equal(1)
                        done()
                    end)
                end)
            end
        }
    }
}
