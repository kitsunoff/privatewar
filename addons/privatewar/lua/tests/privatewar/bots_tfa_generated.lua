-- Generated TFA bot loadouts (T-3.7; changes/planned/tfa-integration.md sections 5.8 and 8.5): bot-only data, never
-- registered classes. All engine dependencies are injected here; the cases need only the addon privatewar-tfa.

---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value")
    return value
end

---@return PW.TfaBotLoadoutsLib
local function lib()
    return must(PW.TfaBotLoadouts)
end

---@return PW.TfaBotGenerationApi
local function api()
    return {
        weapons = function()
            ---@type PW.TfaBotWeapon[]
            local out = {}
            for _, category in ipairs({ "smg", "ar", "shotgun", "lmg", "sniper", "pistol" }) do
                out[#out + 1] = { class = "w_" .. category, category = category, knife = false }
            end
            out[#out + 1] = { class = "knife", knife = true }
            return out
        end,
        slots = function() return { { id = "1", name = "Optic", cosmetic = false },
            { id = "2", name = "Camo", cosmetic = true } } end,
        options = function(_, slot)
            if slot == "2" then return { { id = "camo", name = "Camo", cosmetic = true } } end
            return { { id = "optic", name = "Optic", cosmetic = false },
                { id = "receiver", name = "Receiver", cosmetic = false } }
        end,
        role = function(id) return id == "camo" and "camo" or (id == "optic" and "optic" or nil) end,
        validate = function(_, build) return table.Copy(build), {} end,
        fallbackKnives = function() return { "fallback_knife" } end,
        random = function(n) return n end
    }
end

---@param input? PW.TfaBotGenerationApi
---@return PW.TfaBotGenerationState
local function complete(input)
    local state = lib().New("map_a", input or api())
    for _ = 1, 10000 do
        lib().Step(state, function() return 0 end, 0.001, 8)
        if state.status ~= "working" then break end
    end
    return state
end

---@param id string
---@param weaponTable table<string, any>
---@param slotName? string
---@return string?
local function role(id, weaponTable, slotName)
    return lib().OptionRole({ WeaponTable = weaponTable }, slotName, id)
end

local functional = { Primary = { Spread = 0.01 } }

return {
    groupName = "PW generated TFA bot loadouts",
    skip = function()
        if PW.TfaBotLoadouts ~= nil then return false end
        print("[PW] tfa: generated bot loadout cases SKIPPED: the addon privatewar-tfa is not mounted")
        return true
    end,
    cases = {
        {
            name = "Generate: 18 additive candidates, three per archetype, coherent slots and pistol-only knife",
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
                    expect(string.StartsWith(entry.ref, "generated:tfa:" .. category .. ":")).to.beTrue()
                    expect(string.StartsWith(entry.name, "TFA " .. category .. " ")).to.beTrue()
                    expect(entry.loadout.melee).to.equal("knife")
                    expect(entry.loadout.lethal).to.equal("frag")
                    expect(entry.loadout.tactical).to.equal("flash")
                    if entry.category == "pistol" then
                        expect(entry.loadout.primary).to.beNil()
                        expect(entry.loadout.secondary).to.equal("w_pistol")
                        expect(entry.loadout.perk1).to.equal("flak_jacket")
                        expect(entry.loadout.perk3).to.equal("adrenaline")
                    end
                    local builds = (entry.loadout.builds or {}) --[[@as table<string, PW.Build>]]
                    for _, build in pairs(builds) do
                        expect(build["1"]).to.equal("optic")
                        expect(build["2"]).to.equal("camo")
                    end
                end
                for _, count in pairs(counts) do expect(count).to.equal(3) end
                expect(table.Count(counts)).to.equal(6)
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
            end
        },
        {
            name = "Unavailable: zero weapons, missing TFA and no knife anywhere preserve an empty generated pool",
            func = function()
                local input = api()
                input.weapons = function() return {} end
                expect(#complete(input).entries).to.equal(0)
                expect(lib().Available(nil, nil)).to.beFalse()
                local noKnife = api()
                local weapons = noKnife.weapons()
                table.remove(weapons)
                noKnife.weapons = function() return weapons end
                noKnife.fallbackKnives = function() return {} end
                local entries = complete(noKnife).entries
                expect(#entries).to.equal(15)
                for _, entry in ipairs(entries) do expect(entry.category ~= "pistol").to.beTrue() end
                -- Projectile guns, grenades and bows never join; a melee weapon is a knife by flag or hold type.
                expect(lib().DescribeWeapon("tfa_rpg", "special", "gun", { Primary = { Projectile = "rocket" } }))
                    .to.beNil()
                expect(lib().DescribeWeapon("tfa_nade", nil, "throwable", { IsGrenade = true })).to.beNil()
                expect(lib().DescribeWeapon("tfa_bow", "special", "gun", { IsBow = true })).to.beNil()
                expect(must(lib().DescribeWeapon("tfa_knife", nil, "melee", { IsKnife = true })).knife).to.beTrue()
                expect(must(lib().DescribeWeapon("tfa_k", nil, "melee", { HoldType = "knife" })).knife).to.beTrue()
                expect(must(lib().DescribeWeapon("tfa_ar", "ar", "gun", {})).category).to.equal("ar")
            end
        },
        {
            name = "Roles: optics, muzzles, grips and lasers only; never ammo, magazines or underbarrel launchers",
            func = function()
                expect(role("iw3_camo_gold", { Skin = 6 })).to.equal("camo")
                expect(role("ins2_si_eotech", functional)).to.equal("optic")
                expect(role("iw3_att_acog", functional, "Optic")).to.equal("optic")
                expect(role("iw3_att_silencer", functional, "Optic")).to.equal("muzzle")
                expect(role("ins2_fg_grip", functional)).to.equal("grip")
                expect(role("iw3_att_laser", functional)).to.equal("laser")
                expect(role("am_magnum", functional)).to.beNil()
                expect(role("ins2_mag_ext_rifle_30rd", functional)).to.beNil()
                expect(role("ins2_gl_m203", functional)).to.beNil()
                -- A launcher in a mixed slot named after its sights is not an optic.
                expect(role("iw3_att_grenade", functional, "Optic")).to.beNil()
                expect(lib().OptionRole({ WeaponTable = functional }, "Grip", nil)).to.equal("grip")
                expect(lib().OptionRole({ WeaponTable = functional }, "Slot 4", nil)).to.beNil()
                expect(lib().OptionRole(nil, "Optic", "si_acog")).to.beNil()
            end
        },
        {
            name = "Async: incomplete and failed jobs never publish a partial pool, errors remain isolated",
            func = function()
                local input = api()
                local calls = 0
                input.slots = function()
                    calls = calls + 1
                    if calls > 3 then error("injected discovery failure") end
                    return {}
                end
                local state = lib().New("map_a", input)
                lib().Step(state, function() return 0 end, 0.001, 1)
                expect(state.status).to.equal("working")
                expect(#lib().Candidates(state, "map_a", true)).to.equal(0)
                for _ = 1, 100 do lib().Step(state, function() return 0 end, 0.001, 8) end
                expect(state.status).to.equal("failed")
                expect(#state.entries).to.equal(0)
                expect(#lib().Candidates(state, "map_a", true)).to.equal(0)
                -- The time slice and resume count cap each step.
                local slow = lib().New("map_a", api())
                local clock = 0
                local function now() clock = clock + 0.0006 return clock end
                expect(lib().Step(slow, now, 0.001, 32) <= 2).to.beTrue()
                expect(lib().Step(slow, function() return 0 end, 0.001, 3)).to.equal(3)
            end
        },
        {
            name = "Cache: matches and settings reuse exact data; map change and reload invalidate safely",
            func = function()
                local state = complete()
                local first = lib().Candidates(state, "map_a", true)
                expect(first == lib().Candidates(state, "map_a", true)).to.beTrue()
                expect(#lib().Candidates(state, "map_a", false)).to.equal(0)
                expect(#lib().Candidates(state, "map_b", true)).to.equal(0)
                expect(lib().Keep(state, "map_a") == state).to.beTrue()
                expect(lib().Keep(state, "map_b")).to.beNil()
                state.version = -1
                expect(must(lib().Keep(state, "map_a")).status).to.equal("stale")
                local pending = lib().New("map_a", api())
                expect(must(lib().Keep(pending, "map_a")).status).to.equal("failed")
            end
        },
        {
            name = "Setting: default-on match bool is exposed through schema without changing bots.classes sources",
            func = function()
                local module = must(PW.Modules.Get("bots_tfa_loadouts")) --[[@as PW.Module]]
                local setting = must(module.Settings).generate --[[@as PW.SettingDecl]]
                expect(setting.type).to.equal("bool")
                expect(setting.default).to.beTrue()
                expect(setting.scope).to.equal("match")
                expect(setting.label).to.equal("Generate TFA loadouts")
                expect(must(PW.BotLoadouts).Sources({})).to.deepEqual({ preset = false, players = false })
            end
        }
    }
}
