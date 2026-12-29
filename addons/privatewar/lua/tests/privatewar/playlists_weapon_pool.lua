---@alias PW.TestWeapon { ClassName: string, Category: string, Unlock: PW.UnlockField, Price: number?, Cost: number? }
local function playlists() return assert(PW.Playlist) end

---@return PW.PlaylistWeaponFact[]
local function catalog()
    return {
        { class = "arc9_fake", adapter = "tfa", category = "ar", primary = true, level = 1 },
        { class = "foreign_name", adapter = "arc9", category = "ar", primary = true, level = 1 },
        { class = "arc9_smg", adapter = "arc9", category = "smg", primary = true, level = 2 },
        { class = "arc9_sidearm", adapter = "arc9", category = "pistol", secondary = true, level = 1 },
        { class = "arc9_backup", adapter = "arc9", category = "pistol", secondary = true, level = 1 },
        { class = "arc9_long", adapter = "arc9", category = "sniper", primary = true, level = 3 }
    }
end

return {
    groupName = "Weapon playlist pools",
    cases = {
        {
            name = "Weapon pool: exact adapter ID, class ID and literal prefix intersect installed catalog",
            func = function()
                local facts = catalog()
                local membership = assert(playlists()._ResolvePool({ bases = { "arc9" } }, facts))
                expect(membership.foreign_name).to.beTrue()
                expect(membership.arc9_fake).to.beNil()
                expect(table.Count(membership)).to.equal(5)
                expect(playlists()._ResolvePool({ classes = { "foreign_name", "missing" } }, facts))
                    .to.deepEqual({ foreign_name = true })
                expect(playlists()._ResolvePool({ prefixes = { "arc9_s" } }, facts))
                    .to.deepEqual({ arc9_smg = true, arc9_sidearm = true })
            end
        },
        {
            name = "Weapon pool: newly enabled catalog and a pending higher-priority adapter are refused before apply",
            func = function()
                local lib = playlists()
                local blocked = "disabled by its enable ConVar"
                ---@type string?, string?
                local adapterReason, weaponReason = blocked, blocked
                local adapters = { GetList = function() return { { ClassName = "higher", Priority = 100 } } end,
                    _DisabledReason = function() return adapterReason end }
                local weapons = { GetList = function() return { { ClassName = "new_weapon" } } end,
                    _DisabledReason = function() return weaponReason end }
                local registries = { weapon_adapters = adapters, weapons = weapons } --[[@as any]]
                expect(lib._WeaponEnableMatches(registries, function(kind, _) return kind == "weapon_adapters" end,
                    blocked)).to.beFalse()
                expect(lib._WeaponEnableMatches(registries, function(kind, _) return kind == "weapons" end,
                    blocked)).to.beFalse()
                adapterReason, weaponReason = nil, nil
                expect(lib._WeaponEnableMatches(registries, function() return true end, blocked)).to.beTrue()
                expect(lib._WeaponEnableMatches(registries, function() return false end, blocked)).to.beFalse()
            end
        },
        {
            name = "Weapon pool: canonical fingerprint binds adapter identity and ordered presets, not table order",
            func = function()
                local lib = playlists()
                local facts = catalog()
                local members = assert(lib._ResolvePool({ bases = { "arc9" } }, facts))
                local presets = assert(lib._GeneratePresets(members, facts, function() return true end))
                ---@type table<string, string>
                local adapters = {}
                for _, fact in ipairs(facts) do adapters[fact.class] = fact.adapter end
                ---@type PW.PlaylistWeaponScope
                local scope = { reason = "Test pool", members = members, presets = presets,
                    current = function() return true end }
                local digest = assert(lib._WeaponFingerprint(scope, adapters))
                expect(#digest).to.equal(64)
                local reordered = table.Copy(scope) --[[@as PW.PlaylistWeaponScope]]
                local first = reordered.presets[1].Loadout
                first.primary, first.secondary = nil, nil
                first.secondary = presets[1].Loadout.secondary
                first.primary = presets[1].Loadout.primary
                expect(lib._WeaponFingerprint(reordered, adapters)).to.equal(digest)
                reordered.presets[1], reordered.presets[2] = reordered.presets[2], reordered.presets[1]
                expect(lib._WeaponFingerprint(reordered, adapters)).notTo.equal(digest)
                adapters.foreign_name = "other"
                expect(lib._WeaponFingerprint(scope, adapters)).notTo.equal(digest)
                adapters.foreign_name = nil
                expect(lib._WeaponFingerprint(scope, adapters)).to.beNil()
            end
        },
        {
            name = "Weapon pool: malformed selectors, missing base and invalid predicate results fail closed",
            func = function()
                local facts = catalog()
                expect(playlists()._ResolvePool({ bases = { "not_installed" } }, facts)).to.beNil()
                expect(playlists()._ResolvePool({ bases = { "arc9" }, classes = { "arc9_fake" } }, facts)).to.beNil()
                expect(playlists()._ResolvePool({ prefixes = { "" } }, facts)).to.beNil()
                expect(playlists()._ResolvePool({ classes = { [2] = "foreign_name" } }, facts)).to.beNil()
                expect(playlists()._ResolvePool(function() return "yes" end, facts)).to.beNil()
                expect(playlists()._ResolvePool(function() error("bad provider") end, facts)).to.beNil()
                expect(playlists()._ResolvePool(function(class, weapon)
                    return class == "foreign_name" and weapon.adapter == "arc9"
                end, facts)).to.deepEqual({ foreign_name = true })
            end
        },
        {
            name = "Weapon pool: byte-stable unique presets fall back within the pool when categories are missing",
            func = function()
                local facts = catalog()
                local membership = assert(playlists()._ResolvePool({ bases = { "arc9" } }, facts))
                local function allow() return true end
                local a = assert(playlists()._GeneratePresets(membership, facts, allow))
                local b = assert(playlists()._GeneratePresets(membership, table.Reverse(facts), allow))
                expect(#a).to.equal(5)
                expect(util.TableToJSON(a)).to.equal(util.TableToJSON(b))
                expect(a[1].Loadout).to.deepEqual({ primary = "foreign_name", secondary = "arc9_backup" })
                expect(a[2].Loadout).to.deepEqual({ primary = "arc9_smg", secondary = "arc9_backup" })
                ---@type table<string, boolean>
                local seen = {}
                for _, preset in ipairs(a) do
                    local key = tostring(preset.Loadout.primary) .. ":" .. tostring(preset.Loadout.secondary)
                    expect(seen[key]).to.beNil()
                    seen[key] = true
                    expect(membership[preset.Loadout.primary]).to.beTrue()
                    expect(membership[preset.Loadout.secondary]).to.beTrue()
                end
            end
        },
        {
            name = "Weapon pool: a primary-only fallback is legal when no pistol from the base is available",
            func = function()
                local facts = catalog()
                facts[#facts + 1] = { class = "extra_a", adapter = "arc9", category = "ar", primary = true, level = 1 }
                facts[#facts + 1] = { class = "extra_b", adapter = "arc9", category = "ar", primary = true, level = 1 }
                local membership = assert(playlists()._ResolvePool(function(_, weapon)
                    return weapon.adapter == "arc9" and weapon.primary == true
                end, facts))
                local presets = assert(playlists()._GeneratePresets(membership, facts, function() return true end))
                expect(#presets).to.equal(5)
                for _, preset in ipairs(presets) do expect(preset.Loadout.secondary).to.beNil() end
            end
        },
        {
            name = "Weapon pool: a legal second sidearm preserves each generated archetype",
            func = function()
                local lib = playlists()
                local facts = catalog()
                facts[#facts + 1] = { class = "arc9_bare_only", adapter = "arc9", category = "ar",
                    primary = true, level = 1 }
                facts[#facts + 1] = { class = "arc9_shotgun", adapter = "arc9", category = "shotgun",
                    primary = true, level = 1 }
                facts[#facts + 1] = { class = "arc9_support", adapter = "arc9", category = "lmg",
                    primary = true, level = 1 }
                local membership = assert(lib._ResolvePool({ bases = { "arc9" } }, facts))
                local presets = assert(lib._GeneratePresets(membership, facts, function(loadout)
                    return loadout.secondary == nil
                        or (loadout.primary ~= "arc9_bare_only" and loadout.secondary == "arc9_sidearm")
                end))
                expect(presets[1].Loadout.primary).to.equal("foreign_name")
                local names = { "Assault", "Close Quarters", "Run and Gun", "Support", "Marksman" }
                for index, name in ipairs(names) do
                    expect(presets[index].Name).to.equal(name)
                    expect(presets[index].Loadout.secondary).to.equal("arc9_sidearm")
                end
            end
        },
        {
            name = "Weapon pool: rejected sidearms fall back by archetype before using global reserves",
            func = function()
                local lib = playlists()
                local facts = catalog()
                for index = 1, 4 do
                    facts[#facts + 1] = { class = "arc9_ar_" .. index, adapter = "arc9", category = "ar",
                        primary = true, level = 1 }
                end
                facts[#facts + 1] = { class = "arc9_shotgun", adapter = "arc9", category = "shotgun",
                    primary = true, level = 1 }
                facts[#facts + 1] = { class = "arc9_support", adapter = "arc9", category = "lmg",
                    primary = true, level = 1 }
                local membership = assert(lib._ResolvePool({ bases = { "arc9" } }, facts))
                local presets = assert(lib._GeneratePresets(membership, facts, function(loadout)
                    return loadout.secondary == nil
                end))
                local expected = {
                    { "Assault", "arc9_ar_1" }, { "Close Quarters", "arc9_shotgun" }, { "Run and Gun", "arc9_smg" },
                    { "Support", "arc9_support" }, { "Marksman", "arc9_long" }
                }
                for index, row in ipairs(expected) do
                    expect(presets[index].Name).to.equal(row[1])
                    expect(presets[index].Loadout).to.deepEqual({ primary = row[2] })
                end
                local pistols = assert(lib._ResolvePool({ classes = { "arc9_backup", "arc9_sidearm" } }, facts))
                expect(lib._GeneratePresets(pistols, facts, function() return true end)).to.beNil()
            end
        },
        {
            name = "Weapon pool: only official generated scopes admit level-only weapons and bind the continuation",
            func = function()
                local lib, loadout = playlists(), PW.Loadout
                local adapter = { ClassName = "arc9", IsValid = function() return true end }
                local registry = assert(PW.Weapons)
                ---@type PW.TestWeapon[]
                local roster = {}
                for index = 1, 5 do
                    roster[index] = { ClassName = "pwt_borrow_" .. index, Category = "ar", Unlock = index + 1 }
                end
                local fifth = roster[5]
                local budget = 10
                stub(registry, "GetEnabledList").with(function() return roster end)
                stub(PW.Adapters, "For").with(function() return adapter end)
                stub(PW, "Call").with(function() return true end)
                stub(lib, "_WeaponEnableMatches").with(function() return true end)
                stub(loadout, "_RegistryLookup").with(function(_, class)
                    for _, weapon in ipairs(roster) do if weapon.ClassName == class then return weapon end end
                end)
                local visible = assert(PW.Settings._CheckDef("panel", "modules", "visible",
                    { type = "bool", default = true, weaponPlaylist = true }))
                local definitions = table.Copy(PW.Settings._CurrentIndex()) --[[@as PW.SettingIndex]]
                definitions[visible.id] = visible
                stub(PW.Settings, "_CurrentIndex").with(function() return definitions end)
                ---@type table<string, boolean>
                local blocked = {}
                stub(PW.Settings, "_ForFile").with(function()
                    return { ["loadout.budget"] = budget, ["loadout.bannedweapons"] = blocked, [visible.id] = true }
                end)
                ---@type PW.PlaylistEntry
                local entry = { id = "arc9_only", source = "lua", Name = "ARC9 Only", Modes = { tdm = 1 },
                    Settings = {}, Weapons = { bases = { "arc9" } }, _BorrowPresetLevels = true }
                local scope = assert(lib._BuildWeaponScope(entry))
                expect(#scope.presets).to.equal(5)
                expect(scope.presets[1].Loadout.primary).to.equal(roster[1].ClassName)
                expect(lib._BuildWeaponScope(entry).digest).to.equal(scope.digest)
                entry.id = "third_party_only"
                expect(lib._BuildWeaponScope(entry)).to.beNil()
                entry.id = "arc9_only"
                entry.Weapons = { prefixes = { "pwt_borrow_" } }
                expect(lib._BuildWeaponScope(entry)).to.beNil()
                entry.Weapons = { bases = { "arc9" } }
                entry.Classes = function() return scope.presets end
                expect(lib._BuildWeaponScope(entry)).to.beNil()
                entry.Classes = nil
                fifth.Price = 100
                expect(lib._BuildWeaponScope(entry)).to.beNil()
                fifth.Price, fifth.Unlock = nil, { level = 6, reward = "pass" }
                expect(lib._BuildWeaponScope(entry)).to.beNil()
                fifth.Unlock, fifth.Cost, budget = 6, 2, 1
                expect(lib._BuildWeaponScope(entry)).to.beNil()
                fifth.Cost, budget = 1, 10
                for _, weapon in ipairs(roster) do weapon.Unlock = 1 end
                local borrowed = assert(lib._BuildWeaponScope(entry))
                entry.id = "third_party_only"
                local ordinary = assert(lib._BuildWeaponScope(entry))
                expect(borrowed.presets).to.deepEqual(ordinary.presets)
                expect(borrowed.digest).notTo.equal(ordinary.digest)
                entry.id, entry.Settings = "arc9_only", { [visible.id] = false }
                entry.RequiredModules = { "panel" }
                local context = loadout._Context
                ---@type boolean?
                local effective
                stub(loadout, "_Context").with(function(read, lookup)
                    effective = read(visible.id) --[[@as boolean?]]
                    return context(read, lookup)
                end)
                local composed = assert(lib._BuildWeaponScope(entry))
                expect(effective).to.beFalse()
                expect(composed.presetLevels).to.beFalse()
                expect(composed.presets).to.deepEqual(ordinary.presets)
                expect(assert(composed.overrides)[visible.id]).to.beFalse()
                fifth.Unlock = 2
                expect(lib._BuildWeaponScope(entry)).to.beNil()
                fifth.Unlock = 1
                blocked[fifth.ClassName] = true
                expect(lib._BuildWeaponScope(entry)).to.beNil()
                blocked[fifth.ClassName] = nil
                budget, fifth.Cost = 1, 2
                expect(lib._BuildWeaponScope(entry)).to.beNil()
            end
        },
        {
            name = "Weapon pool: production admission refuses a curated perk from the wrong slot group",
            func = function()
                local lib = playlists()
                stub(PW.Settings, "_ForFile").with(function() return {} end)
                stub(lib, "_WeaponEnableMatches").with(function() return true end)
                local perk = "ready_up"
                ---@type PW.PlaylistEntry
                local entry = { id = "test_perk_group", source = "lua", Name = "Perk group test",
                    Modes = { tdm = 1 }, Settings = {}, Weapons = { classes = { "weapon_smg1" } },
                    Classes = function()
                        ---@type { Name: string, Loadout: PW.Loadout }[]
                        local presets = {}
                        for index = 1, 5 do
                            presets[index] = { Name = "Preset " .. index,
                                Loadout = { primary = "weapon_smg1", perk1 = perk } }
                        end
                        return presets
                    end }
                expect(assert(lib._BuildWeaponScope(entry)).presets[1].Loadout.perk1).to.equal("ready_up")
                perk = "sleight_of_hand"
                local invalid, reason = lib._BuildWeaponScope(entry)
                expect(invalid).to.beNil()
                expect(reason).to.equal("Classes includes an ineligible or locked preset")
            end
        },
        {
            name = "Weapon pool: fewer than five eligible combinations never duplicate or silently broaden admission",
            func = function()
                local facts = catalog()
                local membership = assert(playlists()._ResolvePool({ bases = { "arc9" } }, facts))
                expect(playlists()._GeneratePresets(membership, facts, function(loadout)
                    return loadout.secondary == "arc9_backup"
                end)).to.beNil()
            end
        }
    }
}
