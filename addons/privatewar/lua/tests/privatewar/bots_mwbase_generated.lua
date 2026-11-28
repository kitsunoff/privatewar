-- Generated MW Base bot loadouts (changes/in-progress/mwbase-integration.md section 10 question 4; a mirror of the
-- TFA provider, bots_tfa_generated.lua): bot-only data, never registered classes. All engine dependencies are
-- injected here; the cases need only the addon privatewar-mwbase, not MW Base itself.

---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value")
    return value
end

---@return PW.MwBaseBotLoadoutsLib
local function lib()
    return must(rawget(PW, "MwBaseBotLoadouts") --[[@as PW.MwBaseBotLoadoutsLib?]])
end

---MW slots always carry their default attachment at index 1, so every slot has a default.
---@return PW.MwBaseBotGenerationApi
local function api()
    return {
        weapons = function()
            ---@type PW.MwBaseBotWeapon[]
            local out = {}
            for _, category in ipairs({ "smg", "ar", "shotgun", "lmg", "sniper", "pistol" }) do
                out[#out + 1] = { class = "mg_" .. category, category = category, knife = false }
            end
            out[#out + 1] = { class = "mg_knife", knife = true }
            return out
        end,
        slots = function() return { { id = "1", name = "Optics", cosmetic = false, default = "optic_none" },
            { id = "2", name = "Skins", cosmetic = true, default = "skin_none" } } end,
        options = function(_, slot)
            if slot == "2" then return { { id = "skin", name = "Skin", cosmetic = true } } end
            return { { id = "optic", name = "Optic", cosmetic = false },
                { id = "ammo", name = "Ammo", cosmetic = false } }
        end,
        role = function(id) return id == "skin" and "camo" or (id == "optic" and "optic" or nil) end,
        validate = function(_, build) return table.Copy(build), {} end,
        fallbackKnives = function() return { "fallback_knife" } end,
        random = function(n) return n end
    }
end

---@param input? PW.MwBaseBotGenerationApi
---@return PW.MwBaseBotGenerationState
local function complete(input)
    local state = lib().New("map_a", input or api())
    for _ = 1, 10000 do
        lib().Step(state, function() return 0 end, 0.001, 8)
        if state.status ~= "working" then break end
    end
    return state
end

return {
    groupName = "PW generated MW Base bot loadouts",
    skip = function()
        if rawget(PW, "MwBaseBotLoadouts") ~= nil then return false end
        print("[PW] mwbase: generated bot loadout cases SKIPPED: the addon privatewar-mwbase is not mounted")
        return true
    end,
    cases = {
        {
            name = "Generate: 18 additive candidates, three per archetype; slots with an MW default still get picks",
            func = function()
                local state = complete()
                expect(state.status).to.equal("ready")
                expect(#state.entries).to.equal(18)
                ---@type table<string, integer>
                local counts = {}
                for _, entry in ipairs(state.entries) do
                    local category = must(entry.category)
                    counts[category] = (counts[category] or 0) + 1
                    expect(entry.source).to.equal("generated")
                    expect(string.StartsWith(entry.ref, "generated:mwbase:" .. category .. ":")).to.beTrue()
                    expect(string.StartsWith(entry.name, "MW " .. category .. " ")).to.beTrue()
                    expect(entry.loadout.melee).to.equal("mg_knife")
                    if entry.category == "pistol" then
                        expect(entry.loadout.primary).to.beNil()
                        expect(entry.loadout.secondary).to.equal("mg_pistol")
                    else
                        expect(entry.loadout.primary).to.equal("mg_" .. category)
                        expect(entry.loadout.secondary).to.equal("mg_pistol")
                    end
                    local builds = (entry.loadout.builds or {}) --[[@as table<string, PW.Build>]]
                    for _, build in pairs(builds) do
                        expect(build["1"]).to.equal("optic")
                        expect(build["2"]).to.equal("skin")
                    end
                end
                for _, count in pairs(counts) do expect(count).to.equal(3) end
                expect(table.Count(counts)).to.equal(6)
            end
        },
        {
            name = "Generate: at most two functional attachments per build, never ammo or perks",
            func = function()
                local input = api()
                input.slots = function()
                    ---@type PW.Slot[]
                    local slots = {}
                    for i = 1, 5 do slots[i] = { id = tostring(i), name = "Slot " .. i, cosmetic = false,
                        default = "none" } end
                    return slots
                end
                input.options = function(_, slot)
                    return { { id = "ammo_" .. slot, name = "Ammo", cosmetic = false },
                        { id = "optic_" .. slot, name = "Optic", cosmetic = false } }
                end
                input.role = function(id) return string.StartsWith(id, "optic_") and "optic" or nil end
                for _, entry in ipairs(complete(input).entries) do
                    local builds = (entry.loadout.builds or {}) --[[@as table<string, PW.Build>]]
                    for _, build in pairs(builds) do
                        expect(table.Count(build) <= 2).to.beTrue()
                        for _, option in pairs(build) do
                            expect(string.StartsWith(tostring(option), "optic_")).to.beTrue()
                        end
                    end
                end
            end
        },
        {
            name = "Roles: optics, muzzles, grips, stocks and lasers by MW category; skins are camo; the rest none",
            func = function()
                expect(lib().OptionRole({ Category = "Optics" })).to.equal("optic")
                expect(lib().OptionRole({ Category = "Muzzle Devices" })).to.equal("muzzle")
                expect(lib().OptionRole({ Category = "Rear Grips" })).to.equal("grip")
                expect(lib().OptionRole({ Category = "Stocks" })).to.equal("stock")
                expect(lib().OptionRole({ Category = "Lasers" })).to.equal("laser")
                expect(lib().OptionRole({ Category = "Skins", CosmeticChange = true })).to.equal("camo")
                expect(lib().OptionRole({ Category = "Ammunition" })).to.beNil()
                expect(lib().OptionRole({ Category = "Magazines" })).to.beNil()
                expect(lib().OptionRole({ Category = "Perks" })).to.beNil()
                expect(lib().OptionRole({ Category = "Underbarrel" })).to.beNil()
                expect(lib().OptionRole({})).to.beNil()
                expect(lib().OptionRole(nil)).to.beNil()
            end
        },
        {
            name = "Describe: guns with a category join, knives by sub-category or hold type, launchers never",
            func = function()
                expect(must(lib().DescribeWeapon("mg_m4", "ar", "gun", {})).category).to.equal("ar")
                expect(lib().DescribeWeapon("mg_rpg", "special", "launcher", { UseLauncherLogic = true })).to.beNil()
                expect(lib().DescribeWeapon("mg_xbow", "sniper", "gun", { Projectile = { Speed = 100 } })).to.beNil()
                expect(must(lib().DescribeWeapon("mg_knife", nil, "melee", { SubCategory = "Melee",
                    HoldType = "knife" })).knife).to.beTrue()
                expect(must(lib().DescribeWeapon("mg_bat", nil, "melee", { HoldType = "melee2" })).knife).to.beFalse()
                expect(lib().DescribeWeapon("mg_nade", nil, "throwable", {})).to.beNil()
            end
        },
        {
            name = "Knife fallback: without an own knife all 18 candidates take the fallback knife, pistol included",
            func = function()
                local input = api()
                local weapons = input.weapons()
                table.remove(weapons)
                input.weapons = function() return weapons end
                local entries = complete(input).entries
                expect(#entries).to.equal(18)
                local pistols = 0
                for _, entry in ipairs(entries) do
                    expect(entry.loadout.melee).to.equal("fallback_knife")
                    if entry.category == "pistol" then pistols = pistols + 1 end
                end
                expect(pistols).to.equal(3)
                -- The last-resort safety net: no knife anywhere (not even the core default) drops the pistol builds.
                input.fallbackKnives = function() return {} end
                local bare = complete(input).entries
                expect(#bare).to.equal(15)
                for _, entry in ipairs(bare) do expect(entry.category ~= "pistol").to.beTrue() end
            end
        },
        {
            name = "Unavailable and cache: no weapons, no MW Base and map changes keep the generated pool empty",
            func = function()
                local input = api()
                input.weapons = function() return {} end
                expect(#complete(input).entries).to.equal(0)
                expect(lib().Available(nil, nil)).to.beFalse()
                local state = complete()
                expect(#lib().Candidates(state, "map_a", true)).to.equal(18)
                expect(#lib().Candidates(state, "map_a", false)).to.equal(0)
                expect(#lib().Candidates(state, "map_b", true)).to.equal(0)
                expect(lib().Keep(state, "map_b")).to.beNil()
                local pending = lib().New("map_a", api())
                expect(must(lib().Keep(pending, "map_a")).status).to.equal("failed")
            end
        },
        {
            name = "Setting: default-on match bool bots_mwbase_loadouts.generate in the schema",
            func = function()
                local module = must(PW.Modules.Get("bots_mwbase_loadouts")) --[[@as PW.Module]]
                local setting = must(module.Settings).generate --[[@as PW.SettingDecl]]
                expect(setting.type).to.equal("bool")
                expect(setting.default).to.beTrue()
                expect(setting.scope).to.equal("match")
                expect(setting.label).to.equal("Generate MW Base loadouts")
            end
        }
    }
}
