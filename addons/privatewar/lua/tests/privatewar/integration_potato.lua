-- Read the same adapter inputs as the real profile pass without requiring a specific Workshop pack.
---@param stub fun(tbl: table, key: string): GLuaTest_Stub
---@param id string
---@param entries table[]
local function catalogue(stub, id, entries)
    stub(assert(PW.WeaponAdapters.Get(id)), "ListWeapons").with(function() return entries end)
end

---@param id string
---@return PW.PotatoProfile[]
local function profiles(id)
    local adapter = assert(PW.WeaponAdapters.Get(id)) --[[@as PW.Adapter]]
    return assert(adapter.ListPotatoWeapons)(adapter)
end

---@param id string
---@param source string
---@return PW.PotatoProfile
local function profile(id, source)
    for _, row in ipairs(profiles(id)) do if row.source == source then return row end end
    error("profile not found: " .. source)
end

return {
    groupName = "PW Potato Guns: integration profiles",
    cases = {
        {
            name = "ARC9 uses a CS:S model, not its damage, sound, capacity or rate",
            skip = function() return PW.WeaponAdapters.Get("arc9") == nil end,
            func = function()
                catalogue(stub, "arc9", { { class = "arc9_go_ak47", kind = "gun", category = "ar" } })
                stub(weapons, "GetStored").with(function(class)
                    if class ~= "arc9_go_ak47" then return end
                    return { Spawnable = true, PrintName = "AK", Ammo = "AR2", ClipSize = 28, Num = 2,
                        RPM = 639, DamageMax = 38, DamageMin = 17, RangeMin = 40, RangeMax = 1100,
                        ShootSound = "Test.Arc9", Firemodes = { { Mode = -1 } } }
                end)
                local row = profile("arc9", "arc9_go_ak47")
                expect(row.world).to.equal("models/weapons/w_rif_ak47.mdl")
                expect(row.near).to.equal(38)
                expect(row.far).to.equal(17)
                expect(row.pellets).to.equal(2)
                expect(row.magazine).to.equal(28)
                expect(row.rpm).to.equal(639)
                expect(row.sound).to.equal("Test.Arc9")
            end
        },
        {
            name = "MW uses CS:S and converts source metres to Hammer units without scaling pellet damage",
            skip = function() return PW.WeaponAdapters.Get("mwbase") == nil end,
            func = function()
                catalogue(stub, "mwbase", { { class = "mg_mpapa7", kind = "gun", category = "smg" } })
                stub(weapons, "GetStored").with(function(class)
                    if class ~= "mg_mpapa7" then return end
                    return { Spawnable = true, PrintName = "MP7", Firemodes = { { Name = "Full Auto" } },
                        Primary = { Ammo = "SMG1", ClipSize = 40, RPM = 950, Sound = "weap_mpapa7_fire_plr_lfe" },
                        Bullet = { Damage = { 22, 12 }, NumBullets = 1,
                            DropOffStartRange = 25.4, EffectiveRange = 50.8 } }
                end)
                local row = profile("mwbase", "mg_mpapa7")
                expect(row.world).to.equal("models/weapons/w_smg_mp5.mdl")
                expect(row.sound).to.equal("weap_mpapa7_fire_plr_lfe")
                expect(row.automatic).to.beTrue()
                expect(row.rpm).to.equal(950)
                expect(row.magazine).to.equal(40)
                expect(row.near).to.equal(22)
                expect(row.far).to.equal(12)
                expect(math.Round(row.start)).to.equal(1000)
                expect(math.Round(row.finish)).to.equal(3000)
            end
        },
        {
            name = "TFA keeps verified single-body models but uses CS:S for assembled weapons",
            skip = function() return PW.WeaponAdapters.Get("tfa") == nil end,
            func = function()
                catalogue(stub, "tfa", { { class = "iw3_ak47", kind = "gun", category = "ar" } })
                local stock = { Spawnable = true, PrintName = "AK", WorldModel = "models/weapons/w_iw3_ak47.mdl",
                    Primary = { Damage = 35, NumShots = 1, Ammo = "AR2", Automatic = true, ClipSize = 30,
                        RPM = 705, Sound_World = "Test.TFA" } } --[[@as table<string, any>]]
                stub(PW.Tfa, "Stored").with(function(class) if class == "iw3_ak47" then return stock end end)
                local row = profile("tfa", "iw3_ak47")
                expect(row.world).to.equal(stock.WorldModel)
                expect(row.sound).to.equal("Test.TFA")
                expect(row.near).to.equal(35)
                stock.WorldModelElements = { magazine = {} }
                expect(profile("tfa", "iw3_ak47").world).to.equal("models/weapons/w_rif_ak47.mdl")
            end
        },
        {
            name = "ARC9 discovers a manual shotgun with sound variants, ignoring non-guns and bad packs",
            skip = function() return PW.WeaponAdapters.Get("arc9") == nil end,
            func = function()
                catalogue(stub, "arc9", {
                    { class = "knife", kind = "melee", category = "ar" },
                    { class = "grenade", kind = "throwable", category = "pistol" },
                    { class = "launcher", kind = "gun", category = "special" },
                    { class = "broken", kind = "gun", category = "ar" },
                    { class = "rocket", kind = "gun", category = "ar" },
                    { class = "silent", kind = "gun", category = "ar" },
                    { class = "bad_rpm", kind = "gun", category = "ar" },
                    { class = "new_pump", kind = "gun", category = "shotgun" }
                })
                stub(weapons, "GetStored").with(function(class)
                    if class == "broken" then return { Spawnable = true, Firemodes = { 1 } } end
                    return { Spawnable = true, PrintName = "Pump", Ammo = "Buckshot", ClipSize = 7, Num = 8,
                        RPM = class == "bad_rpm" and math.huge or 83,
                        DamageMax = 14, DamageMin = 6, RangeMin = 10, RangeMax = 900,
                        ShootSound = class == "silent" and { {}, "" } or { "Pump.A", "Pump.B" },
                        ShootEnt = class == "rocket", ManualAction = true, ShotgunReload = true,
                        Firemodes = { { Mode = 1 } } }
                end)
                local rows = profiles("arc9")
                expect(#rows).to.equal(1)
                local row = rows[1]
                expect(row.source).to.equal("new_pump")
                expect(row.pellets).to.equal(8)
                expect(row.near).to.equal(14)
                expect(row.rpm).to.equal(83)
                expect(row.sound).to.equal("Pump.A")
                expect(row.automatic).to.beFalse()
                expect(row.hold).to.equal("shotgun")
                expect(istable(PW.Potato._Definition(row))).to.beTrue()
            end
        },
        {
            name = "ARC9 uses the hold type only for uncategorized guns and refreshes the live catalogue",
            skip = function() return PW.WeaponAdapters.Get("arc9") == nil end,
            func = function()
                local entries = { { class = "new_lmg", kind = "gun", category = "lmg" },
                    { class = "new_lmg", kind = "gun", category = "lmg" }, { class = "new_ar", kind = "gun" } }
                catalogue(stub, "arc9", entries)
                stub(weapons, "GetStored").with(function()
                    return { Spawnable = true, PrintName = "Test", Ammo = "AR2", ClipSize = 50, HoldType = "ar2",
                        RPM = 550, DamageMax = 40, DamageMin = 20, RangeMin = 50, RangeMax = 3000,
                        ShootSound = "Test.Arc9", Firemodes = { { Mode = -1 } } }
                end)
                expect(#profiles("arc9")).to.equal(2)
                expect(profile("arc9", "new_ar").automatic).to.beTrue()
                table.Empty(entries)
                expect(#profiles("arc9")).to.equal(0)
            end
        },
        {
            name = "MW discovers a semi-auto sniper, not projectiles, admin guns or malformed bullets",
            skip = function() return PW.WeaponAdapters.Get("mwbase") == nil end,
            func = function()
                catalogue(stub, "mwbase", {
                    { class = "admin", kind = "gun", category = "ar" },
                    { class = "broken", kind = "gun", category = "ar" },
                    { class = "rocket", kind = "gun", category = "ar" },
                    { class = "explosive", kind = "gun", category = "ar" },
                    { class = "launcher", kind = "gun", category = "ar" },
                    { class = "bad_ammo", kind = "gun", category = "ar" },
                    { class = "new_sniper", kind = "gun", category = "sniper" }
                })
                stub(weapons, "GetStored").with(function(class)
                    return { Spawnable = true, PrintName = "Sniper", Firemodes = { { Name = "Semi Auto" } },
                        AdminOnly = class == "admin", Projectile = class == "rocket",
                        UseLauncherLogic = class == "launcher", Explosive = class == "explosive" and {},
                        Primary = { Ammo = class == "bad_ammo" and "RPG_Round" or "357",
                            ClipSize = 5, RPM = 75, Sound = { "Sniper.A", "Sniper.B" } },
                        Bullet = class == "broken" and {} or { Damage = { 97, 63 }, EffectiveRange = 110 } }
                end)
                local rows = profiles("mwbase")
                expect(#rows).to.equal(1)
                local row = rows[1]
                expect(row.source).to.equal("new_sniper")
                expect(row.near).to.equal(97)
                expect(row.far).to.equal(63)
                expect(row.magazine).to.equal(5)
                expect(row.sound).to.equal("Sniper.A")
                expect(row.automatic).to.beFalse()
                expect(istable(PW.Potato._Definition(row))).to.beTrue()
            end
        },
        {
            name = "MW accepts only sniper bullets as hitscan and requires a fresh press for manual actions",
            skip = function() return PW.WeaponAdapters.Get("mwbase") == nil end,
            func = function()
                catalogue(stub, "mwbase", { { class = "manual_rifle", kind = "gun", category = "sniper" } })
                local projectile = { Class = "mg_sniper_bullet", Speed = 16000, Gravity = 10, Penetrate = true }
                local mode = { Name = "Bolt-Action" }
                local stock = { Spawnable = true, PrintName = "Rifle", Projectile = projectile,
                    Firemodes = { mode }, HoldType = "BoltAction", UseLauncherLogic = false, Explosive = false,
                    Primary = { Ammo = "357", ClipSize = 5, RPM = 200, Sound = "Rifle.Fire", Automatic = true },
                    Bullet = { Damage = { 120, 80 }, NumBullets = 1, DropOffStartRange = 25.4, EffectiveRange = 76.2 } }
                stub(weapons, "GetStored").with(function() return stock end)
                local row = profile("mwbase", "manual_rifle")
                expect(row.automatic).to.beFalse()
                expect(row.near).to.equal(120)
                expect(row.far).to.equal(80)
                expect(row.rpm).to.equal(200)
                expect(row.magazine).to.equal(5)
                expect(row.sound).to.equal("Rifle.Fire")
                expect(math.Round(row.finish)).to.equal(4000)
                mode.Name = "Full Auto"
                expect(profile("mwbase", "manual_rifle").automatic).to.beFalse()
                stock.HoldType = "ar2"
                for _, name in ipairs({ "Bolt-Action", "Bolt Action", "Lever-Action" }) do
                    mode.Name = name
                    expect(profile("mwbase", "manual_rifle").automatic).to.beFalse()
                end
                stock.UseLauncherLogic = true
                expect(#profiles("mwbase")).to.equal(0)
                stock.UseLauncherLogic, stock.Explosive = false, true
                expect(#profiles("mwbase")).to.equal(0)
                stock.Explosive = false
                for _, class in ipairs({ "mg_rocket", "mg_sniper_bullet_explosive", "" }) do
                    projectile.Class = class
                    expect(#profiles("mwbase")).to.equal(0)
                end
            end
        },
        {
            name = "MW splits damage per trigger pull across pellets with the native one-point floor",
            skip = function() return PW.WeaponAdapters.Get("mwbase") == nil end,
            func = function()
                catalogue(stub, "mwbase", { { class = "new_pump", kind = "gun", category = "shotgun" } })
                stub(weapons, "GetStored").with(function()
                    return { Spawnable = true, PrintName = "Pump",
                        Primary = { Ammo = "Buckshot", ClipSize = 6, RPM = 90, Sound = "Pump", Automatic = false },
                        Bullet = { Damage = { 120, 4 }, NumBullets = 8, EffectiveRange = 18 } }
                end)
                local row = profile("mwbase", "new_pump")
                expect(row.pellets).to.equal(8)
                expect(row.near).to.equal(15)
                expect(row.far).to.equal(1)
                expect(row.automatic).to.beFalse()
            end
        },
        {
            name = "TFA discovers looped shotguns, keeps damage per pellet and rejects unsafe bodies and payloads",
            skip = function() return PW.WeaponAdapters.Get("tfa") == nil end,
            func = function()
                catalogue(stub, "tfa", {
                    { class = "bad_inheritance", kind = "gun", category = "ar" },
                    { class = "broken", kind = "gun", category = "ar" },
                    { class = "rocket", kind = "gun", category = "ar" },
                    { class = "new_shotgun", kind = "gun", category = "shotgun" }
                })
                stub(PW.Tfa, "Stored").with(function(class)
                    if class == "bad_inheritance" then error("bad pack") end
                    return { Spawnable = true, PrintName = "Shotgun", WorldModel = "models/unknown.mdl",
                        Shotgun = true, LoopedReload = true, Primary = class == "broken" and "bad" or {
                            Ammo = "Buckshot", Damage = 9, NumShots = 12, Automatic = false, Delay = 0.5,
                            Projectile = class == "rocket", ClipSize = 6, Sound_World = {}, Sound = "Test.Shot" } }
                end)
                local rows = profiles("tfa")
                expect(#rows).to.equal(1)
                local row = rows[1]
                expect(row.source).to.equal("new_shotgun")
                expect(row.near).to.equal(9)
                expect(row.pellets).to.equal(12)
                expect(row.rpm).to.equal(120)
                expect(row.sound).to.equal("Test.Shot")
                expect(row.world).to.equal("models/weapons/w_shot_m3super90.mdl")
                expect(istable(PW.Potato._Definition(row))).to.beTrue()
            end
        }
    }
}
