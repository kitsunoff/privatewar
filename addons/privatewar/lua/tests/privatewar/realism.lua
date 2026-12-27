-- The declaration belongs to the optional integration. The core has no fallback Realism entry.
local function definition() return assert(PW.Playlists).GetStored("realism") end

---@return PW.PlaylistWeaponFact[]
local function catalog()
    return {
        { adapter = "arc9", class = "arc9_fas_ak47", category = "ar", primary = true, level = 1 },
        { adapter = "arc9", class = "arc9_fas_bizon", category = "smg", primary = true, level = 1 },
        { adapter = "arc9", class = "arc9_fas_m3super90", category = "shotgun", primary = true, level = 1 },
        { adapter = "arc9", class = "arc9_fas_sks", category = "sniper", primary = true, level = 1 },
        { adapter = "arc9", class = "arc9_fas_m4a1", category = "ar", primary = true, level = 309 },
        { adapter = "arc9", class = "arc9_fas_m79", category = "special", level = 1 }
    }
end

return {
    groupName = "PW GMOD REALISM playlist",
    cases = {
        {
            name = "No unrelated ARC9 or foreign adapter substitutes for FAS; sample only fitting objectives",
            func = function()
                local def = definition()
                if def == nil then
                    expect(file.Exists("privatewar/playlists/realism.lua", "LUA")).to.beFalse()
                    return
                end
                local lib = assert(PW.Playlist)
                local data = assert(lib.Resolve(def, {}))
                expect(def._ReducedRules).to.beTrue()
                expect(data.Name).to.equal("GMOD REALISM")
                expect(data.Modes).to.deepEqual({ dom = 1, hardpoint = 1, snd = 1 })
                expect(data.Settings).to.deepEqual({})
                expect(def._BorrowPresetLevels == true).to.beFalse()
                local foreign = {
                    { adapter = "arc9", class = "arc9_go_ak47", category = "ar", level = 1 },
                    { adapter = "tfa", class = "arc9_fas_rifle", category = "ar", level = 1 },
                    { adapter = "arc9", class = "arc9_fast_m4", category = "ar", level = 1 }
                }
                expect(lib._ResolvePool(data.Weapons, foreign) == nil).to.beTrue()
                local pool = catalog()
                table.Add(pool, foreign)
                local members = assert(lib._ResolvePool(data.Weapons, pool))
                expect(table.Count(members)).to.equal(6)
                for _, w in ipairs(foreign) do expect(members[w.class] == nil).to.beTrue() end
                local pick = lib.Sample(data, { rng = function() return 0 end, maps = { "gm_a", "gm_b" },
                    fits = function(mode, map) return mode == "dom" and map == "gm_b" end })
                expect(pick).to.deepEqual({ mode = "dom", map = "gm_b" })
            end
        },
        {
            name = "Five distinct FAS starters follow changed level-one assignments without loans",
            func = function()
                local def = definition()
                if def == nil then
                    expect(file.Exists("privatewar/playlists/realism.lua", "LUA")).to.beFalse()
                    return
                end
                local lib = assert(PW.Playlist)
                local pool = catalog()
                local members = assert(lib._ResolvePool(def.Weapons, pool))
                local classes = def.Classes --[[@as PW.PlaylistClassResolver]]
                local presets = classes(pool, members)
                expect(#presets).to.equal(5)
                ---@type table<string, boolean>
                local seen = {}
                for _, preset in ipairs(presets) do
                    local value = preset.Loadout --[[@as table<string, string>]]
                    expect(members[value.primary]).to.beTrue()
                    expect(value.primary ~= "arc9_fas_m79" and value.primary ~= "arc9_fas_m4a1").to.beTrue()
                    expect(value.secondary == nil and value.melee == nil and value.builds == nil).to.beTrue()
                    local key = value.primary .. ":" .. value.perk1 .. ":" .. tostring(value.tactical)
                        .. ":" .. tostring(value.lethal)
                    expect(seen[key] == nil).to.beTrue()
                    seen[key] = true
                end
                pool[1].level, pool[5].level = 300, 1
                expect(classes(pool, members)[1].Loadout.primary).to.equal("arc9_fas_m4a1")
                for _, w in ipairs(pool) do w.level = 25 end
                expect(#classes(pool, members)).to.equal(0)
            end
        }
    }
}
