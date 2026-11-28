-- T-3.8 MW Base integration addon (TASKS.md, "Mandatory test cases" T-3.6 to T-3.8;
-- changes/planned/mwbase-integration.md sections 5 and 8.1; notes/29). The helper cases are pure and need only the
-- addon privatewar-mwbase. In-game cases need MW Base and at least the Assault Rifles pack: without MW Base they are
-- skipped with one log line, never passed silently.

---Fails the case when a value is nil; returns it narrowed for the type checker.
---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.MwBaseLib
local function lib()
    return must(rawget(PW, "MwBase") --[[@as PW.MwBaseLib?]])
end

---@type table<string, boolean>
local logged = {}

---Skip rule of the pure cases: the addon privatewar-mwbase must be mounted. Logs the reason once.
---@return boolean
local function noAddon()
    if rawget(PW, "MwBase") ~= nil then return false end
    if not logged.addon then
        logged.addon = true
        print("[PW] MW Base helper cases SKIPPED: PW.MwBase is missing, the addon privatewar-mwbase is not mounted")
    end
    return true
end

---@param a number?
---@param b number
---@return boolean
local function near(a, b)
    return a ~= nil and math.abs(a - b) < 1e-6
end

---A small MW-shaped weapon table for the pure helpers.
---@return table<string, any>
local function fakeSwep()
    return {
        ClassName = "mg_fake_ar",
        PrintName = "Fake AR",
        SubCategory = "Assault Rifles",
        Primary = { RPM = 600, ClipSize = 30.5, Automatic = true, BurstRounds = 1 },
        Bullet = { Damage = { 30, 20 }, DropOffStartRange = 10, EffectiveRange = 40, NumBullets = 1 },
        Recoil = { Vertical = { 1, 3 }, Horizontal = { -2, 1 } },
        Cone = { Hip = 2, Ads = 0.5 },
        Animations = {
            Ads_In = { Fps = 60, Length = 0.6 },
            Sprint_Out = { Fps = 30, Length = 0.3 },
            Reload = { Fps = 30, Length = 2 }
        }
    }
end

return {
    groupName = "PW MW Base integration",
    cases = {
        {
            name = "Helpers: SubCategory maps to categories; launchers and melee get their kinds and slots",
            skip = noAddon,
            func = function()
                local categories = lib().Categories
                expect(categories["assault rifles"]).to.equal("ar")
                expect(categories["submachine guns"]).to.equal("smg")
                expect(categories["shotguns"]).to.equal("shotgun")
                expect(categories["sniper rifles"]).to.equal("sniper")
                expect(categories["marksman rifles"]).to.equal("sniper")
                expect(categories["light machine guns"]).to.equal("lmg")
                expect(categories["lightmachine guns"]).to.equal("lmg")
                expect(categories["pistols"]).to.equal("pistol")
                expect(categories["launchers"]).to.equal("special")
                expect(table.Count(categories)).to.equal(9)
                local ar = lib()._InfoFrom(fakeSwep())
                expect(ar).to.deepEqual({ class = "mg_fake_ar", name = "Fake AR", kind = "gun", category = "ar",
                    slot = 1 })
                local pistol = lib()._InfoFrom({ ClassName = "mg_p", SubCategory = "PISTOLS" })
                expect(pistol.category).to.equal("pistol")
                expect(pistol.slot).to.equal(2)
                expect(pistol.name).to.equal("mg_p")
                local launcher = lib()._InfoFrom({ ClassName = "mg_l", SubCategory = "Launchers",
                    UseLauncherLogic = true })
                expect(launcher.kind).to.equal("launcher")
                expect(launcher.category).to.equal("special")
                expect(launcher.slot).to.equal(1)
                expect(lib()._InfoFrom({ ClassName = "mg_e", Explosive = {} }).kind).to.equal("launcher")
                local melee = lib()._InfoFrom({ ClassName = "mg_m", SubCategory = "Melee" })
                expect(melee.kind).to.equal("melee")
                expect(melee.slot).to.equal(3)
                expect(melee.category).to.beNil()
                -- A SubCategory outside the table (the installed "Specials") gets no category, never a guess.
                local special = lib()._InfoFrom({ ClassName = "mg_s", SubCategory = "Specials" })
                expect(special.category).to.beNil()
                expect(special.kind).to.equal("gun")
            end
        },
        {
            name = "Helpers: animation length is case-insensitive and merges Base animations",
            skip = noAddon,
            func = function()
                local animations = {
                    Reload = { Fps = 30, Length = 2 },
                    reload_empty = { Base = "Reload", Length = 3 },
                    Ads_In = { Fps = 60, Length = 0.6 },
                    Broken = { Fps = "x", Length = 1 }
                }
                expect(near(lib()._AnimLength(animations, "RELOAD"), 2)).to.beTrue()
                expect(near(lib()._AnimLength(animations, "Reload_Empty"), 3)).to.beTrue()
                expect(near(lib()._AnimLength(animations, "ads_in"), 0.3)).to.beTrue()
                expect(lib()._AnimLength(animations, "Missing")).to.beNil()
                expect(lib()._AnimLength(animations, "Broken")).to.beNil()
                expect(lib()._AnimLength(nil, "Reload")).to.beNil()
                -- The merge copies: the base animation itself is unchanged.
                expect(animations.Reload.Length).to.equal(2)
            end
        },
        {
            name = "Helpers: stats read damage per trigger pull, ranges in metres and timings from animations",
            skip = noAddon,
            func = function()
                local stats = lib()._StatsFrom(fakeSwep())
                expect(stats.damageNear).to.equal(30)
                expect(stats.damageFar).to.equal(20)
                expect(stats.rangeNear).to.equal(10)
                expect(stats.rangeFar).to.equal(50)
                expect(stats.rpm).to.equal(600)
                expect(stats.magazine).to.equal(30)
                expect(near(stats.adsTime, 0.3)).to.beTrue()
                expect(stats.pellets).to.equal(1)
                expect(stats.recoil).to.equal(2)
                expect(stats.spread).to.equal(2)
                expect(near(stats.sprintToFire, 0.3)).to.beTrue()
                expect(stats.moveMult).to.beNil()
                -- A shotgun's damage is already per trigger pull: not multiplied by the pellets.
                local shotgun = fakeSwep()
                shotgun.Bullet.NumBullets = 8
                expect(lib()._StatsFrom(shotgun).damageNear).to.equal(30)
                expect(lib()._StatsFrom(shotgun).pellets).to.equal(8)
                -- No fall-off start reads as 0; non-number inputs give nil for their field only.
                local odd = fakeSwep()
                local oddBullet = odd.Bullet --[[@as table<string, any>]]
                local oddPrimary = odd.Primary --[[@as table<string, any>]]
                oddBullet.DropOffStartRange = nil
                oddBullet.EffectiveRange = "far"
                oddPrimary.RPM = nil
                odd.Recoil = nil
                local partial = lib()._StatsFrom(odd)
                expect(partial.rangeNear).to.equal(0)
                expect(partial.rangeFar).to.beNil()
                expect(partial.rpm).to.beNil()
                expect(partial.recoil).to.beNil()
                expect(partial.damageNear).to.equal(30)
                expect(lib()._StatsFrom({})).to.deepEqual({})
            end
        },
        {
            name = "Helpers: option stats are ratios of the changed copy and omit unchanged fields",
            skip = noAddon,
            func = function()
                local base = fakeSwep()
                expect(lib()._OptionStats(base, table.Copy(base))).to.beNil()
                local changed = table.Copy(base) --[[@as table<string, any>]]
                changed.Bullet.Damage = { 45, 30 }
                changed.Bullet.EffectiveRange = 90
                changed.Primary.ClipSize = 40.5
                changed.Cone.Hip = 1
                changed.Cone.Ads = 1
                changed.Animations.Reload = { Fps = 30, Length = 1 }
                local stats = must(lib()._OptionStats(base, changed))
                expect(near(stats.damage, 1.5)).to.beTrue()
                expect(near(stats.range, 2)).to.beTrue()
                expect(stats.magazineAdd).to.equal(10)
                expect(near(stats.spread, 0.5 * 2 ^ 0.5)).to.beTrue()
                expect(near(stats.reloadTime, 0.5)).to.beTrue()
                expect(stats.rpm).to.beNil()
                expect(stats.recoil).to.beNil()
                expect(stats.adsTime).to.beNil()
                expect(stats.sprintToFire).to.beNil()
                local faster = table.Copy(base) --[[@as table<string, any>]]
                faster.Primary.RPM = 900
                faster.Recoil.Vertical = { 0.5, 1.5 }
                faster.Animations.Ads_In = { Fps = 60, Length = 0.3 }
                faster.Animations.Sprint_Out = { Fps = 30, Length = 0.6 }
                expect(lib()._OptionStats(base, faster)).to.deepEqual({ rpm = 1.5, recoil = 0.5, adsTime = 0.5,
                    sprintToFire = 2 })
            end
        },
        {
            name = "Helpers: fire kind and input rules follow Automatic, BurstRounds, Lowered and UseLauncherLogic",
            skip = noAddon,
            func = function()
                expect(lib()._FireKind({ lowered = false }, { Automatic = true, BurstRounds = 1 })).to.equal("auto")
                expect(lib()._FireKind({ lowered = false }, { Automatic = false, BurstRounds = 3 })).to.equal("burst")
                expect(lib()._FireKind({ lowered = false }, { Automatic = false })).to.equal("semi")
                expect(lib()._FireKind({ lowered = true }, { Automatic = true })).to.equal("safe")
                local auto = lib()._BotRules(fakeSwep())
                expect(auto.releaseBetweenShots).to.beFalse()
                expect(auto.reloadTap).to.beFalse()
                expect(auto.reloadTapMax).to.equal(0.3)
                expect(auto.forbidWithAttack).to.equal(IN_USE)
                expect(auto.forbidWithReload).to.equal(IN_USE)
                expect(auto.noSprintWhileFiring).to.beTrue()
                expect(near(auto.sprintToFire, 0.3)).to.beTrue()
                expect(auto.reselectEveryTick).to.beTrue()
                local burst = fakeSwep()
                burst.Primary.BurstRounds = 3
                expect(lib()._BotRules(burst).releaseBetweenShots).to.beTrue()
                local semi = fakeSwep()
                semi.Primary.Automatic = false
                local semiAnimations = semi.Animations --[[@as table<string, any>]]
                semiAnimations.Sprint_Out = nil
                expect(lib()._BotRules(semi).releaseBetweenShots).to.beTrue()
                expect(lib()._BotRules(semi).sprintToFire).to.equal(0.25)
                -- GetFireInfo of the adapter on a weapon-shaped table: the ADS key follows UseLauncherLogic.
                local registry = rawget(PW, "WeaponAdapters") --[[@as PW.Registry?]]
                local adapter = registry ~= nil and registry.Get("mwbase") or nil
                if adapter == nil or not SERVER then return end
                ---@param flags table<string, boolean>
                ---@param swep table<string, any>
                ---@return table<string, any>
                local function weapon(flags, swep)
                    swep.HasFlag = function(_, name) return flags[name] == true end
                    return swep
                end
                local info = PW.Adapters.Call(adapter --[[@as PW.Adapter]], "GetFireInfo",
                    weapon({}, fakeSwep())) --[[@as PW.FireInfo]]
                expect(info).to.deepEqual({ kind = "auto", burst = 1, rpm = 600, adsKey = IN_ATTACK2 })
                local launcher = fakeSwep()
                launcher.UseLauncherLogic = true
                launcher.Primary.BurstRounds = 3
                launcher.Primary.Automatic = false
                launcher.Projectile = { Speed = 3000, Gravity = 8 }
                info = PW.Adapters.Call(adapter --[[@as PW.Adapter]], "GetFireInfo",
                    weapon({ Lowered = true }, launcher)) --[[@as PW.FireInfo]]
                expect(info).to.deepEqual({ kind = "safe", burst = 3, rpm = 600, adsKey = IN_ATTACK,
                    projectileSpeed = 3000, projectileGravity = 8 })
            end
        }
    }
}
