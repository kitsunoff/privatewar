-- Exercise the real Give, replacement decision and Gunsmith; isolate inventory and content discovery.
local source, alternate, sidearm = "weapon_smg1", "weapon_pw_potato_weapon_smg1", "weapon_pistol"
---@type PW.PotatoActive
local saved

---@param bot boolean
---@param fail boolean
---@param stub fun(tbl: table, key: string): GLuaTest_Stub
---@param expect fun(subject: any): GLuaTest_Expect
local function checkGive(bot, fail, stub, expect)
    local loadout, stored = assert(PW.Loadout), {}
    local primary = { optic = "scope", grip = false }
    local selected = { primary = source, secondary = sidearm,
        builds = { primary = primary, secondary = { muzzle = "quiet" } } }
    local ply = {
        IsValid = function() return true end, IsBot = function() return bot end,
        StripWeapons = function() end, RemoveAllAmmo = function() end, SelectWeapon = function() end
    } --[[@as Player]]
    PW.Potato.active = { [source] = { class = alternate, token = "123", adapter = "test", stored = stored } }
    stub(PW, "Setting").returns(true)
    stub(assert(PW.Playlist), "_WeaponScope").with(function() end)
    stub(player, "GetHumans").returns({})
    stub(PW.Weapons, "Get").returns({ IsValid = function() return true end })
    stub(PW.Adapters, "For").returns({ ClassName = "test" })
    stub(weapons, "GetStored").returns(stored)
    stub(PW, "Notify").with(function() end)
    stub(PW.WeaponAmmo, "_Provision").with(function() end)
    stub(loadout, "_PrepareForBot").with(function() end)
    local replaced, attempted = bot and not fail, false
    stub(PW.WeaponAmmo, "_GiveDeferred").with(function(_, class)
        if class == alternate then
            attempted = true
            if fail then return nil end
        end
        return { class = class, IsValid = function() return true end, GetOwner = function() return ply end }
    end)
    local gunsmith = loadout._GunsmithOnGive
    ---@type table<string, any>
    local applied = {}
    stub(loadout, "_GunsmithOnGive").with(function(owner, original, firsts)
        expect(rawequal(original, selected)).to.beTrue()
        expect(firsts.primary == nil).to.equal(replaced)
        return gunsmith(owner, original, firsts, {
            gunsmith = function() return true end, debug = function() end,
            apply = function(wep, build) applied[wep.class] = build return build end
        })
    end)
    local given = loadout.Give(ply, selected)
    expect(attempted).to.equal(bot)
    expect(#given).to.equal(2)
    expect(given[1]).to.equal(replaced and alternate or source)
    expect(given[2]).to.equal(sidearm)
    expect(applied[alternate]).to.beNil()
    expect(applied[sidearm].muzzle).to.equal("quiet")
    if replaced then expect(applied[source]).to.beNil() else expect(applied[source].optic).to.equal("scope") end
    expect(selected.primary).to.equal(source)
    expect(selected.secondary).to.equal(sidearm)
    expect(rawequal(selected.builds.primary, primary)).to.beTrue()
    expect(primary.optic).to.equal("scope")
    expect(primary.grip).to.beFalse()
    expect(selected.builds.secondary.muzzle).to.equal("quiet")
end

return {
    groupName = "PW Potato Guns: loadout replacement",
    beforeEach = function() saved = PW.Potato.active end,
    afterEach = function() PW.Potato.active = saved end,
    cases = {
        { name = "Bot substitute skips only its own build",
            func = function() checkGive(true, false, stub, expect) end },
        { name = "Failed substitute applies the native build",
            func = function() checkGive(true, true, stub, expect) end },
        { name = "Humans keep both native weapons and builds",
            func = function() checkGive(false, false, stub, expect) end }
    }
}
