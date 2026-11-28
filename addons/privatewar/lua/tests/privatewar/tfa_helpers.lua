-- T-3.7 TFA integration, pure rules (changes/planned/tfa-integration.md sections 5 and 8.2; notes/33 sections 2 and
-- 3). Every case runs on plain data without TFA Base; they need only the addon privatewar-tfa (PW.Tfa) and are
-- skipped with one log line while it is not mounted.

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

local unmountedLogged = false

---@return boolean
local function noAddon()
    if rawget(PW, "Tfa") ~= nil then return false end
    if not unmountedLogged then
        unmountedLogged = true
        print("[PW] TFA helper cases SKIPPED: PW.Tfa is missing, the addon privatewar-tfa is not mounted " ..
            "(a newly deployed addon folder loads after the next game start)")
    end
    return true
end

---A registry of attachments: plain ids get a functional WeaponTable, ids listed in visual a skin-only one.
---@param ids string[]
---@param visual? table<string, boolean>
---@return table<string, table>
local function registry(ids, visual)
    ---@type table<string, table>
    local out = {}
    for _, id in ipairs(ids) do
        out[id] = visual ~= nil and visual[id] and { WeaponTable = { Skin = 1 } }
            or { WeaponTable = { Primary = { Spread = 0.01 } } }
    end
    return out
end

---@param slots PW.TfaSlot[]
---@param id string
---@return PW.TfaSlot?
local function slotById(slots, id)
    for _, slot in ipairs(slots) do
        if slot.id == id then return slot end
    end
    return nil
end

---@param fields table<string, any>
---@return string
local function typeOf(fields)
    return lib()._TypeOf(fields)
end

return {
    groupName = "PW TFA helpers",
    cases = {
        {
            name = "Helpers: TFA weapon types map to PW categories, kinds and slots",
            skip = noAddon,
            func = function()
                ---@param fields table<string, any>
                ---@return PW.WeaponInfo
                local function info(fields)
                    fields.ClassName = fields.ClassName or "tfa_x"
                    return lib()._InfoFrom(fields)
                end
                local rifle = info({ Type = "Rifle", PrintName = "MK18" })
                expect(rifle.kind).to.equal("gun")
                expect(rifle.category).to.equal("ar")
                expect(rifle.slot).to.equal(1)
                expect(rifle.name).to.equal("MK18")
                expect(info({ Type = "Carbine" }).category).to.equal("ar")
                expect(info({ Type = "Assault Rifle" }).category).to.equal("ar")
                expect(info({ Type = "Submachine Gun" }).category).to.equal("smg")
                expect(info({ Type = "Handgun" }).slot).to.equal(2)
                local pistol = info({ Type = "Pistol" })
                expect(pistol.category).to.equal("pistol")
                expect(pistol.slot).to.equal(2)
                expect(info({ Type = "machine pistol" }).slot).to.equal(2)
                expect(info({ Type = "Revolver" }).category).to.equal("pistol")
                expect(info({ Type = "Dual Guns" }).category).to.equal("pistol")
                expect(info({ Type = "Sub-Machine Gun" }).category).to.equal("smg")
                expect(info({ Type = "Dual Sub-Machine Guns" }).category).to.equal("smg")
                expect(info({ Type = "Light Machine Gun" }).category).to.equal("lmg")
                expect(info({ Type = "Shotgun" }).category).to.equal("shotgun")
                expect(info({ Type = "Designated Marksman Rifle" }).category).to.equal("sniper")
                expect(info({ Type = "SNIPER RIFLE" }).category).to.equal("sniper")
                local launcher = info({ Type = "Launcher" })
                expect(launcher.kind).to.equal("launcher")
                expect(launcher.category).to.equal("special")
                expect(launcher.slot).to.equal(1)
                expect(info({ Type = "Bow" }).category).to.equal("special")
                local nade = info({ Type = "Grenade", IsGrenade = true })
                expect(nade.kind).to.equal("throwable")
                expect(nade.category).to.beNil()
                expect(nade.slot).to.equal(3)
                local knife = info({ Type = "Melee", IsMelee = true })
                expect(knife.kind).to.equal("melee")
                expect(knife.category).to.beNil()
                expect(knife.slot).to.equal(3)
                local other = info({ Type = "Weapon", ClassName = "tfa_other" })
                expect(other.category).to.beNil()
                expect(other.name).to.equal("tfa_other")
            end
        },
        {
            name = "Helpers: the type rules follow TFA autodetection order",
            skip = noAddon,
            func = function()
                expect(typeOf({ Type = "Rifle", Primary = { Ammo = "buckshot" } })).to.equal("Rifle")
                expect(typeOf({ Primary = { Projectile = "ent", Ammo = "buckshot" } })).to.equal("Launcher")
                expect(typeOf({ IsGrenade = true, Primary = { Projectile = "ent" } })).to.equal("Grenade")
                expect(typeOf({ HoldType = "pistol", Primary = { Ammo = "buckshot" } })).to.equal("Shotgun")
                expect(typeOf({ Primary = { Ammo = "pistol" } })).to.equal("Pistol")
                expect(typeOf({ Primary = { Ammo = "pistol", Automatic = true } })).to.equal("Sub-Machine Gun")
                expect(typeOf({ Primary = { Ammo = "357" } })).to.equal("Revolver")
                expect(typeOf({ Scoped = true, Primary = { Ammo = "ar2", RPM = 50 } })).to.equal("Sniper Rifle")
                expect(typeOf({ Scoped = true, Primary = { Ammo = "ar2", RPM = 300 } }))
                    .to.equal("Designated Marksman Rifle")
                expect(typeOf({ Primary = { Ammo = "SniperPenetratedRound", RPM = 300 } })).to.equal("Sniper Rifle")
                expect(typeOf({ HoldType = "pistol", Primary = { Ammo = "smg1", Automatic = true } }))
                    .to.equal("Machine Pistol")
                expect(typeOf({ HoldType = "pistol", Primary = { Ammo = "smg1" } })).to.equal("Pistol")
                expect(typeOf({ HoldType = "duel", Primary = { Ammo = "smg1" } })).to.equal("Dual Pistols")
                expect(typeOf({ Primary = { Ammo = "ar2", ClipSize = 100 } })).to.equal("Light Machine Gun")
                expect(typeOf({ HoldType = "smg", Primary = { Ammo = "ar2", ClipSize = 30 } })).to.equal("Carbine")
                expect(typeOf({ HoldType = "ar2", Primary = { Ammo = "ar2", ClipSize = 30 } })).to.equal("Rifle")
                expect(typeOf({ Primary = { Ammo = "smg1" } })).to.equal("Sub-Machine Gun")
                expect(typeOf({ IsMelee = true })).to.equal("Melee")
                expect(typeOf({ IsBow = true })).to.equal("Bow")
                expect(typeOf({})).to.equal("Weapon")
            end
        },
        {
            name = "Helpers: only numeric categories with registered options become slots; " ..
                "string categories are counted",
            skip = noAddon,
            func = function()
                local reg = registry({ "si_a", "si_b", "br_supp", "skin_gold" }, { skin_gold = true })
                local attachments = {
                    [3] = { atts = { "br_supp", "missing" }, sel = 1 },
                    [1] = { atts = { "missing_sight", "si_a", "si_b" }, sel = "si_b" },
                    [2] = { atts = { "missing" } },
                    [5] = { atts = { "skin_gold" }, hidden = true, default = "skin_gold" },
                    [256] = { atts = { "si_a" } },
                    muzzle = { atts = { "br_supp" } },
                    tip = { atts = { "si_a" } },
                    BaseClass = {}
                }
                local slots, skipped = lib()._SlotsOf(attachments, reg)
                expect(skipped).to.equal(3)
                expect(#slots).to.equal(3)
                expect(slots[1].id).to.equal("1")
                expect(slots[2].id).to.equal("3")
                expect(slots[3].id).to.equal("5")
                expect(table.concat(slots[1].options, " ")).to.equal("si_a si_b")
                expect(slots[1].default).to.equal("si_b")
                expect(slots[1].cosmetic).to.beFalse()
                expect(slots[1].hidden).to.beFalse()
                expect(slots[2].default).to.equal("br_supp")
                expect(slots[3].hidden).to.beTrue()
                expect(slots[3].cosmetic).to.beTrue()
                expect(slots[3].default).to.equal("skin_gold")
                expect(slotById(slots, "2")).to.beNil()
                local none, zero = lib()._SlotsOf({}, reg)
                expect(#none).to.equal(0)
                expect(zero).to.equal(0)
                expect(#lib()._SlotsOf(nil, reg)).to.equal(0)
            end
        },
        {
            name = "Helpers: slot names come from option ids, else Slot N",
            skip = noAddon,
            func = function()
                expect(lib()._SlotName({ "ins2_si_eotech" }, 1)).to.equal("Optic")
                expect(lib()._SlotName({ "iw3_att_grenade", "iw3_att_reflex" }, 1)).to.equal("Optic")
                expect(lib()._SlotName({ "iw3_att_silencer" }, 1)).to.equal("Muzzle")
                expect(lib()._SlotName({ "iw3_att_light", "iw3_att_laser" }, 2)).to.equal("Laser")
                expect(lib()._SlotName({ "iw3_camo_blue" }, 3)).to.equal("Camo")
                expect(lib()._SlotName({ "ins2_br_supp" }, 2)).to.equal("Muzzle")
                expect(lib()._SlotName({ "ins2_fg_grip" }, 3)).to.equal("Grip")
                expect(lib()._SlotName({ "ins2_ub_laser" }, 4)).to.equal("Laser")
                expect(lib()._SlotName({ "ins2_mag_ext_rifle_30rd" }, 5)).to.equal("Magazine")
                expect(lib()._SlotName({ "am_magnum", "am_match" }, 6)).to.equal("Ammo")
                expect(lib()._SlotName({ "ins2_gp25" }, 7)).to.equal("Slot 7")
                expect(lib()._SlotName({ "ins2_gp25", "ins2_gl_m203" }, 7)).to.equal("Underbarrel")
                expect(lib()._SlotName({ "ump45_reskin_tan" }, 8)).to.equal("Camo")
                expect(lib()._SlotName({ "xyz" }, 9)).to.equal("Slot 9")
                expect(lib()._SlotName({}, 10)).to.equal("Slot 10")
            end
        },
        {
            name = "Helpers: an attachment that changes only visual keys is cosmetic; a sight is not",
            skip = noAddon,
            func = function()
                expect(lib()._IsCosmeticAtt({ WeaponTable = { Skin = 2 } })).to.beTrue()
                expect(lib()._IsCosmeticAtt({ WeaponTable = { MaterialTable_V = {}, Bodygroups_W = {} } })).to.beTrue()
                expect(lib()._IsCosmeticAtt({ WeaponTable = { ViewModelElements = {}, Skin = 1 } })).to.beTrue()
                expect(lib()._IsCosmeticAtt({ WeaponTable = { ViewModelElements = {},
                    IronSightsPosition = Vector(1, 2, 3) } })).to.beFalse()
                expect(lib()._IsCosmeticAtt({ WeaponTable = { Primary = { Damage = 2 }, Skin = 1 } })).to.beFalse()
                expect(lib()._IsCosmeticAtt({ WeaponTable = {} })).to.beFalse()
                expect(lib()._IsCosmeticAtt({})).to.beFalse()
                expect(lib()._IsCosmeticAtt(nil)).to.beFalse()
            end
        },
        {
            name = "Helpers: the effective build fills unnamed slots with class defaults and keeps false",
            skip = noAddon,
            func = function()
                ---@type PW.TfaSlot[]
                local slots = {
                    { id = "1", cat = 1, name = "Optic", options = { "a", "b" }, cosmetic = false, hidden = false,
                        default = "a" },
                    { id = "2", cat = 2, name = "Muzzle", options = { "c" }, cosmetic = false, hidden = false },
                    { id = "4", cat = 4, name = "Laser", options = { "d" }, cosmetic = false, hidden = false,
                        default = "d" },
                    { id = "6", cat = 6, name = "Camo", options = { "e" }, cosmetic = true, hidden = true,
                        default = "e" }
                }
                local effective = lib()._EffectiveBuild(slots, { ["1"] = "b", ["4"] = false, ["6"] = false })
                expect(effective[1]).to.equal("b")
                expect(effective[2]).to.beFalse()
                expect(effective[4]).to.beFalse()
                expect(effective[6]).to.equal("e")
                local defaults = lib()._EffectiveBuild(slots, {})
                expect(defaults[1]).to.equal("a")
                expect(defaults[4]).to.equal("d")
                expect(table.Count(defaults)).to.equal(4)
            end
        },
        {
            name = "Helpers: Validate rejects unknown slots, unknown options, exclusions and missing dependencies",
            skip = noAddon,
            func = function()
                ---@type PW.TfaSlot[]
                local slots = {
                    { id = "1", cat = 1, name = "Optic", options = { "sight", "scope" }, cosmetic = false,
                        hidden = false },
                    { id = "2", cat = 2, name = "Muzzle", options = { "supp", "brake" }, cosmetic = false,
                        hidden = false },
                    { id = "3", cat = 3, name = "Laser", options = { "laser", "light" }, cosmetic = false,
                        hidden = false },
                    { id = "4", cat = 4, name = "Slot 4", options = { "rail", "mount" }, cosmetic = false,
                        hidden = false, default = "rail" },
                    { id = "9", cat = 9, name = "Camo", options = { "tan" }, cosmetic = true, hidden = true,
                        default = "tan" }
                }
                local excl = { scope = { "supp" } }
                local deps = { laser = "rail", light = { "sight", "scope", type = "AND" }, brake = { "sight", "x" } }
                local clean, rejected = lib()._ValidateBuild(slots, { ["1"] = "scope", ["2"] = "supp", ["3"] = "laser",
                    ["7"] = "x", ["9"] = "tan" }, deps, excl)
                expect(clean["1"]).to.equal("scope")
                expect(rejected["2"]).to.equal("excluded")
                expect(clean["3"]).to.equal("laser")
                expect(rejected["7"]).to.equal("unknown_slot")
                expect(rejected["9"]).to.equal("unknown_slot")
                -- The exclusion is symmetric; the slot processed later (ascending) is the one rejected.
                local _, symmetric = lib()._ValidateBuild(slots, { ["1"] = "sight", ["2"] = "supp" },
                    deps, { supp = { "sight" } })
                expect(symmetric["2"]).to.equal("excluded")
                local c2, r2 = lib()._ValidateBuild(slots, { ["1"] = "nope", ["2"] = "brake", ["3"] = "light",
                    ["4"] = false }, deps, excl)
                expect(r2["1"]).to.equal("unknown_option")
                expect(r2["2"]).to.equal("missing_dependency")
                expect(r2["3"]).to.equal("missing_dependency")
                expect(c2["4"]).to.beFalse()
                -- The kept class default satisfies a dependency; clearing it does not.
                local _, r3 = lib()._ValidateBuild(slots, { ["3"] = "laser", ["4"] = false }, deps, excl)
                expect(r3["3"]).to.equal("missing_dependency")
                local c4 = lib()._ValidateBuild(slots, { ["1"] = "sight", ["2"] = "brake", ["3"] = "light" }, deps, nil)
                expect(c4["2"]).to.equal("brake")
                expect(c4["3"]).to.beNil()
            end
        },
        {
            name = "Helpers: the lock answers false only when locked, not applying and not pending",
            skip = noAddon,
            func = function()
                expect(lib()._LockAnswer(true, nil, nil)).to.beFalse()
                expect(lib()._LockAnswer(true, false, false)).to.beFalse()
                expect(lib()._LockAnswer(true, true, nil)).to.beNil()
                expect(lib()._LockAnswer(true, nil, true)).to.beNil()
                expect(lib()._LockAnswer(false, nil, nil)).to.beNil()
                expect(lib()._LockAnswer(false, true, true)).to.beNil()
            end
        },
        {
            name = "Helpers: fire info from TFA fire mode names (auto, semi, burst, safe)",
            skip = noAddon,
            func = function()
                local auto = lib()._FireInfo("Automatic", 3, 800)
                expect(auto.kind).to.equal("auto")
                expect(auto.burst).to.equal(1)
                expect(auto.rpm).to.equal(800)
                expect(auto.adsKey).to.equal(IN_ATTACK2)
                expect(lib()._FireInfo("Semi", 3, 400).kind).to.equal("semi")
                expect(lib()._FireInfo("Single", 3, 400).kind).to.equal("semi")
                local burst = lib()._FireInfo("3Burst", 3, 900)
                expect(burst.kind).to.equal("burst")
                expect(burst.burst).to.equal(3)
                expect(lib()._FireInfo("2Burst", nil, 900).burst).to.equal(2)
                expect(lib()._FireInfo("Safe", 3, 900).kind).to.equal("safe")
                expect(lib()._FireInfo(nil, nil, nil).rpm).to.equal(600)
            end
        },
        {
            name = "Helpers: input rules use the reload tap unless legacy reloads are on",
            skip = noAddon,
            func = function()
                local rules = lib()._InputRules(true, false)
                expect(rules.reloadTap).to.beTrue()
                expect(rules.reloadTapMax).to.equal(0.3)
                expect(rules.releaseBetweenShots).to.beFalse()
                expect(rules.forbidWithAttack).to.equal(IN_USE)
                expect(rules.forbidWithReload).to.equal(IN_USE)
                expect(rules.noSprintWhileFiring).to.beTrue()
                expect(rules.sprintToFire).to.equal(0.31)
                expect(rules.reselectEveryTick).to.beTrue()
                local legacy = lib()._InputRules(false, true)
                expect(legacy.reloadTap).to.beFalse()
                expect(legacy.releaseBetweenShots).to.beTrue()
            end
        },
        {
            name = "Helpers: the clip after Apply follows the new capacity only when it was full",
            skip = noAddon,
            func = function()
                expect(lib()._ClipAfterApply(30, 30, 40)).to.equal(40)
                expect(lib()._ClipAfterApply(30, 30, 20)).to.equal(20)
                expect(lib()._ClipAfterApply(12, 30, 40)).to.equal(12)
                expect(lib()._ClipAfterApply(25, 30, 20)).to.equal(20)
                expect(lib()._ClipAfterApply(0, 30, 40)).to.equal(0)
            end
        },
        {
            name = "Helpers: range from a meters LUT, a hammer LUT, legacy Range and none",
            skip = noAddon,
            func = function()
                local metres = { units = "meters", lut = { { range = 0, damage = 1 }, { range = 20, damage = 1 },
                    { range = 60, damage = 0.6 }, { range = 100, damage = 0.5 } } }
                local near, far, damage = lib()._RangeOf({ RangeFalloffLUT = metres }, 0.5)
                expect(near).to.equal(20)
                expect(far).to.equal(100)
                expect(damage).to.equal(0.5)
                local hammer = { units = "hammer", lut = { { range = 1000, damage = 0.8 },
                    { range = 4000, damage = 0.4 } } }
                local hNear, hFar, hDamage = lib()._RangeOf({ RangeFalloffLUT = hammer }, 0.5)
                expect(hNear).to.equal(0)
                expect(hFar).to.aboutEqual(4000 * 0.0254)
                expect(hDamage).to.equal(0.4)
                local lNear, lFar, lDamage = lib()._RangeOf({ Range = 10000, RangeFalloff = 0.8 }, 0.3)
                expect(lNear).to.aboutEqual(10000 * 0.8 * 0.0254)
                expect(lFar).to.aboutEqual(10000 * 0.0254)
                expect(lDamage).to.aboutEqual(0.7)
                local mNear, mFar = lib()._RangeOf({ MinRangeStartFalloff = 20, MaxFalloff = 10, FalloffByMeter = 0.5,
                    Damage = 40 }, 0.5)
                expect(mNear).to.equal(20)
                expect(mFar).to.equal(40)
                local none = lib()._RangeOf({}, 0.5)
                expect(none).to.beNil()
                local stats = lib()._StatsFrom({ Primary = { Damage = 10, NumShots = 8, RPM = 70, ClipSize = 6.5,
                    KickUp = 1, KickDown = 0.5, KickHorizontal = 0.4, Spread = 0.05, RangeFalloffLUT = metres } }, 0.5)
                expect(stats.damageNear).to.equal(80)
                expect(stats.damageFar).to.equal(40)
                expect(stats.pellets).to.equal(8)
                expect(stats.magazine).to.equal(6)
                expect(stats.adsTime).to.equal(0.3)
                expect(stats.moveMult).to.equal(1)
                expect(stats.recoil).to.aboutEqual(0.95)
                expect(stats.sprintToFire).to.beNil()
                local auto = lib()._StatsFrom({ Primary = { Damage = -1, Delay = 0.1 } }, 0.5)
                expect(auto.damageNear).to.beNil()
                expect(auto.rpm).to.aboutEqual(600)
                expect(auto.rangeNear).to.beNil()
            end
        },
        {
            name = "Helpers: read-back reports the selected id or false per slot",
            skip = noAddon,
            func = function()
                local attachments = {
                    [1] = { atts = { "a", "b" }, sel = 2 },
                    [2] = { atts = { "c" } },
                    [3] = { atts = { "d" }, sel = "d" },
                    [4] = { atts = { "e" }, sel = 0 }
                }
                local read = lib()._ReadBuild(attachments, { ["1"] = "a", ["2"] = "c", ["3"] = false, ["4"] = "e",
                    ["9"] = "z", tip = "a" })
                expect(read["1"]).to.equal("b")
                expect(read["2"]).to.beFalse()
                expect(read["3"]).to.equal("d")
                expect(read["4"]).to.beFalse()
                expect(read["9"]).to.beFalse()
                expect(read.tip).to.beFalse()
                expect(table.Count(read)).to.equal(6)
                expect(next(lib()._ReadBuild(nil, {}))).to.beNil()
            end
        }
    }
}
