-- Read the same adapter inputs as the real profile pass without requiring a specific Workshop pack.
---@param id string
---@param source string
---@return PW.PotatoProfile
local function profile(id, source)
    local adapter = assert(PW.WeaponAdapters.Get(id)) --[[@as PW.Adapter]]
    local rows = assert(adapter.ListPotatoWeapons)(adapter)
    for _, row in ipairs(rows) do if row.source == source then return row end end
    error("profile not found: " .. source)
end

return {
    groupName = "PW Potato Guns: integration profiles",
    cases = {
        {
            name = "ARC9 uses a CS:S model, not its damage, sound, capacity or rate",
            skip = function() return PW.WeaponAdapters.Get("arc9") == nil end,
            func = function()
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
                local stock = { Spawnable = true, PrintName = "AK", WorldModel = "models/weapons/w_iw3_ak47.mdl",
                    Primary = { Damage = 35, NumShots = 1, Ammo = "AR2", Automatic = true, ClipSize = 30,
                        RPM = 705, Sound_World = "Test.TFA" } } --[[@as table<string, any>]]
                stub(weapons, "GetStored").with(function(class) if class == "iw3_ak47" then return stock end end)
                local row = profile("tfa", "iw3_ak47")
                expect(row.world).to.equal(stock.WorldModel)
                expect(row.sound).to.equal("Test.TFA")
                expect(row.near).to.equal(35)
                stock.WorldModelElements = { magazine = {} }
                expect(profile("tfa", "iw3_ak47").world).to.equal("models/weapons/w_rif_ak47.mdl")
            end
        }
    }
}
