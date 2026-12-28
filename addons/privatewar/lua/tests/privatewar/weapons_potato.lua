-- Lightweight weapons must be private to bot issuance, never an alternative player catalogue or build.
---@return PW.PotatoProfile
local function fixture()
    return { source = "pw_test_source", name = "Test", world = "models/weapons/w_rif_ak47.mdl",
        sound = "Test.Source", hold = "ar2", ammo = "AR2", rpm = 720, automatic = true, magazine = 30,
        pellets = 8, near = 12, far = 6, start = 100, finish = 1100, spread = 0.03, reload = 2 }
end

return {
    groupName = "PW Weapons: lightweight bot guns",
    cases = {
        {
            name = "Definition: source stats, pellets, sound and icon identity do not come from the model",
            func = function()
                local profile = fixture()
                local def = assert(PW.Potato._Definition(profile))
                expect(def.Spawnable).to.beFalse()
                expect(def.AdminOnly).to.beTrue()
                expect(def.Primary.DefaultClip).to.equal(0)
                expect(def.Primary.ClipSize).to.equal(30)
                expect(def.Primary.Ammo).to.equal("AR2")
                expect(def.Primary.RPM).to.equal(720)
                expect(def.Primary.Automatic).to.beTrue()
                expect(def.Primary.NumShots).to.equal(8)
                expect(def.WorldModel).to.equal(profile.world)
                expect(def.PWPotato.source).to.equal("pw_test_source")
                expect(def.PWPotato.sound).to.equal("Test.Source")
                expect(PW.Potato._Damage(profile, 0)).to.equal(12)
                expect(PW.Potato._Damage(profile, 600)).to.equal(9)
                expect(PW.Potato._Damage(profile, 1200)).to.equal(6)
                expect(PW.Potato._Damage(profile, 100) * def.Primary.NumShots).to.equal(96)
            end
        },
        {
            name = "Definition: reject missing assets and invalid ballistic inputs rather than invent defaults",
            func = function()
                for _, key in ipairs({ "source", "name", "world", "sound", "hold", "ammo", "automatic", "rpm",
                    "magazine", "near", "far", "pellets", "spread", "start", "finish", "reload" }) do
                    local row = fixture() --[[@as table<string, any>]]
                    row[key] = nil
                    expect(PW.Potato._Definition(row)).to.beNil()
                end
                local row = fixture()
                row.pellets = 0.5
                expect(PW.Potato._Definition(row)).to.beNil()
                row.pellets, row.rpm = 1, math.huge
                expect(PW.Potato._Definition(row)).to.beNil()
                row.rpm, row.finish = 700, row.start
                expect(PW.Potato._Definition(row)).to.beNil()
            end
        },
        {
            name = "Stock: allow bot builds but never humans or malformed input",
            func = function()
                local allowed = PW.Potato._StockAllowed
                expect(allowed(true, true, nil)).to.beTrue()
                expect(allowed(true, true, {})).to.beTrue()
                expect(allowed(true, false, nil)).to.beFalse()
                expect(allowed(false, true, nil)).to.beFalse()
                expect(allowed(true, true, { optic = "scope" })).to.beTrue()
                expect(allowed(true, true, { optic = false })).to.beTrue()
                expect(allowed(true, false, { optic = "scope" })).to.beFalse()
                expect(allowed(false, true, { optic = "scope" })).to.beFalse()
                expect(allowed(true, true, 1)).to.beFalse()
            end
        },
        {
            name = "Adapter: only a matching registered Potato definition is claimed",
            func = function()
                local adapter = assert(PW.WeaponAdapters.Get("pw_potato")) --[[@as PW.Adapter]]
                local def = assert(PW.Potato._Definition(fixture()))
                local runtime = "weapon_pw_potato_pw_test_source"
                stub(weapons, "GetStored").with(function(class)
                    if class == runtime or class == "other" then return def end
                end)
                stub(PW.Weapons, "GetStored").with(function() return nil end)
                stub(PW.Weapons, "Get").with(function(class) if class == "pw_test_source" then return {} end end)
                local previous = PW._WeaponAdapters
                PW._WeaponAdapters = PW.Adapters._NewStore()
                local ok, err = pcall(function()
                    expect(adapter:IsAvailable()).to.beTrue()
                    expect(adapter:Claims(runtime, def)).to.beFalse()
                    expect(PW.Adapters.RegisterRuntimeClass(runtime, "pw_test_source")).to.beTrue()
                    expect(PW.Adapters.RegisterRuntimeClass("other", "pw_test_source")).to.beTrue()
                    expect(adapter:Claims(runtime, def)).to.beTrue()
                    expect(adapter:Claims("other", def)).to.beFalse()
                    expect(adapter:Claims(runtime, nil)).to.beFalse()
                    expect(adapter:Claims(runtime, {})).to.beFalse()
                    def.PWPotato.source = "foreign"
                    expect(adapter:Claims(runtime, def)).to.beFalse()
                end)
                PW._WeaponAdapters = previous
                if not ok then error(err, 0) end
            end
        },
        {
            name = "Question: the provider needs both winning adapters, including the runtime adapter",
            func = function()
                local bot = { IsValid = function() return true end, IsBot = function() return true end }
                local stored, winner, original = {}, "pw_potato", "original"
                stub(PW, "Setting").with(function(id) return id == "weapons_potato.enabled" end)
                stub(PW.Weapons, "Get").returns({ IsValid = function() return true end })
                stub(PW.Adapters, "For").with(function(class)
                    return { ClassName = class == "pw_test_source" and original or winner }
                end)
                stub(weapons, "GetStored").returns(stored)
                stub(player, "GetHumans").returns({})
                local previous = PW.Potato.active
                PW.Potato.active = { pw_test_source = { class = "runtime", stored = stored,
                    adapter = "original", token = "test" } }
                local ok, err = pcall(function()
                    local name = "PW_BotWeaponSubstitute"
                    expect(PW.Ask(name, bot, "pw_test_source", { optic = "scope" })).to.equal("runtime")
                    winner = "sweps"
                    expect(PW.Ask(name, bot, "pw_test_source", {})).to.beNil()
                    winner, original = "pw_potato", "sweps"
                    expect(PW.Ask(name, bot, "pw_test_source", {})).to.beNil()
                end)
                PW.Potato.active = previous
                if not ok then error(err, 0) end
            end
        },
        {
            name = "Native death notice: resolve only registered substitutes even before a source icon exists",
            func = function()
                local runtime = "weapon_pw_potato_arc9_go_ak47"
                local map = { [runtime] = "arc9_go_ak47" }
                expect(PW.Potato._NoticeSource(map, runtime)).to.equal("arc9_go_ak47")
                expect(PW.Potato._NoticeSource(map, "arc9_go_ak47")).to.beNil()
                expect(PW.Potato._NoticeSource(map, "weapon_pw_potato_fake")).to.beNil()
                expect(PW.Potato._NoticeSource(map, "suicide")).to.beNil()
            end
        },
        {
            name = "Client support: all listeners must have the model and firing sound",
            func = function()
                local ready = PW.Potato._Ready
                local peers = { a = { test = true }, b = { other = true } }
                expect(ready(peers, { "a" }, "test")).to.beTrue()
                expect(ready(peers, { "a", "b" }, "test")).to.beFalse()
                expect(ready(peers, { "a", "new" }, "test")).to.beFalse()
                expect(ready(peers, { "a" }, "unknown")).to.beFalse()
            end
        },
        {
            name = "Runtime SWEP: bot-only, sound, pellet count, cadence, finite reload and transfer safety",
            func = function()
                local base = assert(weapons.GetStored("weapon_pw_potato_base")) --[[@as table<string, any>]]
                local row = fixture()
                local isBot, clip, reserve, deadline, removed = true, 2, 5, 0, false
                local soundName, count = "", 0
                local gun = { PWPotato = row } --[[@as table<string, any>]]
                local owner = {
                    IsValid = function() return true end, IsPlayer = function() return true end,
                    IsBot = function() return isBot end, Alive = function() return true end,
                    GetActiveWeapon = function() return gun end,
                    DoAttackEvent = function() end, DoReloadEvent = function() end, MuzzleFlash = function() end,
                    GetShootPos = function() return vector_origin end,
                    GetAimVector = function() return Vector(1, 0, 0) end,
                    GetAmmoCount = function() return reserve end,
                    ---@param amount number
                    RemoveAmmo = function(_, amount) reserve = reserve - amount end,
                    ---@param shot { Num: number }
                    FireBullets = function(_, shot) count = count + shot.Num end
                }
                gun.GetOwner = function() return owner end
                gun.GetNextPrimaryFire = function() return deadline end
                gun.SetNextPrimaryFire = function(_, value) deadline = value end
                gun.Clip1 = function() return clip end
                gun.SetClip1 = function(_, value) clip = value end
                gun.EmitSound = function(_, value) soundName = value end
                gun.GetPrimaryAmmoType = function() return 1 end
                gun.Remove = function() removed = true end
                base.PrimaryAttack(gun)
                base.PrimaryAttack(gun)
                expect(soundName).to.equal(row.sound)
                expect(count).to.equal(row.pellets)
                expect(clip).to.equal(1)
                expect(math.abs(deadline - CurTime() - 60 / row.rpm) < 0.001).to.beTrue()
                base.Reload(gun)
                expect(gun.PWReloadAt > CurTime()).to.beTrue()
                gun.PWReloadAt = CurTime() - 1
                base.Think(gun)
                expect(clip).to.equal(6)
                expect(reserve).to.equal(0)
                isBot, deadline = false, 0
                base.PrimaryAttack(gun)
                expect(clip).to.equal(6)
                base.Equip(gun, owner)
                expect(removed).to.beTrue()
            end
        }
    }
}
