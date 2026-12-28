-- Ammo must be provisioned once after the actual build and bot preparation, using effective adapter facts.
-- Stand-ins exercise the normal loadout orchestration without altering any real player inventory.

---@param isBot boolean
---@param capacities table<string, number>
---@param ammoIds table<string, integer>
---@return Player, table<string, any>, table<integer, integer>
local function fixture(isBot, capacities, ammoIds)
    ---@type table<integer, integer>, table<string, any>
    local pools, guns = {}, {}
    local ply = {
        IsValid = function() return true end,
        IsBot = function() return isBot end,
        StripWeapons = function() end,
        RemoveAllAmmo = function() end,
        SelectWeapon = function() end,
        SetAmmo = function(_, count, ammo) pools[ammo] = count end
    }
    for id, capacity in pairs(capacities) do
        guns[id] = { capacity = capacity, ammo = ammoIds[id], clip = -1,
            IsValid = function(self) return self.valid ~= false end,
            GetOwner = function(self) return self.owner end,
            SetClip1 = function(self, count) self.clip = count end, owner = ply }
    end
    return ply, guns, pools
end

return {
    groupName = "PW attachment-aware loadout ammo",
    cases = {
        {
            name = "Loadout: a throwing bot replacement provider still leaves the original gun built and supplied",
            func = function()
                local loadout, source = assert(PW.Loadout), "weapon_smg1"
                local ply, guns, pools = fixture(true, { weapon_smg1 = 30 }, { weapon_smg1 = 1 })
                local gun = guns[source]
                ---@type string[]
                local events = {}
                ---@type string?, integer
                local held, attempts = "weapon_pistol", 0
                ply.StripWeapons = function()
                    events[#events + 1] = "strip"
                    held = nil
                end
                ply.HasWeapon = function(_, class) return held == class end
                ply.Give = function(_, class, noAmmo)
                    events[#events + 1] = "give:" .. class
                    expect(noAmmo).to.beTrue()
                    held = class
                    return guns[class]
                end
                ply.SelectWeapon = function(_, class) events[#events + 1] = "select:" .. class end
                stub(assert(PW.Playlist), "_WeaponScope").with(function() return nil end)
                stub(PW, "Ask").with(function(name, owner, class, build)
                    if name ~= "PW_BotWeaponSubstitute" then return end
                    if owner == ply and class == source and build.mag == "extended" then attempts = attempts + 1 end
                    build.mag = "tampered"
                    error("replacement provider failed")
                end)
                stub(loadout, "_HasGunsmith").returns(true)
                stub(PW.Adapters, "CallFor").with(function(wep, method, target, arg)
                    expect(wep == gun).to.beTrue()
                    events[#events + 1] = method
                    if method == "Apply" then
                        expect(target == gun).to.beTrue()
                        expect(arg).to.deepEqual({ mag = "extended" })
                        gun.capacity = 45
                        return arg
                    end
                    if method == "PrepareForBot" then expect(target == ply and arg == gun).to.beTrue() end
                    if method == "GetClip" then return gun.clip, gun.capacity end
                    if method == "GetAmmoType" then return gun.ammo end
                end)
                stub(PW.WeaponAmmo, "_Magazines").returns(3)
                stub(PW, "Notify").with(function() end)
                local given = loadout.Give(ply, { primary = source, builds = { primary = { mag = "extended" } } })
                expect(attempts).to.equal(1)
                expect(given).to.deepEqual({ source })
                expect(held).to.equal(source)
                expect(events).to.deepEqual({ "strip", "give:" .. source, "SuppressDefaultAmmo", "Apply",
                    "PrepareForBot", "GetClip", "GetAmmoType", "select:" .. source })
                expect(gun.clip).to.equal(45)
                expect(pools[1]).to.equal(135)
            end
        },
        {
            name = "Loadout provisions actual expanded and reduced clips after build and bot preparation",
            func = function()
                local ammo, loadout = PW.WeaponAmmo, assert(PW.Loadout)
                local ply, guns, pools = fixture(true, { weapon_smg1 = 30, weapon_pistol = 12 },
                    { weapon_smg1 = 1, weapon_pistol = 2 })
                ---@type string[]
                local events = {}
                local writes = 0
                local setAmmo = ply.SetAmmo
                ply.SetAmmo = function(owner, count, id)
                    writes = writes + 1
                    setAmmo(owner, count, id)
                end
                stub(ammo, "_GiveDeferred").with(function(_, class)
                    events[#events + 1] = "give:" .. class
                    return guns[class]
                end)
                stub(loadout, "_GunsmithOnGive").with(function()
                    events[#events + 1] = "build"
                    guns.weapon_smg1.capacity, guns.weapon_pistol.capacity = 45, 6
                    guns.weapon_smg1.ammo = 3
                    expect(writes).to.equal(0)
                end)
                stub(loadout, "_PrepareForBot").with(function()
                    events[#events + 1] = "prepare"
                    guns.weapon_smg1.capacity = 40
                end)
                stub(PW.Adapters, "CallFor").with(function(wep, method)
                    if method == "GetClip" then return wep.clip, wep.capacity end
                    if method == "GetAmmoType" then return wep.ammo end
                end)
                stub(ammo, "_Magazines").returns(3)
                stub(PW, "Notify").with(function() end)
                loadout.Give(ply, { primary = "weapon_smg1", secondary = "weapon_pistol" })
                expect(guns.weapon_smg1.clip).to.equal(40)
                expect(guns.weapon_pistol.clip).to.equal(6)
                expect(pools[1]).to.beNil()
                expect(pools[3]).to.equal(120)
                expect(pools[2]).to.equal(18)
                expect(events[#events]).to.equal("prepare")
                expect(writes).to.equal(2)
            end
        },
        {
            name = "Loadout preserves final shared pool order and independent secondary ammo",
            func = function()
                local ammo, loadout = PW.WeaponAmmo, assert(PW.Loadout)
                local ply, guns, pools = fixture(false, { weapon_smg1 = 30, weapon_pistol = 12 },
                    { weapon_smg1 = 1, weapon_pistol = 1 })
                pools[7] = 5 -- Independent secondary fire budget must remain untouched.
                stub(ammo, "_GiveDeferred").with(function(_, class) return guns[class] end)
                stub(loadout, "_GunsmithOnGive").with(function() guns.weapon_smg1.capacity = 40 end)
                stub(loadout, "_PrepareForBot").with(function() end)
                stub(PW.Adapters, "CallFor").with(function(wep, method)
                    if method == "GetClip" then return wep.clip, wep.capacity end
                    if method == "GetAmmoType" then return wep.ammo end
                end)
                stub(ammo, "_Magazines").returns(3)
                stub(PW, "Notify").with(function() end)
                loadout.Give(ply, { primary = "weapon_smg1", secondary = "weapon_pistol" })
                expect(pools[1]).to.equal(36)
                expect(pools[7]).to.equal(5)
            end
        },
        {
            name = "Rejected builds use actual capacity and clipless weapons keep one round per magazine",
            func = function()
                local ammo, loadout = PW.WeaponAmmo, assert(PW.Loadout)
                local ply, guns, pools = fixture(false, { weapon_smg1 = 30, weapon_pistol = 0 },
                    { weapon_smg1 = 1, weapon_pistol = 2 })
                stub(ammo, "_GiveDeferred").with(function(_, class) return guns[class] end)
                stub(loadout, "_GunsmithOnGive").with(function() return { { slot = "primary" } } end)
                stub(loadout, "_PrepareForBot").with(function() end)
                stub(PW.Adapters, "CallFor").with(function(wep, method)
                    if method == "GetClip" then return wep.clip, wep.capacity end
                    if method == "GetAmmoType" then return wep.ammo end
                end)
                stub(ammo, "_Magazines").returns(3)
                stub(PW, "Notify").with(function() end)
                loadout.Give(ply, { primary = "weapon_smg1", secondary = "weapon_pistol" })
                expect(guns.weapon_smg1.clip).to.equal(30)
                expect(guns.weapon_pistol.clip).to.equal(-1)
                expect(pools[1]).to.equal(90)
                expect(pools[2]).to.equal(3)
            end
        },
        {
            name = "Removed or transferred weapons cannot provision the previous owner's ammo",
            func = function()
                local ammo, loadout = PW.WeaponAmmo, assert(PW.Loadout)
                local ply, guns, pools = fixture(true, { weapon_smg1 = 30, weapon_pistol = 12 },
                    { weapon_smg1 = 1, weapon_pistol = 2 })
                stub(ammo, "_GiveDeferred").with(function(_, class) return guns[class] end)
                stub(loadout, "_GunsmithOnGive").with(function()
                    guns.weapon_smg1.valid = false
                    guns.weapon_pistol.owner = {}
                end)
                stub(PW.Adapters, "CallFor").with(function() error("invalid weapon reached adapter") end)
                stub(PW, "Notify").with(function() end)
                loadout.Give(ply, { primary = "weapon_smg1", secondary = "weapon_pistol" })
                expect(next(pools)).to.beNil()
                expect(guns.weapon_smg1.clip).to.equal(-1)
                expect(guns.weapon_pistol.clip).to.equal(-1)
            end
        },
        {
            name = "Bot preparation transfer cannot provision after the ownership check",
            func = function()
                local ammo, loadout = PW.WeaponAmmo, assert(PW.Loadout)
                local ply, guns, pools = fixture(true, { weapon_smg1 = 30 }, { weapon_smg1 = 1 })
                local preparations = 0
                stub(ammo, "_GiveDeferred").with(function(_, class) return guns[class] end)
                stub(loadout, "_GunsmithOnGive").with(function() end)
                stub(PW.Adapters, "CallFor").with(function(wep, method)
                    expect(method).to.equal("PrepareForBot")
                    preparations = preparations + 1
                    wep.owner = {}
                end)
                stub(PW, "Notify").with(function() end)
                loadout.Give(ply, { primary = "weapon_smg1" })
                expect(preparations).to.equal(1)
                expect(next(pools)).to.beNil()
                expect(guns.weapon_smg1.clip).to.equal(-1)
            end
        },
        {
            name = "Deferred stock weapon uses the real adapter multi-return and zero magazine setting",
            skip = function()
                local ply = player.GetHumans()[1]
                return not IsValid(ply) or ply:HasWeapon("weapon_smg1")
            end,
            func = function()
                local ply = assert(player.GetHumans()[1])
                local class = "weapon_smg1"
                local oldPrimary = ply:GetAmmoCount("SMG1")
                local ok, err = pcall(function()
                    local wep = assert(PW.WeaponAmmo._GiveDeferred(ply, class))
                    local capacity = select(2, PW.Adapters.CallFor(wep, "GetClip", wep)) --[[@as integer]]
                    local ammoId = PW.Adapters.CallFor(wep, "GetAmmoType", wep) --[[@as integer]]
                    PW.WeaponAmmo._Provision(ply, wep, { magazines = 0 })
                    expect(wep:Clip1()).to.equal(capacity)
                    expect(ply:GetAmmoCount(ammoId)).to.equal(0)
                end)
                ply:StripWeapon(class)
                ply:SetAmmo(oldPrimary, "SMG1")
                if not ok then error(err, 0) end
            end
        }
    }
}
