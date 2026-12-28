-- Exercise the real core dependency checker and enable snapshots, not a second dependency algorithm.
local function lib() return assert(PW.Playlist) end

---@param kind string
---@return PW.Registry
local function registry(kind)
    return PW.Registry.New(kind, { preRegister = function() end, log = function() end })
end

---@return PW.RotationFacts
local function content()
    local facts = lib()._RotationFacts()
    facts.maps = { "gm_construct" }
    return facts
end

---@param state table
---@param restricted boolean
local function composition(state, restricted)
    state.modules.Register({}, "match_rules")
    local visible = { type = "bool", default = true, weaponPlaylist = true }
    state.modules.Register({ Settings = { visible = visible } }, "panel")
    state.modules.ResolveAll()
    local entry = { ClassName = "fixture", Name = "Fixture", Modes = { tdm = 1 }, Maps = { "gm_construct" },
        RequiredModules = { "match_rules" }, Settings = { ["panel.visible"] = false },
        Weapons = restricted and { classes = { "fixture" } } or nil,
        IsActive = function() return not state.expired end }
    local selected = ""
    PW._Playlist = assert(lib()._NewStore)({ luaEntries = function() return { entry } end,
        phase = function() return "LOBBY" end, broadcast = function() end, log = function() end,
        getActive = function() return selected end, setActive = function(id) selected = id end,
        weaponScope = function() return { members = {}, presets = {}, reason = "fixture", digest = string.rep("a", 64),
            current = function() return true end } end,
        start = function(mode, map)
            local ok, _, scope, admission = lib()._CheckWeaponStart(mode, map)
            if ok then state.values, state.required = lib()._AcceptStart(mode, map, scope, admission) end
            return ok
        end })
end

return {
    groupName = "PW playlist dependency admission",
    beforeEach = function(state)
        state.registries, state.enable, state.call = PW.Registries, PW._Enable, PW._Call
        state.playlist, state.match = PW._Playlist, PW._Match
        state.modules, state.modes = registry("modules"), registry("modes")
        state.actions = registry("objective_actions")
        PW.Registries = { modules = state.modules, modes = state.modes, objective_actions = state.actions }
        PW._Call = { log = function() end, failed = {}, profile = {} }
        state.disabled = false
        PW._Enable = assert(PW.Enable)._NewStore({ registries = function() return PW.Registries end,
            read = function(name)
                return not ((state.disabled and name == "pw_module_bots_objectives_enabled")
                    or (state.domDisabled and name == "pw_module_dom_flags_enabled"))
            end,
            exists = function() return true end })
        state.modules.Register({ Dependencies = { modules = { "not_a_transitive_requirement" } } }, "bots_objectives")
        state.actions.Register({}, "capture")
        state.actions.Register({}, "hold")
        state.modes.Register({ Name = "DOM", Dependencies = {
            modules = { "bots_objectives" }, objective_actions = { "capture" } } }, "dom")
        state.modes.Register({ Name = "HP", Dependencies = {
            modules = { "bots_objectives" }, objective_actions = { "hold" } } }, "hardpoint")
        state.modes.Register({ Name = "TDM" }, "tdm")
        state.modes.Register({ Name = "FFA" }, "ffa")
        state.modules.ResolveAll() state.actions.ResolveAll() state.modes.ResolveAll()
    end,
    afterEach = function(state)
        PW.Registries, PW._Enable, PW._Call = state.registries, state.enable, state.call
        PW._Playlist, PW._Match = state.playlist, state.match
        state.modules._Release() state.actions._Release() state.modes._Release()
    end,
    cases = {
        {
            name = "Weapon Settings require validated scalar module opt-ins, not modes, sets or loadout controls",
            func = function()
                local check = PW.Settings._CheckDef
                local field = { type = "bool", default = true, weaponPlaylist = true }
                expect(check("tdm", "modes", "flag", field)).to.beNil()
                for _, scope in ipairs({ "client", "server" }) do
                    expect(check("panel", "modules", "flag", { type = "bool", default = false, scope = scope,
                        weaponPlaylist = true })).to.beNil()
                end
                local set = { type = "set", default = {}, weaponPlaylist = true }
                expect(check("panel", "modules", "flag", set)).to.beNil()
                local flag = assert(check("panel", "modules", "flag", field))
                local budget = assert(check("loadout", "modules", "budget", { type = "int", default = 10 }))
                local bans = assert(check("loadout", "modules", "bannedweapons", { type = "set", default = {} }))
                local facts = { settings = { [flag.id] = flag, [budget.id] = budget, [bans.id] = bans },
                    validate = PW.Settings._Validate }
                local raw = { Name = "Demo", Modes = { tdm = 1 }, Weapons = {}, Settings = { [flag.id] = false } }
                expect(assert(lib().Normalize(raw, facts)).RequiredModules).to.deepEqual({ "panel" })
                for _, invalid in ipairs({ { [budget.id] = 0 }, { [bans.id] = {} }, { [flag.id] = 1 } }) do
                    raw.Settings = invalid
                    expect(lib().Normalize(raw, facts)).to.beNil()
                end
                for _, bad in ipairs({ "match_rules", { [2] = "panel" }, { "bad id" }, { panel = true } }) do
                    expect(lib().Normalize({ Name = "Demo", Modes = { tdm = 1 }, RequiredModules = bad })).to.beNil()
                end
            end
        },
        {
            name = "Pending disable invalidates ordinary and weapon selections without banking calendar expiry",
            func = function(state)
                local original = GetConVar
                stub(_G, "GetConVar").with(function(name)
                    if name ~= "pw_module_match_rules_enabled" then return original(name) end
                    return { GetBool = function() return not state.rulesDisabled end }
                end)
                for _, restricted in ipairs({ false, true }) do
                    composition(state, restricted)
                    state.rulesDisabled, state.expired = false, false
                    expect(lib().SetActive("fixture")).to.beTrue()
                    state.expired = true
                    lib().RefreshAvailability()
                    expect(lib().GetSelection().retained).to.beTrue()
                    state.rulesDisabled = true
                    lib().RefreshAvailability()
                    expect(lib().GetSelection().retained).to.beFalse()
                    expect(lib().GetSelection().canStart).to.beFalse()
                    expect(lib().Pick("fixture")).to.beNil()
                    state.rulesDisabled = false
                    expect(lib().Start("fixture")).to.beFalse()
                    state.expired = false
                    expect(lib().Start("fixture")).to.beTrue()
                    expect(state.values).to.deepEqual({ ["panel.visible"] = false, ["bots.difficulty"] = "veteran" })
                end
            end
        },
        {
            name = "Continuation binds original dependencies, opt-in values and weapon scope; legacy files cannot mix",
            func = function(state)
                for _, restricted in ipairs({ false, true }) do
                    composition(state, restricted)
                    expect(lib().Start("fixture")).to.beTrue()
                    local id, digest, values, policy = lib()._PendingStart("tdm", "gm_construct")
                    assert(id and values)
                    expect(isstring(policy)).to.beTrue()
                    local restore = lib()._RestoreStart
                    expect(restore(id, "tdm", "gm_construct", digest, values)).to.beFalse()
                    local forged = table.Copy(values)
                    forged["panel.visible"] = true
                    expect(restore(id, "tdm", "gm_construct", digest, forged, policy)).to.beFalse()
                    forged = table.Copy(values)
                    forged["loadout.budget"] = 0
                    expect(restore(id, "tdm", "gm_construct", digest, forged, policy)).to.beFalse()
                    expect(restore(id, "tdm", "gm_construct", digest, values, policy)).to.beTrue()
                    local entry = assert(lib().Get(id))
                    local original = entry.RequiredModules
                    entry.RequiredModules = { "panel" }
                    expect(lib()._CheckWeaponStart("tdm", "gm_construct")).to.beFalse()
                    entry.RequiredModules = original
                    local ok, _, scope, checked = lib()._CheckWeaponStart("tdm", "gm_construct")
                    expect(ok).to.beTrue()
                    expect(lib()._AcceptStart("tdm", "gm_construct", scope, checked)).to.deepEqual(values)
                    entry.RequiredModules = { "panel" }
                    expect(restore(id, "tdm", "gm_construct", digest, values, policy)).to.beFalse()
                end
            end
        },
        {
            name = "Only v3 can carry a policy, and it requires the playlist and accepted settings",
            func = function()
                local map = assert(PW.MapChange)
                local facts = { map = "gm_construct", now = 101, mapChangeCount = 2 }
                local record = { v = 3, map = facts.map, mode = "tdm", settings = {}, bots = 0, teams = {},
                    createdAt = 100, mapChangeCount = 1, playlist = "fixture", playlistPolicy = string.rep("a", 64),
                    playlistSettings = { ["panel.visible"] = false, ["bots.difficulty"] = "veteran" } }
                    --[[@as PW.PendingMatch]]
                expect(map._Validate(assert(map._Decode(map._Encode(record))), facts)).to.beTrue()
                record.v = 1
                expect(map._Validate(record, facts)).to.beFalse()
                record.v, record.playlistWeapons = 2, string.rep("b", 64)
                expect(map._Validate(record, facts)).to.beFalse()
                record.v = 3
                expect(map._Validate(record, facts)).to.beTrue()
                for _, key in ipairs({ "playlist", "playlistSettings", "playlistPolicy" }) do
                    local invalid = table.Copy(record) --[[@as table<string, any>]]
                    invalid[key] = nil
                    expect(map._Validate(invalid, facts)).to.beFalse()
                end
            end
        },
        {
            name = "Playlist dependencies join the mode snapshot and abort only the bound match on provider failure",
            func = function(state)
                state.modes.Register({ Name = "TDM", Dependencies = { modules = { "bots_objectives" } } }, "tdm")
                state.modes.ResolveAll()
                composition(state, false)
                expect(lib().Start("fixture")).to.beTrue()
                local match = assert(PW.Match)
                PW._Match = match._NewStore({ log = function() end })
                PW._Match.phase, PW._Match.mode = "PREMATCH", state.modes.Get("tdm")
                expect(match._BindDependencies(PW._Match, state.required)).to.beTrue()
                expect(match.Dependency("modules", "bots_objectives")).to.equal(state.modules.Get("bots_objectives"))
                expect(match.Dependency("modules", "panel")).to.equal(state.modules.Get("panel"))
                PW._Match.busy = true
                stub(PW, "Notify").with(function() end)
                stub(assert(PW.MapChange), "_Cancel").with(function() end)
                stub(lib(), "_StartFailed").with(function() end)
                local failed = hook.GetTable().PW_EntityDisabled["PW.Match.Dependencies"] --[[@as function]]
                failed("modules", "match_rules", state.modules.Get("match_rules"))
                expect(isstring(match.GetAbortReason())).to.beTrue()
                PW._Match = match._NewStore({ log = function() end })
                PW._Match.phase, PW._Match.mode = "LIVE", state.modes.Get("tdm")
                lib()._AcceptStart("tdm", "gm_construct")
                expect(match._BindDependencies(PW._Match)).to.beTrue()
                failed("modules", "match_rules", state.modules.Get("match_rules"))
                expect(match.GetAbortReason()).to.beNil()
            end
        },
        {
            name = "Real Pick skips a lost DOM dependency with fixed RNG and restores DOM without resolving again",
            func = function(state)
                state.modules.Register({}, "dom_flags")
                state.modes.Register({ Name = "DOM", Dependencies = { modules = { "bots_objectives", "dom_flags" },
                    objective_actions = { "capture" } } }, "dom")
                state.modules.ResolveAll() state.modes.ResolveAll()
                local data = assert(lib()._BuildRotation("objective_chaos", content()))
                local source = assert(assert(PW.Playlists).GetStored("objective_chaos"))
                local definition = { ClassName = "objective_chaos", Name = data.Name, Modes = data.Modes,
                    Maps = data.Maps, Settings = data.Settings, _RotationData = data, IsActive = source.IsActive }
                local plain = { ClassName = "plain", Name = "Plain", Modes = { tdm = 1 }, Maps = { "gm_construct" } }
                local pickFrom = assert(lib().Pick)
                -- Deliberately omit fits: the production server default must gate actual Pick sampling.
                PW._Playlist = assert(lib()._NewStore)({ luaEntries = function() return { definition, plain } end,
                    facts = function() return {} end, rng = function() return 0 end,
                    phase = function() return "LOBBY" end, time = function() return 1794355200 end,
                    broadcast = function() end, getActive = function() return "" end })
                expect(pickFrom("objective_chaos")).to.deepEqual({ mode = "dom", map = "gm_construct" })
                state.domDisabled = true
                assert(PW.Enable)._NewMatch()
                assert(lib().RefreshAvailability)(1794355200)
                expect(assert(assert(lib().GetAvailability)("objective_chaos")).active).to.beTrue()
                expect(pickFrom("objective_chaos")).to.deepEqual({ mode = "hardpoint", map = "gm_construct" })
                expect(pickFrom("plain")).to.deepEqual({ mode = "tdm", map = "gm_construct" })
                state.domDisabled = false
                assert(PW.Enable)._NewMatch()
                expect(pickFrom("objective_chaos")).to.deepEqual({ mode = "dom", map = "gm_construct" })
                state.disabled = true
                assert(PW.Enable)._NewMatch()
                local pick, reason = pickFrom("objective_chaos")
                expect(pick).to.equal(nil)
                expect(isstring(reason)).to.beTrue()
                expect(pickFrom("plain")).to.deepEqual({ mode = "tdm", map = "gm_construct" })
                state.disabled = false
                assert(PW.Enable)._NewMatch()
                expect(pickFrom("objective_chaos")).to.deepEqual({ mode = "dom", map = "gm_construct" })
                expect(assert(assert(lib().Get)("objective_chaos")).Modes).to.deepEqual({ dom = 1, hardpoint = 1 })
            end
        },
        {
            name = "Initially disabled required module rejects Objective Chaos while unrelated TDM and FFA survive",
            func = function(state)
                state.disabled = true
                assert(PW.Enable)._NewMatch()
                expect(lib()._BuildRotation("objective_chaos", content())).to.equal(nil)
                expect(lib()._BuildRotation("ground_war", content()) ~= nil).to.beTrue()
                expect(lib()._BuildRotation("ffa_frenzy", content()) ~= nil).to.beTrue()
                state.disabled = false
                assert(PW.Enable)._NewMatch()
                expect(lib()._BuildRotation("objective_chaos", content()) ~= nil).to.beTrue()
            end
        },
        {
            name = "Resolved playlist predicate follows applied disable and re-enable without changing its pool",
            func = function(state)
                local data = assert(lib()._BuildRotation("objective_chaos", content()))
                local source = assert(assert(PW.Playlists).GetStored("objective_chaos"))
                local definition = { _RotationData = data, IsActive = source.IsActive }
                local now = 1794355200
                expect(lib()._Evaluate(definition, now).active).to.beTrue()
                state.disabled = true
                -- Pending ConVars are not applied mid-match; use the same boundary as core.
                expect(lib()._Evaluate(definition, now).active).to.beTrue()
                assert(PW.Enable)._NewMatch()
                expect(lib()._Evaluate(definition, now)).to.deepEqual({ active = false, valid = true })
                state.disabled = false
                assert(PW.Enable)._NewMatch()
                expect(lib()._Evaluate(definition, now).active).to.beTrue()
                expect(data.Modes).to.deepEqual({ dom = 1, hardpoint = 1 })
            end
        },
        {
            name = "Hard failures survive soft re-enable and fresh replacement repairs admission through core",
            func = function(state)
                local data = assert(lib()._BuildRotation("objective_chaos", content()))
                state.modules._Disable("bots_objectives", "runtime failure")
                assert(PW.Enable)._NewMatch()
                expect(lib()._RotationContentActive("objective_chaos", data, 1794355200, content())).to.beFalse()
                local failed = assert(state.modules.Get("bots_objectives"))
                PW._Call.failed[failed] = true
                state.modules._Enable("bots_objectives")
                expect(lib()._BuildRotation("objective_chaos", content())).to.equal(nil)
                state.modules.Register({}, "bots_objectives")
                state.modules.ResolveAll()
                expect(lib()._BuildRotation("objective_chaos", content()) ~= nil).to.beTrue()
            end
        },
        {
            name = "Action dependencies filter modes independently and keep core nonrecursive declaration semantics",
            func = function(state)
                -- Nested module Dependencies are intentionally not traversed by the core checker.
                local mode = assert(state.modes.Get("dom"))
                expect(assert(PW.Match)._CheckDependencies(mode, PW.Registries) ~= nil).to.beTrue()
                state.actions._Disable("hold", "missing implementation")
                expect(assert(lib()._BuildRotation("objective_chaos", content())).Modes).to.deepEqual({ dom = 1 })
                state.actions._Disable("capture", "missing implementation")
                expect(lib()._BuildRotation("objective_chaos", content())).to.equal(nil)
                state.actions._Enable("hold")
                expect(assert(lib()._BuildRotation("objective_chaos", content())).Modes)
                    .to.deepEqual({ hardpoint = 1 })
            end
        },
        {
            name = "Resolved Base dependencies and malformed nested declarations follow core validation",
            func = function(state)
                state.modes.Register({ Dependencies = { modules = { "missing_parent_requirement" } } }, "parent")
                state.modes.Register({ Name = "HP", Base = "parent" }, "hardpoint")
                state.modes.ResolveAll()
                expect(assert(lib()._BuildRotation("objective_chaos", content())).Modes).to.deepEqual({ dom = 1 })
                state.modules.Register({}, "missing_parent_requirement")
                state.modules.ResolveAll()
                expect(assert(lib()._BuildRotation("objective_chaos", content())).Modes)
                    .to.deepEqual({ dom = 1, hardpoint = 1 })
                state.modes.Register({ Name = "HP", Dependencies = { modules = { { "not_an_id" } } } }, "hardpoint")
                state.modes.ResolveAll()
                expect(assert(lib()._BuildRotation("objective_chaos", content())).Modes).to.deepEqual({ dom = 1 })
            end
        }
    }
}
