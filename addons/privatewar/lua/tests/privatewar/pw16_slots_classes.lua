-- PW16 integration at the existing saved-class, playlist and applied-loadout boundaries.

---@return PW.LoadoutWriter, PW.LoadoutReader, integer[]
local function wire()
    ---@type any[]
    local data = {}
    ---@type integer[]
    local widths = {}
    local cursor = 0
    ---@param value any
    local function push(value) data[#data + 1] = value end
    ---@return any
    local function pop()
        cursor = cursor + 1
        assert(data[cursor] ~= nil, "reader exceeded the encoded packet")
        return data[cursor]
    end
    return {
        uint = function(value, width)
            assert(value >= 0 and value < 2 ^ width)
            widths[#widths + 1] = width
            push({ value, width })
        end,
        string = push,
        bool = push
    }, {
        uint = function(width)
            local item = pop() --[[@as integer[] ]]
            assert(item[2] == width)
            return item[1]
        end,
        string = pop,
        bool = pop
    }, widths
end

---@return PW.Loadout
local function portable()
    return { primary = "weapon_smg1", tactical = { "flash", "pwt_stim" }, perk1 = "ready_up",
        wildcard = { "double_tactical", "specialist" }, specialist = { "stockpile", "soft_landing", "fleet_foot" } }
end

---@param hasStim boolean
---@return PW.LoadoutLookup
local function catalogue(hasStim)
    return function(kind, id)
        if kind == "equipment" and id == "pwt_stim" then
            return hasStim and { Category = "tactical", Cost = 1 } or nil
        end
        if kind == "equipment" and id == "pwt_extra" then return { Category = "tactical" } end
        return PW.Loadout._RegistryLookup(kind, id)
    end
end

---@param isBot? boolean
---@return Player
local function actor(isBot)
    return { IsValid = function() return isBot == true end, IsBot = function() return isBot == true end,
        Nick = function() return "PW16 class fixture" end, StripWeapons = function() end,
        RemoveAllAmmo = function() end } --[[@as Player]]
end

return {
    groupName = "PW16 saved and applied classes",
    beforeEach = function(state)
        state.previousNet, state.previousClasses = PW._Net, PW._LoadoutClasses
    end,
    afterEach = function(state)
        PW._Net, PW._LoadoutClasses = state.previousNet, state.previousClasses
    end,
    cases = {
        {
            name = "Applied identity: copied kits and single-pick encodings agree; order and builds matter",
            func = function()
                local a = portable()
                a.builds = { primary = { muzzle = false, optic = "pwt_scope" } }
                local b = table.Copy(a)
                b.perk1 = { "ready_up" }
                expect(PW.Loadout.SameApplied(a, b)).to.beTrue()
                b.tactical = { "pwt_stim", "flash" }
                expect(PW.Loadout.SameApplied(a, b)).to.beFalse()
                b = table.Copy(a)
                b.specialist = { "fleet_foot", "stockpile", "soft_landing" }
                expect(PW.Loadout.SameApplied(a, b)).to.beFalse()
                b = table.Copy(a)
                b.builds = { primary = { optic = "pwt_scope" } }
                expect(PW.Loadout.SameApplied(a, b)).to.beFalse()
                expect(PW.Loadout.SameApplied(a, nil)).to.beFalse()
                local legacy = { wildcard = "perk_greed", perk1 = { "ready_up", "ready_up" } }
                local lib = PW.Loadout
                expect(lib._AppliedLoadout(PW._Loadout.slots, legacy, lib._RegistryLookup) == legacy).to.beTrue()
            end
        },
        {
            name = "JSON, upload and state carry ordered picks at existing wire widths and retain legacy Classic data",
            func = function()
                local lib, ui = PW.Loadout, assert(PW.LoadoutUI)
                local legacy = { primary = "weapon_smg1", lethal = "frag", tactical = "flash", streak1 = "uav" }
                local entries = {
                    { name = "Specialist", loadout = portable() }, { name = "Classic", loadout = legacy }
                }
                local raw = ui.ToFile(entries)
                local onDisk = assert(util.TableToJSON(raw))
                local decoded = assert(util.JSONToTable(onDisk))
                expect(lib._ClassesFromJson(decoded, 10)).to.deepEqual(entries)
                local writer, reader, widths = wire()
                lib._EncodeClasses(entries, writer)
                expect(widths).to.deepEqual({ 5, 4, 3, 3, 3, 3, 3, 3, 4, 3, 3, 3, 3, 3 })
                expect(lib._DecodeClasses(reader, 10)).to.deepEqual(entries)
                ---@type PW.LoadoutClassState
                local state = { selected = "custom:1", entries = {
                    { ref = "custom:1", name = "Specialist", available = true, removed = {}, loadout = portable() },
                    { ref = "custom:2", name = "Classic", available = true, removed = {}, loadout = legacy }
                } }
                writer, reader, widths = wire()
                lib._EncodeClassState(state, writer)
                expect(widths).to.deepEqual({ 6, 5, 4, 3, 3, 3, 3, 3, 3, 5, 4, 3, 3, 3, 3, 3 })
                expect(lib._DecodeClassState(reader)).to.deepEqual(state)
            end
        },
        {
            name = "Class upload: reject oversize and repair absent items without rewriting the ordered original",
            func = function()
                local lib, netLib, ply = PW.Loadout, assert(PW.Net), actor()
                local original = portable()
                ---@type PW.LoadoutClassState[]
                local sent = {}
                local hasStim, reads = false, 0
                local clock = 10
                PW._Net = netLib._NewStore({ clock = function() return clock end, log = function() end })
                PW._LoadoutClasses = lib._NewClassStore({
                    read = function()
                        reads = reads + 1
                        return { { name = "Specialist", loadout = original } }
                    end,
                    context = function() return { lookup = catalogue(hasStim), budget = 10, maxattachments = 5 } end,
                    send = function(_, state) sent[#sent + 1] = state end
                })
                stub(assert(PW.Unlocks), "IsUnlocked").with(function() return true end)
                stub(assert(PW.Playlist), "_WeaponScope").with(function() return nil end)
                lib._RegisterClassNet(nil)
                local ok, why = netLib._Dispatch("pw_loadout_classes", 8 * (lib.ClassesMaxBytes + 1), ply)
                expect(ok).to.beFalse()
                expect(why).to.equal("length")
                expect(reads).to.equal(0)
                expect(#sent).to.equal(0)
                clock = clock + 10
                expect(netLib._Dispatch("pw_loadout_classes", 8 * lib.ClassesMaxBytes, ply)).to.beTrue()
                expect(reads).to.equal(1)
                expect(#sent).to.equal(1)
                local initial = sent[1].entries[1]
                expect(initial.available).to.beTrue()
                expect(lib._Items(initial.loadout.tactical)).to.deepEqual({ "flash" })
                expect(lib._Items(initial.loadout.specialist)).to.deepEqual(assert(lib._Items(original.specialist)))
                expect(table.concat(initial.removed, " "):find("pwt_stim", 1, true)).to.exist()
                expect(original).to.deepEqual(portable())
                expect(PW._LoadoutClasses.uploads[ply][1].loadout).to.deepEqual(portable())
                hasStim = true
                local restored = lib.ClassState(ply).entries[1]
                expect(restored.available).to.beTrue()
                expect(restored.loadout).to.deepEqual(portable())
                expect(#restored.removed).to.equal(0)
            end
        },
        {
            name = "Scoped playlist wins before wildcard repair and preserves the original unavailable class",
            func = function()
                local lib, ply = PW.Loadout, actor()
                local value = portable()
                value.wildcard = { "double_lethal", "double_tactical" }
                local reason = "Not allowed in PW16 restricted pool"
                stub(assert(PW.Playlist), "_WeaponScope").with(function()
                    return { reason = reason, members = {}, current = function() return false end, presets = {} }
                end)
                PW._LoadoutClasses = lib._NewClassStore({ send = function() end })
                lib._OnClasses(ply, { { name = "Foreign", loadout = value } })
                local ok, why = lib.Validate(ply, value, catalogue(true))
                expect(ok).to.beFalse()
                expect(why).to.equal(reason)
                local state = lib.ClassState(ply).entries[1]
                expect(state.available).to.beFalse()
                expect(state.reason).to.equal(reason)
                expect(state.loadout).to.deepEqual(value)
                expect(#state.removed).to.equal(0)
            end
        },
        {
            name = "Give: a mode override reaches owners without Classic rewards or a third equipment pick",
            func = function()
                local lib, ply = PW.Loadout, actor()
                stub(assert(PW.Playlist), "_WeaponScope").with(function() return nil end)
                stub(lib, "_GunsmithOnGive").with(function() end)
                local override = portable()
                override.primary = nil
                override.streak1 = "uav"
                override.lethal = "frag"
                override.tactical = { "pwt_stim", "flash", "pwt_extra" }
                stub(PW, "Ask").with(function(name)
                    if name == "PW_PlayerLoadout" then return override end
                end)
                local originalLookup = lib._RegistryLookup
                stub(lib, "_RegistryLookup").with(function(kind, id)
                    if kind == "equipment" and (id == "pwt_stim" or id == "pwt_extra") then
                        return { Category = "tactical" }
                    end
                    return originalLookup(kind, id)
                end)
                ---@type PW.Loadout?
                local applied
                stub(PW, "Notify").with(function(name, who, value)
                    if name == "PW_LoadoutGiven" and who == ply then applied = value end
                end)
                lib.SetClass(ply, { perk3 = "continuity" })
                local resolved, source = lib.Resolve(ply)
                expect(source).to.equal("mode")
                local original = table.Copy(override)
                lib.Give(ply, resolved)
                lib.SetClass(ply, nil)
                expect(applied).to.exist()
                if applied == nil then return end
                expect(lib._Items(applied.specialist)).to.deepEqual(assert(lib._Items(override.specialist)))
                expect(applied.streak1).to.beNil()
                expect(applied.lethal).to.beNil()
                expect(applied.tactical).to.deepEqual({ "pwt_stim", "flash" })
                expect(applied.perk3).to.beNil()
                expect(override).to.deepEqual(original)
            end
        },
        {
            name = "Trusted bot Give still removes deferred perks without the Specialist card and rejects a third pick",
            func = function()
                local lib, ply = PW.Loadout, actor(true)
                stub(assert(PW.Playlist), "_WeaponScope").with(function() return nil end)
                stub(lib, "_GunsmithOnGive").with(function() end)
                local originalLookup = lib._RegistryLookup
                stub(lib, "_RegistryLookup").with(function(kind, id)
                    if kind == "equipment" and (id == "pwt_stim" or id == "pwt_extra") then
                        return { Category = "tactical" }
                    end
                    return originalLookup(kind, id)
                end)
                ---@type PW.Loadout?
                local applied
                stub(PW, "Notify").with(function(name, who, value)
                    if name == "PW_LoadoutGiven" and who == ply then applied = value end
                end)
                lib.Give(ply, { wildcard = "double_tactical", tactical = { "flash", "pwt_stim", "pwt_extra" },
                    specialist = { "stockpile", "fleet_foot" }, streak1 = "uav" })
                expect(applied).to.exist()
                if applied == nil then return end
                expect(applied.specialist).to.beNil()
                expect(applied.tactical).to.deepEqual({ "flash", "pwt_stim" })
                expect(applied.streak1).to.equal("uav")
            end
        }
    }
}
