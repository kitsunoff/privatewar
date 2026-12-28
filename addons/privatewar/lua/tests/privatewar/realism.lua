-- The optional ARC9 addon owns the declaration. Exercise production admission with a controlled mounted pack.
---@param expect fun(subject: any): GLuaTest_Expect
local function definition(expect)
    local def = assert(PW.Playlists).GetStored("realism")
    if def == nil then expect(file.Exists("privatewar/playlists/realism.lua", "LUA")).to.beFalse() end
    return def
end

---@param def table
---@return PW.PlaylistEntry
local function resolve(def)
    local data = assert(assert(PW.Playlist).Resolve(def, {
        settings = PW.Settings._CurrentIndex(), validate = PW.Settings._Validate })) --[[@as PW.PlaylistEntry]]
    data.id, data.source = "realism", "lua"
    return data
end

---@alias PW.FasTestStored table<string, table<string, string|boolean>>
---@param stub fun(tbl: table, key: string): GLuaTest_Stub
---@return PW.FasTestStored, table<string, PW.TestWeapon>, table<string, boolean>
local function mounted(stub)
    ---@type PW.FasTestStored, table<string, PW.TestWeapon>, table<string, boolean>
    local stored, roster, banned = {}, {}, {}
    ---@param id string
    ---@param category string
    ---@param model string
    ---@param level number
    local function add(id, category, model, level)
        local class = "arc9_fas_" .. id
        stored[class] = { Spawnable = true, Base = "arc9_base", Category = "ARC9 - Gunsmith Arms Source",
            ViewModel = "models/weapons/arc9_fas/" .. model .. ".mdl" }
        roster[class] = { ClassName = class, Category = category, Unlock = level }
    end
    add("ak47", "ar", "rifles/ak47", 1)
    add("bizon", "smg", "smgs/bizon", 1)
    add("m3super90", "shotgun", "shotguns/m3s90", 1)
    add("sks", "sniper", "rifles/sks", 1)
    add("m249", "lmg", "support/m249", 131)
    add("m4a1", "ar", "rifles/m4a1", 278)
    add("example", "ar", "rifles/example", 1)
    stub(weapons, "GetStored").with(function(class) return stored[class] end)
    stub(PW.Weapons, "GetEnabledList").with(function()
        ---@type PW.TestWeapon[]
        local list = {}
        for _, item in pairs(roster) do list[#list + 1] = item end
        return list
    end)
    local adapter = { ClassName = "arc9", IsValid = function() return true end,
        IsAvailable = function() return true end }
    stub(PW.Adapters, "For").with(function() return adapter end)
    local lookup = PW.Loadout._RegistryLookup
    stub(PW.Loadout, "_RegistryLookup").with(function(kind, id)
        if kind == "weapons" then return roster[id] end
        return lookup(kind, id)
    end)
    stub(PW.Settings, "_ForFile").with(function()
        return { ["loadout.budget"] = 10, ["loadout.bannedweapons"] = banned }
    end)
    return stored, roster, banned
end

return {
    groupName = "PW GMOD REALISM playlist",
    cases = {
        {
            name = "TDM only, independent settings and no start with a disabled required module",
            func = function()
                local def = definition(expect)
                if def == nil then return end
                local entry = resolve(def)
                expect(entry.Name).to.equal("GMOD REALISM")
                expect(entry.Modes).to.deepEqual({ tdm = 1 })
                expect(entry.Settings).to.deepEqual({
                    ["player_overrides.maxhealth"] = 35, ["player_overrides.speedscale"] = 0.75,
                    ["health_regen.enabled"] = false, ["movement.stamina"] = true,
                    ["hud.radar"] = false, ["hud.hitmarker"] = false, ["hud.vitals"] = false, ["hud.weapon"] = false,
                    ["hud.equipment"] = false, ["hud.scorepopups"] = false, ["hud.medals"] = false
                })
                expect(entry.RequiredModules).to.deepEqual({ "health_regen", "hud", "match_rules", "movement",
                    "player_overrides" })
                local lib = assert(PW.Playlist)
                expect(lib._RequirementProblem(entry)).to.beNil()
                local disabled = ""
                local get = GetConVar
                stub(_G, "GetConVar").with(function(name)
                    if name == disabled then return { GetBool = function() return false end } end
                    return get(name)
                end)
                for _, id in ipairs(assert(entry.RequiredModules)) do
                    disabled = assert(assert(PW.Enable).ConVarName("modules", id))
                    local reason = "Required module disabled for the next match: " .. id
                    expect(lib._RequirementProblem(entry)).to.equal(reason)
                end
            end
        },
        {
            name = "A matching prefix, adapter, or class alone cannot stand in for mounted FAS",
            func = function()
                local def = definition(expect)
                if def == nil then return end
                local entry, lib = resolve(def), assert(PW.Playlist)
                local stored = mounted(stub)
                local ak = stored.arc9_fas_ak47
                local foreign = { class = "arc9_fas_ak47", adapter = "tfa", category = "ar", level = 1 }
                expect(lib._ResolvePool(entry.Weapons, { foreign })).to.beNil()
                for _, key in ipairs({ "Base", "Category", "ViewModel" }) do
                    local saved = ak[key]
                    ak[key] = stored.arc9_fas_m4a1.ViewModel
                    expect(lib._BuildWeaponScope(entry)).to.beNil()
                    ak[key] = saved
                end
                table.Empty(stored)
                local missing, reason = lib._BuildWeaponScope(entry)
                expect(missing).to.beNil()
                expect(reason).to.equal("Weapons has no matching enabled registered weapon "
                    .. "(check installed adapters and content)")
            end
        },
        {
            name = "Five FAS roles use legal starters without loans and exhaust only same-role alternatives",
            func = function()
                local def = definition(expect)
                if def == nil then return end
                local entry, lib = resolve(def), assert(PW.Playlist)
                local _, roster, banned = mounted(stub)
                local scope = assert(lib._BuildWeaponScope(entry))
                expect(scope.presetLevels).to.beFalse()
                expect(scope.members.arc9_fas_example).to.beNil()
                expect(scope.members.arc9_fas_m249).to.beTrue()
                local guns = { "ak47", "bizon", "m3super90", "sks", "ak47" }
                for i, role in ipairs({ "Assault", "Flanker", "Breacher", "Overwatch", "Anchor" }) do
                    local preset = scope.presets[i]
                    expect(preset.Name).to.equal("FAS " .. role)
                    expect(preset.Loadout.primary).to.equal("arc9_fas_" .. guns[i])
                    expect(preset.Loadout.secondary).to.beNil()
                end
                expect(scope.presets[1].Loadout.perk1).notTo.equal(scope.presets[5].Loadout.perk1)
                banned.arc9_fas_ak47 = true
                expect(lib._BuildWeaponScope(entry)).to.beNil()
                roster.arc9_fas_m4a1.Unlock = 1
                local nextScope = assert(lib._BuildWeaponScope(entry))
                expect(nextScope.presets[1].Loadout.primary).to.equal("arc9_fas_m4a1")
                expect(nextScope.presets[5].Loadout.primary).to.equal("arc9_fas_m4a1")
                roster.arc9_fas_m249.Unlock = 1
                expect(assert(lib._BuildWeaponScope(entry)).presets[5].Loadout.primary).to.equal("arc9_fas_m249")
                for _, id in ipairs({ "bizon", "m3super90", "sks" }) do
                    banned["arc9_fas_" .. id] = true
                    expect(lib._BuildWeaponScope(entry)).to.beNil()
                    banned["arc9_fas_" .. id] = nil
                end
                for _, weapon in pairs(roster) do weapon.Unlock = 2 end
                expect(lib._BuildWeaponScope(entry)).to.beNil()
            end
        },
        {
            name = "A candidate check cannot authorize a subsequently altered preset",
            func = function()
                local def = definition(expect)
                if def == nil then return end
                local entry, lib = resolve(def), assert(PW.Playlist)
                mounted(stub)
                local classes = entry.Classes --[[@as PW.PlaylistClassResolver]]
                entry.Classes = function(pool, members, check)
                    local presets = classes(pool, members, check)
                    local loadout = presets[1].Loadout --[[@as PW.Loadout]]
                    loadout.primary = "arc9_fas_m249"
                    return presets
                end
                local scope, reason = lib._BuildWeaponScope(entry)
                expect(scope).to.beNil()
                expect(reason).to.equal("Classes includes an ineligible or locked preset")
            end
        }
    }
}
