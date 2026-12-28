-- Exercise the real Give, replacement decision and Gunsmith; isolate inventory and content discovery.
local source, alternate, sidearm = "weapon_smg1", "weapon_pw_potato_weapon_smg1", "weapon_pistol"
---@type PW.PotatoActive
local saved
local setting, convar = "weapons_potato.enabled", "pw_weapons_potato_enabled"
---@type PW.SettingStore
local savedSettings
---@type PW.AdapterStore
local savedAdapters

---@param scope PW.SettingScope
local function hasControl(scope)
    for _, group in ipairs(PW.Settings.GetGroups(scope)) do
        for _, field in ipairs(group.fields) do
            if field.def.id == setting then return true end
        end
    end
    return false
end

---@param bot boolean
---@param enabled boolean
---@param fail boolean
---@param stub fun(tbl: table, key: string): GLuaTest_Stub
---@param expect fun(subject: any): GLuaTest_Expect
local function checkGive(bot, enabled, fail, stub, expect)
    local loadout, stored = assert(PW.Loadout), { Spawnable = false }
    local primary = { optic = "scope", grip = false }
    local selected = { primary = source, secondary = sidearm,
        builds = { primary = primary, secondary = { muzzle = "quiet" } } }
    local ply = {
        IsValid = function() return true end, IsBot = function() return bot end,
        StripWeapons = function() end, RemoveAllAmmo = function() end, SelectWeapon = function() end
    } --[[@as Player]]
    PW.Potato.active = { [source] = { class = alternate, token = "123", adapter = "test", stored = stored } }
    assert(PW.Settings.Set(setting, enabled))
    stub(assert(PW.Playlist), "_WeaponScope").with(function() end)
    stub(player, "GetHumans").returns({})
    stub(PW.Weapons, "Get").returns({ IsValid = function() return true end })
    stub(PW.Weapons, "GetStored").with(function() return nil end)
    stub(PW.Adapters, "For").with(function(class)
        return { ClassName = class == alternate and "pw_potato" or "test" }
    end)
    stub(weapons, "GetStored").returns(stored)
    assert(PW.Adapters.RegisterRuntimeClass(alternate, source))
    stub(PW, "Notify").with(function() end)
    stub(PW.WeaponAmmo, "_Provision").with(function() end)
    stub(loadout, "_PrepareForBot").with(function() end)
    local replaced, attempted = bot and enabled and not fail, false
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
    expect(attempted).to.equal(bot and enabled)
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
    beforeEach = function()
        saved, savedSettings = PW.Potato.active, PW._Settings
        savedAdapters, PW._WeaponAdapters = PW._WeaponAdapters, PW.Adapters._NewStore()
        -- Use the registered schema without touching the host's archived preference.
        local values = { [convar] = "0" }
        PW._Settings = PW.Settings._NewStore({
            log = function() end,
            convars = {
                create = function() end,
                read = function(name) return values[name] end,
                write = function(name, text) values[name] = text return true end
            }
        })
    end,
    afterEach = function()
        PW.Potato.active, PW._Settings, PW._WeaponAdapters = saved, savedSettings, savedAdapters
    end,
    cases = {
        { name = "Potato Guns is an archived replicated Host Settings toggle, off by default",
            func = function()
                expect(hasControl("server")).to.beTrue()
                expect(hasControl("match")).to.beFalse()
                local cv = assert(GetConVar(convar))
                expect(cv:GetDefault()).to.equal("0")
                expect(cv:IsFlagSet(FCVAR_REPLICATED)).to.beTrue()

                -- GMod masks FCVAR_ARCHIVE on server Lua ConVars. Observe the creation request instead.
                -- Only simulate the missing lookup; CreateConVar returns the existing host ConVar unchanged.
                local def = assert(PW.Settings._CurrentIndex()[setting])
                local get, create = GetConVar, CreateConVar
                local archived = false
                stub(_G, "GetConVar").with(function(name)
                    if name == convar then return nil end
                    return get(name)
                end)
                stub(_G, "CreateConVar").with(function(name, default, flags, ...)
                    expect(name).to.equal(convar)
                    archived = table.HasValue(flags, FCVAR_ARCHIVE)
                    return create(name, default, flags, ...)
                end)
                PW.Settings._NewStore().convars.create(def)
                expect(archived).to.beTrue()
            end },
        { name = "Server edits bypass match snapshots and reject the old match route",
            func = function()
                PW._Settings.snapshot = assert(PW.Settings._ForFile)({ ClassName = "test" })
                expect(PW._Settings.snapshot[setting]).to.beNil()
                local text = "1"
                PW._Settings.readChange = function() return setting, text end
                expect(PW.Settings._OnChange("match", NULL)).to.beFalse()
                expect(PW.Setting(setting)).to.beFalse()
                expect(PW.Settings._OnChange("server", NULL)).to.beTrue()
                expect(PW.Setting(setting)).to.beTrue()
                text = "invalid"
                expect(PW.Settings._OnChange("server", NULL)).to.beFalse()
                expect(PW.Setting(setting)).to.beTrue()
                text = "0"
                expect(PW.Settings._OnChange("server", NULL)).to.beTrue()
                expect(PW.Setting(setting)).to.beFalse()
            end },
        { name = "Disabled host setting keeps the bot's native build",
            func = function() checkGive(true, false, false, stub, expect) end },
        { name = "Bot substitute skips only its own build",
            func = function() checkGive(true, true, false, stub, expect) end },
        { name = "Failed substitute applies the native build",
            func = function() checkGive(true, true, true, stub, expect) end },
        { name = "Humans keep both native weapons and builds",
            func = function() checkGive(false, true, false, stub, expect) end }
    }
}
