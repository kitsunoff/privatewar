-- T-3.7 TFA attachment unlock levels, the T-11.7 analogue (changes/planned/tfa-integration.md sections 5.6 and 8.3;
-- docs/api/progression.md "Automatic unlock levels"). Pure cases run on plain attachment tables and a fake adapter
-- without TFA Base (they need the addon privatewar-tfa); the live case needs TFA Base and a pack and is skipped with
-- one log line without them.

---Fails the case when a value is nil; returns it narrowed for the type checker.
---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.TfaLib
local function lib()
    return must(rawget(PW, "Tfa") --[[@as PW.TfaLib?]])
end

---@type table<string, boolean>
local logged = {}

---@param key string
---@param message string
---@return boolean
local function skipOnce(key, message)
    if not logged[key] then
        logged[key] = true
        print(message)
    end
    return true
end

---@return boolean
local function noAddon()
    if rawget(PW, "Tfa") ~= nil then return false end
    return skipOnce("addon",
        "[PW] TFA unlock cases SKIPPED: PW.Tfa is missing, the addon privatewar-tfa is not mounted")
end

---@return boolean
local function noTfa()
    if noAddon() then return true end
    if rawget(_G, "TFA") ~= nil then return false end
    return skipOnce("tfa", "[PW] TFA unlock live case SKIPPED: TFA Base is not installed (the global TFA is missing)")
end

---A base table of a rifle as the adapter builds it (stored fields with TFA defaults).
---@return table<string, any>
local function base()
    return {
        Primary = { Damage = 30, NumShots = 1, RPM = 800, ClipSize = 30, KickUp = 0.6, KickDown = 0.3,
            KickHorizontal = 0.3, Spread = 0.02, IronAccuracy = 0.005, Range = 10000 },
        IronSightTime = 0.3, RegularMoveSpeedMultiplier = 1, AimingDownSightsSpeedMultiplier = 0.8
    }
end

---A fake adapter for AutoUnlock.Run whose option stats come from TFA attachment tables through PW.Tfa._OptionStats.
---@param atts table<string, table>
---@return PW.Adapter
local function fakeAdapter(atts)
    local stats = { damageNear = 30, damageFar = 20, rangeNear = 10, rangeFar = 40, rpm = 800, recoil = 0.6,
        spread = 0.02, adsTime = 0.3, moveMult = 1, magazine = 30 }
    return {
        ClassName = "tfa",
        IsAvailable = function() return true end,
        Claims = function() return true end,
        ListWeapons = function() return {} end,
        GetBaseStats = function() return stats end,
        GetSlots = function(_, class)
            if class ~= "tfa_rifle" then return {} end
            return { { id = "2", name = "Muzzle", cosmetic = false } }
        end,
        GetOptions = function(_, class)
            if class ~= "tfa_rifle" then return {} end
            return { { id = "supp", name = "Suppressor", cosmetic = false },
                { id = "brake", name = "Brake", cosmetic = false }, { id = "comp", name = "Comp", cosmetic = false } }
        end,
        GetOptionStats = function(_, _, _, option) return lib()._OptionStats(atts[option], base(), nil) end,
        GetOptionSetKey = function() return lib()._OptionSetKey(atts) end
    } --[[@as PW.Adapter]]
end

---@param adapter PW.Adapter
---@return PW.AutoUnlockEnv
local function fakeEnv(adapter)
    ---@type table<string, string>
    local files = {}
    return {
        setting = function(id)
            if id == "progression.autounlock" then return true end
            if id == "progression.maxlevel" then return 55 end
            if id == "progression.maxweaponlevel" then return 30 end
            return nil
        end,
        adapterFor = function() return adapter end,
        call = function(target, method, ...)
            local fn = (target --[[@as table<string, any>]])[method]
            if isfunction(fn) then return fn(target, ...) end
            return nil
        end,
        read = function(path) return files[path] end,
        write = function(path, text) files[path] = text end,
        hash = function(text) return util.CRC(text) .. ":" .. #text end,
        clock = SysTime,
        log = function() end
    }
end

return {
    groupName = "PW TFA unlock levels",
    cases = {
        {
            name = "Unlock: option stats from absolute values and from functions; an erroring function is unknown",
            skip = noAddon,
            func = function()
                local supp = { WeaponTable = { Primary = {
                    Damage = function(_, stat) return stat * 0.95 end,
                    Spread = function(wep, stat)
                        expect(wep.Primary_TFA.Spread).to.equal(0.02)
                        return stat * 0.9
                    end,
                    RPM = 1000
                } } }
                local s = must(lib()._OptionStats(supp, base(), nil))
                expect(s.damage).to.aboutEqual(0.95)
                expect(s.spread).to.aboutEqual(0.9)
                expect(s.rpm).to.aboutEqual(1.25)
                local broken = { WeaponTable = { Primary = { Damage = function() error("broken stat") end,
                    Spread = function() return "fast" end, RPM = 800 } } }
                expect(lib()._OptionStats(broken, base(), nil)).to.beNil()
                local ads = must(lib()._OptionStats({ WeaponTable = { IronSightTime = 0.45,
                    RegularMoveSpeedMultiplier = 0.9 } }, base(), nil))
                expect(ads.adsTime).to.aboutEqual(1.5)
                expect(ads.moveSpeed).to.aboutEqual(0.9)
            end
        },
        {
            name = "Unlock: lower kicks give a recoil multiplier below 1; " ..
                "a larger ClipSize gives a positive magazineAdd",
            skip = noAddon,
            func = function()
                local grip = must(lib()._OptionStats({ WeaponTable = { Primary = {
                    KickUp = function(_, stat) return stat * 0.8 end, KickDown = 0.24, KickHorizontal = 0.24
                } } }, base(), nil))
                expect(grip.recoil).to.aboutEqual(0.8)
                expect(grip.recoil < 1).to.beTrue()
                local mag = must(lib()._OptionStats({ WeaponTable = { Primary = { ClipSize = 40 } } }, base(), nil))
                expect(mag.magazineAdd).to.equal(10)
                local drum = must(lib()._OptionStats({ WeaponTable = { Primary = {
                    ClipSize = function(_, stat) return stat + 20 end } } }, base(), nil))
                expect(drum.magazineAdd).to.equal(20)
            end
        },
        {
            name = "Unlock: an option without numeric stats returns nil and gets the middle level of its slot",
            skip = noAddon,
            func = function()
                expect(lib()._OptionStats({ WeaponTable = { Skin = 2, ViewModelElements = {} } }, base(), nil))
                    .to.beNil()
                expect(lib()._OptionStats({ WeaponTable = { IronSightsPosition = Vector(1, 2, 3) } }, base(), nil))
                    .to.beNil()
                expect(lib()._OptionStats({}, base(), nil)).to.beNil()
                expect(lib()._OptionStats(nil, base(), nil)).to.beNil()
                local auto = must(PW.AutoUnlock)
                local slot = { id = "1", options = {
                    { id = "a", stats = lib()._OptionStats({ WeaponTable = { Primary = { KickUp = 0.5 } } }, base()) },
                    { id = "c", stats = lib()._OptionStats({ WeaponTable = { Primary = { KickUp = 0.3 } } }, base()) },
                    { id = "sight", stats = lib()._OptionStats({ WeaponTable = { Skin = 1 } }, base()) }
                } }
                local res = auto._SlotLevels(slot, { damageNear = 30, rpm = 800, recoil = 0.6 },
                    table.Copy(auto.Weights), 30)
                expect(res.noStats).to.equal(1)
                expect(res.levels.sight).to.equal(math.floor((res.levels.a + res.levels.c) / 2 + 0.5))
            end
        },
        {
            name = "Unlock: AttachmentTableOverride of the weapon wins over the attachment's WeaponTable",
            skip = noAddon,
            func = function()
                local att = { WeaponTable = { Primary = { KickUp = 0.3, Spread = 0.01 } } }
                local plain = must(lib()._OptionStats(att, base(), nil))
                expect(plain.recoil).to.aboutEqual(0.5 ^ (1 / 3))
                expect(plain.spread).to.aboutEqual(0.5)
                local override = { Primary = { KickUp = 0.6 * 0.9 } }
                local over = must(lib()._OptionStats(att, base(), override))
                expect(over.recoil).to.aboutEqual(0.9 ^ (1 / 3))
                -- A path the override does not name still comes from the attachment.
                expect(over.spread).to.aboutEqual(0.5)
            end
        },
        {
            name = "Unlock: GetOptionSetKey is the count and CRC of the sorted TFA attachment ids",
            skip = noAddon,
            func = function()
                local key = lib()._OptionSetKey({ b = {}, a = {}, c = {} })
                expect(key).to.equal("3:" .. util.CRC("a\nb\nc"))
                expect(lib()._OptionSetKey({ c = {}, b = {}, a = {} })).to.equal(key)
                expect(lib()._OptionSetKey({ a = {} })).toNot.equal(key)
                expect(lib()._OptionSetKey({})).to.equal("0:" .. util.CRC(""))
                local tfa = rawget(_G, "TFA") --[[@as TFALib?]]
                local adapter = rawget(PW, "WeaponAdapters") ~= nil and PW.WeaponAdapters.Get("tfa") or nil
                if tfa ~= nil and adapter ~= nil then
                    expect(PW.Adapters.Call(adapter --[[@as PW.Adapter]], "GetOptionSetKey"))
                        .to.equal(lib()._OptionSetKey(tfa.Attachments.Atts))
                end
            end
        },
        {
            name = "Unlock: TFA weapons reach the autounlock candidates; " ..
                "attachment levels spread over 1..30 within a slot",
            skip = noTfa,
            func = function()
                local env = must(PW.AutoUnlock)._DefaultEnv()
                env.read = function() return nil end
                env.write = function() end
                local result = must(must(PW.AutoUnlock).Run(must(PW.Weapons), env).result)
                local count, spread = 0, false
                for class in pairs(result.weapons) do
                    if weapons.IsBasedOn(class, "tfa_gun_base") then count = count + 1 end
                end
                for class, levels in pairs(result.attachments) do
                    if weapons.IsBasedOn(class, "tfa_gun_base") then
                        local low, high = math.huge, -math.huge
                        for _, level in pairs(levels) do
                            expect(level >= 1 and level <= 30).to.beTrue()
                            low, high = math.min(low, level), math.max(high, level)
                        end
                        spread = spread or high > low
                    end
                end
                print(string.format("[PW] tfa: autounlock live: %d TFA weapons got levels, options %d (%d without " ..
                    "stats)", count, result.report.options, result.report.noStats))
                expect(count).to.beGreaterThan(0)
                expect(spread).to.beTrue()
            end
        },
        {
            name = "Unlock: a hand-curated Attachments Unlock beats the automatic TFA level",
            skip = noAddon,
            func = function()
                local atts = {
                    supp = { WeaponTable = { Primary = { KickUp = 0.5, Damage = 28 } } },
                    brake = { WeaponTable = { Primary = { KickUp = 0.4 } } },
                    comp = { WeaponTable = { Primary = { KickUp = 0.3, KickHorizontal = 0.2 } } }
                }
                local reg = PW.Registry.New("weapons", { log = function() end })
                reg.Register({ Category = "ar", Kind = "gun", Attachments = { supp = { Unlock = 29 } } }, "tfa_rifle")
                reg.Register({ Category = "ar", Kind = "gun" }, "tfa_other")
                reg.ResolveAll()
                local run = must(PW.AutoUnlock).Run(reg, fakeEnv(fakeAdapter(atts)))
                local result = must(run.result)
                local entry = must(reg.Get("tfa_rifle"))
                local registered = must(entry.Attachments) --[[@as table<string, table<string, any>>]]
                expect(registered.supp.Unlock).to.equal(29)
                expect(registered.brake.Unlock).to.equal(result.attachments.tfa_rifle.brake)
                expect(registered.comp.Unlock).to.equal(result.attachments.tfa_rifle.comp)
                expect(result.attachments.tfa_rifle.comp).toNot.equal(result.attachments.tfa_rifle.brake)
            end
        },
        {
            name = "Unlock: ids that cannot be unlock keys are counted",
            skip = noAddon,
            func = function()
                expect(lib()._CountUnkeyable({ "ins2_si_eotech", "am_magnum", "a.b:c-d" })).to.equal(0)
                expect(lib()._CountUnkeyable({ "bad id", "bad/id", "good", "émoji" })).to.equal(3)
                expect(lib()._CountUnkeyable({})).to.equal(0)
            end
        }
    }
}
