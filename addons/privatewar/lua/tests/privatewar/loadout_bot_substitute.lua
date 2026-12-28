-- Exercise real loadout decisions and runtime identity without registering engine weapons or touching a player.
---@param stub fun(tbl: table, key: string): GLuaTest_Stub
---@return table<string, any>
local function fixture(stub)
    PW._WeaponAdapters = PW.Adapters._NewStore()
    local state = { bot = true, valid = true, offer = "alternate", queries = 0, attempts = {},
        stored = { alternate = { Spawnable = false }, other = { Spawnable = false }, source = { Spawnable = false },
            public = { Spawnable = true } }, catalog = { source = true, second = true } } --[[@as table<string, any>]]
    stub(weapons, "GetStored").with(function(class) return state.stored[class] end)
    stub(PW.Weapons, "GetStored").with(function(class) return state.catalog[class] end)
    stub(PW.Weapons, "Get").with(function(class)
        if state.catalog[class] then return { IsValid = function() return state.valid end } end
    end)
    stub(assert(PW.Playlist), "_WeaponScope").with(function() return state.scope end)
    stub(PW, "Setting").with(function(id) return state[id] end)
    stub(PW, "Notify").with(function(name, _, applied)
        if name == "PW_LoadoutGiven" then state.notified = applied end
    end)
    local ply = { IsValid = function() return true end, IsBot = function() return state.bot end,
        StripWeapons = function() state.stripped = true end, RemoveAllAmmo = function() end,
        SelectWeapon = function(_, class) state.selected = class end } --[[@as Player]]
    state.ply = ply
    state.gun = { IsValid = function() return true end, GetOwner = function() return ply end }
    stub(PW, "Ask").with(function(name, owner, class, build)
        if name ~= "PW_BotWeaponSubstitute" then return end
        state.queries = state.queries + 1
        state.owner, state.class = owner, class
        if build then build.optic = "changed" end
        if state.onAsk then state.onAsk() end
        return state.offer
    end)
    stub(PW.WeaponAmmo, "_GiveDeferred").with(function(_, class)
        table.insert(state.attempts, class)
        if state.onGive then state.onGive(class) end
        if class == "alternate" and state.fail then return nil end
        return state.gun
    end)
    stub(assert(PW.Loadout), "_GunsmithOnGive").with(function(_, _, firsts)
        state.first = (firsts --[[@as table<string, Weapon>]]).primary
    end)
    stub(assert(PW.Loadout), "_PrepareForBot").with(function(_, owned)
        state.prepared = (owned --[[@as Weapon[] ]])[1]
    end)
    stub(PW.WeaponAmmo, "_Provision").with(function(_, gun) state.supplied = gun end)
    return state
end

---@param stub fun(tbl: table, key: string): GLuaTest_Stub
---@param loans boolean
---@return table<string, any>
local function scoped(stub, loans)
    local state = fixture(stub)
    local loadout, playlist = assert(PW.Loadout), assert(PW.Playlist)
    state.phase, state.unlocked, state.budget = "LIVE", not loans, 5
    state.scope = { reason = "outside pool", members = { source = true }, presetLevels = loans,
        current = function(class) return class == "source" and state.valid end,
        presets = { { ClassName = "playlist_1", Name = "Test", Loadout = { primary = "source" } } } }
    stub(PW._Playlist, "phase").with(function() return state.phase end)
    stub(assert(PW.Match), "GetAbortReason").with(function() return state.abort end)
    stub(assert(PW.Unlocks), "IsUnlocked").with(function() return state.unlocked end)
    stub(assert(PW.Unlocks), "Requirement").with(function()
        return { unlocked = state.unlocked, reason = state.reason or "level", level = 5 }
    end)
    stub(loadout, "_ValidateBuild").with(function(_, _, build) return build, {} end)
    local function lookup() return { Category = "ar", Cost = 2, Unlock = 5 } end
    stub(loadout, "_RegistryLookup").with(lookup)
    PW._LoadoutClasses = loadout._NewClassStore({ context = function()
        return { lookup = lookup, budget = state.budget, maxattachments = 1,
            bannedWeapons = { source = state.banned }, bannedAttachments = { scope = state.blocked } }
    end })
    assert(PW.Adapters.RegisterRuntimeClass("alternate", "source"))
    state.onGive = function(class)
        state.allowed = playlist._CanPickupWeapon(class, state.ply, nil, true) == nil
        state.pickup = playlist._CanPickupWeapon(class, state.ply) == nil
        state.foreign = playlist._CanPickupWeapon(class, {} --[[@as Player]])
        state.other = playlist._CanPickupWeapon("other", state.ply)
        state.original = playlist._CanPickupWeapon("source", state.ply)
    end
    return state
end

return {
    groupName = "PW Loadout: bot weapon substitution",
    beforeEach = function(state) state.store, state.classes = PW._WeaponAdapters, PW._LoadoutClasses end,
    afterEach = function(state) PW._WeaponAdapters, PW._LoadoutClasses = state.store, state.classes end,
    cases = {
        {
            name = "Runtime identity: reject catalogue capture, chains, conflicts, unknown and replaced SWEPs",
            func = function()
                local state = fixture(stub)
                local register, catalog = PW.Adapters.RegisterRuntimeClass, PW.Adapters.CatalogClass
                expect(register("source", "source")).to.beFalse()
                expect(register("source", "second")).to.beFalse()
                expect(register("other", "missing")).to.beFalse()
                expect(register("missing", "source")).to.beFalse()
                expect(register("public", "source")).to.beFalse()
                expect(register("alternate", "source")).to.beTrue()
                expect(register("alternate", "source")).to.beTrue()
                expect(register("alternate", "second")).to.beFalse()
                expect(register("other", "alternate")).to.beFalse()
                expect(catalog("alternate")).to.equal("source")
                expect(catalog("other")).to.equal("other")
                state.catalog.alternate = true
                expect(catalog("alternate")).to.equal("alternate")
                expect(register("other", "alternate")).to.beFalse()
                state.catalog.alternate = nil
                state.stored.alternate = { Spawnable = false }
                expect(catalog("alternate")).to.equal("alternate")
                expect(register("alternate", "source")).to.beTrue()
                expect(catalog("alternate")).to.equal("source")
                rawset(state.catalog, "source", nil)
                expect(register("source", "second")).to.beFalse()
            end
        },
        {
            name = "Issuance: a failed substitution returns to the original deferred give exactly once",
            func = function()
                local state = fixture(stub)
                expect(PW.Adapters.RegisterRuntimeClass("alternate", "source")).to.beTrue()
                state.fail = true
                local given = assert(PW.Loadout).Give(state.ply, { primary = "source" })
                expect(state.first == state.gun).to.beTrue()
                expect(given).to.deepEqual({ "source" })
                expect(state.attempts).to.deepEqual({ "alternate", "source" })
                expect(state.supplied == state.gun).to.beTrue()
            end
        },
        {
            name = "Bot: provision only a matching runtime; keep the original build and notification intact",
            func = function()
                local state = fixture(stub)
                expect(PW.Adapters.RegisterRuntimeClass("alternate", "source")).to.beTrue()
                local original = { primary = "source", builds = { primary = { optic = "scope" } } }
                local given = assert(PW.Loadout).Give(state.ply, original)
                expect(state.queries).to.equal(1)
                expect(state.owner == state.ply).to.beTrue()
                expect(state.class).to.equal("source")
                expect(state.attempts).to.deepEqual({ "alternate" })
                expect(given).to.deepEqual({ "alternate" })
                expect(state.selected).to.equal("alternate")
                expect(state.first).to.beNil()
                expect(state.prepared == state.gun and state.supplied == state.gun).to.beTrue()
                expect(original.builds.primary.optic).to.equal("scope")
                expect(state.notified).to.deepEqual(original)
            end
        },
        {
            name = "Native only: humans, disabled or banned originals, banned attachments and bogus proposals",
            func = function()
                local state = fixture(stub)
                expect(PW.Adapters.RegisterRuntimeClass("alternate", "source")).to.beTrue()
                expect(PW.Adapters.RegisterRuntimeClass("other", "second")).to.beTrue()
                local function native()
                    state.attempts = {}
                    local given = assert(PW.Loadout).Give(state.ply,
                        { primary = "source", builds = { primary = { optic = "scope" } } })
                    expect(given).to.deepEqual({ "source" })
                    expect(state.attempts).to.deepEqual({ "source" })
                    expect(state.first == state.gun).to.beTrue()
                end
                state.bot = false
                native()
                expect(state.queries).to.equal(0)
                state.bot, state.valid = true, false
                native()
                state.valid = true
                state["loadout.bannedweapons"] = { "source" }
                native()
                state["loadout.bannedweapons"] = nil
                state["loadout.bannedattachments"] = { scope = true }
                native()
                state["loadout.bannedattachments"] = nil
                for _, offer in ipairs({ false, {}, 1, "", "source", "other", "second", "unknown" }) do
                    state.offer = offer
                    native()
                end
            end
        },
        {
            name = "Only: the exact borrowed preset permits just this bot's runtime during its own give",
            func = function()
                local state = scoped(stub, true)
                local loadout, playlist = assert(PW.Loadout), assert(PW.Playlist)
                local ticket = assert(loadout._ResolvePlaylistClass(state.ply))
                expect(ticket.primary).to.equal("source")
                expect(loadout.Give(state.ply, table.Copy(ticket))).to.deepEqual({})
                expect(state.stripped).to.beNil()
                expect(state.queries).to.equal(0)
                expect(playlist._CanPickupWeapon("alternate", state.ply)).to.beFalse()
                expect(loadout.Give(state.ply, ticket)).to.deepEqual({ "alternate" })
                expect(state.allowed and state.pickup).to.beTrue()
                expect(state.foreign).to.beFalse()
                expect(state.other).to.beFalse()
                expect(state.original).to.beFalse()
                expect(playlist._CanPickupWeapon("alternate", state.ply)).to.beFalse()
                expect(playlist._CanPickupWeapon("source", state.ply)).to.beFalse()
                expect(state.notified).to.deepEqual({ primary = "source" })
            end
        },
        {
            name = "REALISM: a live entitled build or resolved pool fallback permits a runtime, never a pickup",
            func = function()
                local state = scoped(stub, false)
                local loadout, playlist = assert(PW.Loadout), assert(PW.Playlist)
                local raw = { primary = "source", builds = { primary = { optic = "scope" } } }
                expect(loadout.Give(state.ply, raw)).to.deepEqual({ "alternate" })
                expect(state.allowed and state.pickup).to.beTrue()
                expect(state.foreign).to.beFalse()
                expect(state.other).to.beFalse()
                expect(state.notified).to.deepEqual(raw)
                expect(raw.builds.primary.optic).to.equal("scope")
                expect(playlist._CanPickupWeapon("alternate", state.ply)).to.beFalse()
                state.offer = nil
                expect(loadout.Give(state.ply, raw)).to.deepEqual({ "source" })
                expect(state.first == state.gun).to.beTrue()
                expect(state.notified).to.deepEqual(raw)
                state.offer = "alternate"
                expect(loadout.Give(state.ply, { primary = "foreign" })).to.deepEqual({ "alternate" })
                expect(state.class).to.equal("source")
                expect(state.attempts).to.deepEqual({ "alternate", "source", "alternate" })
            end
        },
        {
            name = "Scoped bot: reject locked, banned, over-budget and non-live classes before provider or strip",
            func = function()
                local state = scoped(stub, false)
                local function rejected()
                    local given = assert(PW.Loadout).Give(state.ply,
                        { primary = "source", builds = { primary = { optic = "scope" } } })
                    expect(given).to.deepEqual({})
                    expect(state.queries).to.equal(0)
                    expect(state.stripped).to.beNil()
                end
                state.unlocked = false
                rejected()
                state.unlocked, state.banned = true, true
                rejected()
                state.banned, state.blocked = false, true
                rejected()
                state.blocked, state.budget = false, 1
                rejected()
                state.budget, state.phase = 5, "PREMATCH"
                rejected()
            end
        },
        {
            name = "Scoped bot: losing scope, budget or entitlement during a question cancels both gives",
            func = function()
                local state = scoped(stub, false)
                local scope = state.scope
                local function refused(onAsk)
                    state.onAsk = onAsk
                    expect(assert(PW.Loadout).Give(state.ply, { primary = "source" })).to.deepEqual({})
                    expect(state.attempts).to.deepEqual({})
                    expect(state.notified).to.beNil()
                end
                refused(function() state.scope = table.Copy(scope) end)
                state.scope = scope
                refused(function() state.unlocked = false error("provider failed") end)
                state.unlocked = true
                refused(function() state.budget = 1 end)
                state.budget = 5
                refused(function() state.abort = "abort queued" end)
                expect(state.queries).to.equal(4)
            end
        },
        {
            name = "Only: failed runtime cleans up before native retry; revoked ticket never falls through",
            func = function()
                local state = scoped(stub, true)
                local loadout, playlist = assert(PW.Loadout), assert(PW.Playlist)
                local ticket = assert(loadout._ResolvePlaylistClass(state.ply))
                state.onGive = function(class)
                    if class == "alternate" then error("engine refused") end
                    state.leaked = playlist._CanPickupWeapon("alternate", state.ply)
                    state.native = playlist._CanPickupWeapon(class, state.ply) == nil
                end
                expect(loadout.Give(state.ply, ticket)).to.deepEqual({ "source" })
                expect(state.attempts).to.deepEqual({ "alternate", "source" })
                expect(state.leaked).to.beFalse()
                expect(state.native).to.beTrue()
                state.onAsk = function() loadout._SelectBotPreset(state.ply, state.scope, nil) end
                expect(loadout.Give(state.ply, ticket)).to.deepEqual({})
                expect(state.attempts).to.deepEqual({ "alternate", "source" })
                expect(loadout._GivingScopedWeapon(state.ply, "alternate")).to.beNil()
            end
        },
        {
            name = "Only: raw runtime access rechecks unlocks and cannot borrow at pickup",
            func = function()
                local state = scoped(stub, true)
                state.unlocked = true
                state.onGive = function(class)
                    state.unlocked = false
                    state.pickup = assert(PW.Playlist)._CanPickupWeapon(class, state.ply)
                    return nil
                end
                state.fail = true
                expect(assert(PW.Loadout).Give(state.ply, { primary = "source" })).to.deepEqual({})
                expect(state.pickup).to.beFalse()
                expect(state.attempts).to.deepEqual({ "alternate" })
            end
        }
    }
}
