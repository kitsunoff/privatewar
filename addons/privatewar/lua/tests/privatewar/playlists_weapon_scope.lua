local function playlists() return assert(PW.Playlist) end
local function classes() return assert(PW.Loadout) end
local function bots() return assert(PW.BotLoadouts) end

---@type PW.PlaylistWeaponScope
local scope = { reason = "Not allowed in Pool Test", members = {}, presets = {},
    digest = string.rep("a", 64), current = function() return true end }
for index = 1, 5 do
    local class = "pool_primary_" .. index
    scope.members[class] = true
    scope.presets[index] = { ClassName = "playlist_" .. index, Name = "Pool preset " .. index,
        Loadout = { primary = class } }
end

---@type PW.PlaylistStore
local oldPlaylist
---@type PW.LoadoutClassStore
local oldClasses
---@type PW.LoadoutStore
local oldLoadout
---@type PW.BotLoadoutsStore
local oldBots
---@type PW.MatchStore
local oldMatch
---@type PW.MapChangeStore
local oldChange
---@type PW.VoteStore
local oldVote
---@type PW.SettingValues
local oldPending
---@type integer?
local oldWeaponVersion
---@type table?
local oldMode
---@type PW.EquipmentStore?
local oldEquipment
local phase = "LOBBY" --[[@as PW.PhaseName]]
local selected = ""
local allowed = true
---@type table<string, boolean>
local blockedModes = {}
local restrictDefinition = true
---@type string[]
local logs = {}
---@type table<string, any>
local acceptedSettings = {}

---@param makeStub any
local function delayedRestore(makeStub)
    local lib, match, change = playlists(), assert(PW.Match), assert(PW.MapChange)
    local state = { clock = 100, ready = false, rejected = false, used = {} }
    local mode = { ClassName = "tdm", MapReadiness = true }
    local values = { ["bots.fill"] = 8 }
    local record = change._Encode({ v = 2, map = "gm_pool", mode = "tdm", settings = values,
        bots = 0, teams = {}, createdAt = state.clock, mapChangeCount = 5, playlist = "pool_test",
        playlistWeapons = scope.digest })
    PW._Match = match._NewStore({ clock = function() return state.clock end, log = function() end })
    PW._MapChange = change._NewStore({ time = function() return state.clock end, map = function() return "gm_pool" end,
        mapChangeCount = function() return 6 end, resolveMode = function() return mode end, log = function() end })
    PW._Playlist.phase = match.GetPhase
    makeStub(file, "Read").with(function() return record end)
    makeStub(file, "Exists").with(function() return true end)
    makeStub(file, "Delete").with(function() end)
    makeStub(PW.Settings, "_FromFile").with(function(saved) PW._Settings.pending = table.Copy(saved) end)
    makeStub(PW.Settings, "_NewMatch").with(function() state.used = PW._Settings.pending end)
    makeStub(PW.Settings, "_EndMatch").with(function() end)
    makeStub(assert(PW.Enable), "_NewMatch").with(function() end)
    makeStub(net, "Start").with(function() end)
    makeStub(net, "WriteString").with(function() end)
    makeStub(net, "Broadcast").with(function() end)
    makeStub(PW, "Notify").with(function(name, phaseName)
        if name == "PW_PhaseChange" then lib._WeaponPhase(phaseName) end
    end)
    local map, snd = assert(PW.Map), assert(PW.SND)
    makeStub(map, "IsNavReady").with(function() return state.ready end)
    makeStub(map, "GetModeAvailability").with(function() return { readiness = "pending" } end)
    makeStub(map, "GetModeReadiness").with(function() return state.rejected and "rejected" or "ready" end)
    makeStub(snd, "PrepareMap").with(function() return {} end)
    makeStub(snd, "CopyMap").with(function(data) return data end)
    makeStub(snd, "PinMap").with(function() end)
    makeStub(snd, "ReleaseMap").with(function() end)
    return state, values, match, change
end

return {
    groupName = "Weapon playlist scope and enforcement",
    beforeEach = function()
        oldPlaylist, oldClasses, oldLoadout, oldBots = PW._Playlist, PW._LoadoutClasses, PW._Loadout, PW._BotLoadouts
        oldMatch, oldChange, oldMode = PW._Match, PW._MapChange, PW.ActiveMode
        oldEquipment, oldVote = PW._Equipment, PW._Vote
        oldPending, oldWeaponVersion = PW._Settings.pending, assert(PW.MapChange)._WeaponVersion
        PW._Settings.pending = {}
        phase, selected, allowed = "LOBBY", "", true
        logs, acceptedSettings, blockedModes = {}, {}, { ffa = true }
        restrictDefinition = true
        PW._Playlist = playlists()._NewStore({
            phase = function() return phase end, broadcast = function() end,
            log = function(line) logs[#logs + 1] = line end,
            getActive = function() return selected end, setActive = function(id) selected = id end,
            fits = function(_, map) return map == "gm_pool" end, pool = function() return { "gm_pool" } end,
            rng = function() return 0 end, -- Unfiltered alphabetical draw would prefer ffa to tdm.
            luaEntries = function()
                return {
                    { ClassName = "pool_test", Name = "Pool Test", Modes = { ffa = 1, tdm = 1 },
                        Maps = { "gm_alternate", "gm_pool" }, Weapons = restrictDefinition and {} or nil },
                    { ClassName = "normal", Name = "Normal", Modes = { tdm = 1 }, Settings = { ["bots.fill"] = 8 } }
                }
            end,
            facts = function() return {} end,
            weaponScope = function(_, mode)
                local id = mode ~= nil and tostring(mode.ClassName) or ""
                if allowed and not blockedModes[id] then return scope end
                return nil, "test composition refused"
            end,
            start = function(mode, map)
                local ok, _, prepared = playlists()._CheckWeaponStart(mode, map)
                if not ok then return false end
                acceptedSettings = assert(playlists()._AcceptStart(mode, map, prepared))
                return true
            end
        })
        PW._LoadoutClasses = classes()._NewClassStore({ send = function() end, context = function()
            return { budget = 0, maxattachments = 0, lookup = function(kind, _)
                if kind == "weapons" then return { Category = "ar" } end
            end }
        end })
        PW._Loadout = { slots = oldLoadout.slots, order = oldLoadout.order, classes = {} }
        PW._BotLoadouts = { players = {}, picks = {}, paused = false }
    end,
    afterEach = function()
        PW._Playlist, PW._LoadoutClasses, PW._Loadout, PW._BotLoadouts = oldPlaylist, oldClasses, oldLoadout, oldBots
        PW._Match, PW._MapChange, PW.ActiveMode = oldMatch, oldChange, oldMode
        rawset(PW, "_Equipment", oldEquipment)
        PW._Vote = oldVote
        PW._Settings.pending = oldPending
        assert(PW.MapChange)._WeaponVersion = oldWeaponVersion
    end,
    cases = {
        {
            name = "Weapon scope: invalid composition is unavailable and logged once; normal Settings still apply",
            func = function()
                local lib = playlists()
                allowed = false
                expect(lib.SetActive("pool_test")).to.beFalse()
                expect(lib.Start("pool_test")).to.beFalse()
                expect(assert(lib.GetAvailability("pool_test")).valid).to.beFalse()
                expect(logs).to.deepEqual({ "playlist pool_test: test composition refused" })
                expect(lib.Normalize({ Name = "Invalid", Modes = { tdm = 1 }, Settings = { ["bots.fill"] = 8 },
                    Weapons = { bases = { "arc9" } } })).to.beNil()
                expect(lib.Start("normal")).to.beTrue()
                expect(acceptedSettings).to.deepEqual({ ["bots.fill"] = 8, ["bots.difficulty"] = "veteran" })
                expect(PW._Settings.pending).to.deepEqual({})
                expect(lib._WeaponScope()).to.beNil()
            end
        },
        {
            name = "Weapon scope: mixed-mode sampling and vote can only see a prepared, fitting mode",
            func = function()
                local lib = playlists()
                local vote = assert(PW.Vote)
                local alternateFits = false
                PW._Playlist.fits = function(_, map)
                    return map ~= "gm_incompatible" and (map ~= "gm_alternate" or alternateFits)
                end
                phase = "LOBBY"
                expect(lib.SetActive("pool_test")).to.beTrue()
                expect(lib._EligibleModes(assert(lib.Get("pool_test")))).to.deepEqual({ tdm = 1 })
                alternateFits = true
                expect(lib.Pick("pool_test")).to.deepEqual({ mode = "tdm", map = "gm_pool" })
                PW._Vote = vote._NewStore({
                    getRecent = function() return {} end, allowRepeat = function() return true end,
                    current = function() return nil end, endVote = function() return true end,
                    resolveMode = function(id) return { ClassName = id, MapReadiness = id == "snd" } end,
                    humans = function() return {} end, log = function() end
                })
                phase = "VOTE"
                local session = assert(assert(vote.Open)())
                expect(session.options).to.deepEqual({ { mode = "tdm", map = "gm_pool" } })
                local host = {} --[[@as Player]]
                expect(vote._Pick(host, "ffa", "gm_pool")).to.beFalse()
                expect(vote._Pick(host, "tdm", "gm_foreign")).to.beFalse()
                local refused = 0
                stub(assert(PW.Match), "_RefuseStart").with(function() refused = refused + 1 return false end)
                expect(vote._Pick(host, "snd", "gm_foreign")).to.beFalse()
                expect(refused).to.equal(0)
                expect(vote._Pick(host, "snd", "gm_incompatible")).to.beFalse()
                expect(refused).to.equal(1)
                expect(lib._CheckWeaponStart("tdm", "gm_foreign")).to.beFalse()
                expect(session.ended).to.beFalse()
                expect(vote._Pick(host, "tdm", "gm_pool")).to.beTrue()
                alternateFits = false
                phase = "LOBBY"
                expect(lib.Start("pool_test")).to.beTrue()
                expect(lib._PendingStart("tdm", "gm_pool")).to.equal("pool_test")
                expect(lib._PendingStart("ffa", "gm_pool")).to.beNil()
                blockedModes.tdm = true
                lib.RefreshAvailability()
                expect(assert(lib.GetAvailability("pool_test")).valid).to.beFalse()
                expect(lib.Pick("pool_test")).to.beNil()
                expect(lib.Start("pool_test")).to.beFalse()
            end
        },
        {
            name = "Weapon scope: accepted starts freeze admission; selection and changelevel waiting are not live",
            func = function()
                local lib = playlists()
                expect(lib.SetActive("pool_test")).to.beTrue()
                expect(lib._WeaponScope()).to.beNil()
                expect(lib.Start("pool_test")).to.beTrue()
                expect(lib._PendingStart("tdm", "gm_pool")).to.equal("pool_test")
                expect(lib._WeaponScope()).to.beNil()
                phase = "PREMATCH"
                lib._WeaponPhase(phase)
                expect(assert(lib._WeaponScope()).members).to.deepEqual(scope.members)
                expect(acceptedSettings).to.deepEqual({ ["bots.difficulty"] = "veteran" })
                expect(PW._Settings.pending).to.deepEqual({})
                allowed = false
                expect(lib._WeaponScope()).to.exist()
                PW._Playlist.pendingAttempt = nil -- playlist owner already consumed the accepted attempt
                lib._WeaponPhase("PREMATCH", "PREMATCH")
                expect(lib._WeaponScope()).to.exist()
                expect(lib._CanPickupWeapon("outside")).to.beFalse()
                expect(lib._CanPickupWeapon("outside", nil, nil, true)).to.beNil() -- legacy ammo path stays unchanged
                expect(lib._CanPickupWeapon("pool_primary_1")).to.beNil()
                phase = "POSTMATCH"
                lib._WeaponPhase(phase)
                expect(lib._WeaponScope()).to.beNil()
            end
        },
        {
            name = "Weapon scope: core carries an accepted delayed target and rebuilds the scope on the new map",
            func = function()
                local lib, match, change = playlists(), assert(PW.Match), assert(PW.MapChange)
                local mode = { ClassName = "tdm" }
                local restoredScope = table.Copy(scope) --[[@as PW.PlaylistWeaponScope]]
                restoredScope.presetLevels = true
                ---@type table<string, string>
                local adapters = {}
                for class in pairs(restoredScope.members) do adapters[class] = "arc9" end
                restoredScope.digest = assert(lib._WeaponFingerprint(restoredScope, adapters))
                PW._Playlist.injectedWeaponScope = function(_, definition)
                    if allowed and definition ~= nil and definition.ClassName == "tdm" then return restoredScope end
                end
                local clock, map, count = 100, "gm_before", 5
                local diskPath = "privatewar/pw_test_weapon_pending.json"
                ---@type string?
                local disk
                PW._Match = match._NewStore({ clock = function() return clock end, log = function() end })
                PW._MapChange = change._NewStore({ clock = function() return clock end, delay = function() return 1 end,
                    map = function() return map end, time = function() return clock end,
                    mapChangeCount = function() return count end, resolveMode = function() return mode end,
                    path = diskPath, bots = function() return 0 end, log = function() end,
                    announce = function() end, changelevel = function() end })
                PW._Playlist.phase = match.GetPhase
                stub(PW._Playlist, "start").with(function(_, target) return match.Start(mode, target) end)
                stub(PW.Settings, "_NewMatch").with(function() end)
                stub(PW.Settings, "_EndMatch").with(function() end)
                stub(assert(PW.Enable), "_NewMatch").with(function() end)
                stub(net, "Start").with(function() end)
                stub(net, "WriteString").with(function() end)
                stub(net, "Broadcast").with(function() end)
                stub(PW, "Notify").with(function(name, to)
                    if name == "PW_PhaseChange" then lib._WeaponPhase(to --[[@as string]]) end
                end)
                stub(PW.Settings, "_ForFile").with(function() return {} end)
                stub(PW.Settings, "_FromFile").with(function() end)
                stub(file, "CreateDir").with(function() end)
                stub(file, "Write").with(function(path, text) if path == diskPath then disk = text end end)
                stub(file, "Exists").with(function(path) return path == diskPath and disk ~= nil end)
                stub(file, "Read").with(function(path) if path == diskPath then return disk end end)
                stub(file, "Delete").with(function(path) if path == diskPath then disk = nil end end)
                expect(lib.Start("pool_test")).to.beTrue()
                expect(match.GetPhase()).to.equal("LOBBY")
                expect(lib._WeaponScope()).to.beNil()
                clock = 102
                change._Tick()
                local accepted = assert(disk)
                local saved = assert(change._Decode(accepted))
                expect(saved.playlist).to.equal("pool_test")
                expect(saved.playlistWeapons).to.equal(restoredScope.digest)
                expect(saved.playlistSettings).to.deepEqual({ ["bots.difficulty"] = "veteran" })
                map, count = "gm_pool", 6
                PW._MapChange.changing = nil
                for _, overrides in ipairs({ { ["bots.difficulty"] = "mix" },
                    { ["bots.difficulty"] = "veteran", ["bots.fill"] = 24 } }) do
                    local forged = table.Copy(saved)
                    forged.playlistSettings = overrides
                    disk = util.TableToJSON(forged)
                    expect(change._Apply()).to.beFalse()
                    expect(match.GetPhase()).to.equal("LOBBY")
                end
                disk = accepted
                restrictDefinition = false
                PW._Playlist.entries, PW._Playlist.definitions = nil, nil
                expect(change._Apply()).to.beFalse() -- same id was replaced with an unrestricted declaration
                expect(match.GetPhase()).to.equal("LOBBY")
                restrictDefinition = true
                PW._Playlist.entries, PW._Playlist.definitions = nil, nil
                local version = saved.v
                saved.playlistWeapons = nil
                disk = util.TableToJSON(saved)
                local validWithoutDigest, missingReason = change._Apply()
                expect(validWithoutDigest).to.beFalse()
                expect(missingReason).to.equal("corrupt")
                saved.v = 1
                disk = util.TableToJSON(saved)
                expect(change._Apply()).to.beFalse() -- legacy ordinary records cannot restore a restricted playlist
                saved.playlistWeapons = scope.digest
                disk = util.TableToJSON(saved)
                expect(change._Apply()).to.beFalse() -- do not accept a fingerprint with the legacy schema
                saved.v, saved.playlistWeapons = version, "not-a-digest"
                disk = util.TableToJSON(saved)
                local validMalformed, malformedReason = change._Apply()
                expect(validMalformed).to.beFalse()
                expect(malformedReason).to.equal("corrupt")
                saved.playlistWeapons = string.rep("b", 64)
                disk = util.TableToJSON(saved)
                expect(change._Apply()).to.beFalse() -- known schema, different accepted composition
                disk, allowed = accepted, false
                expect(change._Apply()).to.beFalse() -- no supported composition on the restored target
                expect(match.GetPhase()).to.equal("LOBBY")
                disk, allowed = accepted, true
                expect(change._Apply()).to.beTrue()
                expect(match.GetPhase()).to.equal("PREMATCH")
                expect(assert(lib._WeaponScope()).presetLevels).to.beTrue()
                match.Abort("test abort")
                expect(lib._WeaponScope()).to.beNil()
            end
        },
        {
            name = "Weapon scope: a waiting restore leaves pending alone and supplies disk settings on accepted resume",
            func = function()
                local state, values, match, change = delayedRestore(stub)
                local prior = { ["bots.fill"] = 3 }
                PW._Settings.pending = prior
                expect(change._Apply()).to.beTrue()
                expect(match.GetPhase()).to.equal("LOBBY")
                expect(PW._Settings.pending).to.equal(prior)
                prior["bots.fill"] = 4
                state.ready = true
                expect(match._TickStart()).to.beTrue()
                expect(match.GetPhase()).to.equal("PREMATCH")
                expect(state.used).to.deepEqual(values)
                match.Abort("test cleanup")
            end
        },
        {
            name = "Weapon scope: delayed digest refusal preserves settings edited while waiting",
            func = function()
                local state, _, match, change = delayedRestore(stub)
                expect(change._Apply()).to.beTrue()
                local newer = { ["bots.fill"] = 4 }
                PW._Settings.pending = newer
                allowed, state.ready = false, true
                expect(match._TickStart()).to.beTrue()
                expect(match.GetPhase()).to.equal("LOBBY")
                expect(PW._Settings.pending).to.equal(newer)
                expect(playlists()._WeaponScope()).to.beNil()
            end
        },
        {
            name = "Weapon scope: map timeout never publishes a restricted pending settings snapshot",
            func = function()
                local state, _, match, change = delayedRestore(stub)
                local prior = { ["bots.fill"] = 3 }
                PW._Settings.pending = prior
                expect(change._Apply()).to.beTrue()
                state.clock = state.clock + 120
                expect(match._TickStart()).to.beTrue()
                expect(assert(match.GetAbortReason())).to.equal("S&D map readiness timed out; choose another map")
                expect(PW._Settings.pending).to.equal(prior)
            end
        },
        {
            name = "Weapon scope: a legacy writer cannot admit restricted cross-map starts after module reload",
            func = function()
                local lib, change = playlists(), assert(PW.MapChange)
                PW._MapChange = change._NewStore({ map = function() return "gm_old" end })
                change._WeaponVersion = nil
                expect(lib.Start("pool_test")).to.beFalse()
                expect(lib._PendingStart("tdm", "gm_pool")).to.beNil()
                expect(lib.Start("normal")).to.beTrue()
                PW._MapChange.map = function() return "gm_pool" end
                expect(lib.Start("pool_test")).to.beTrue()
            end
        },
        {
            name = "Weapon scope: an old store uses the current default builder and persists its fingerprint",
            func = function()
                local lib = playlists()
                local change = assert(PW.MapChange)
                local current = table.Copy(scope) --[[@as PW.PlaylistWeaponScope]]
                ---@type table<string, string>
                local adapters = {}
                for class in pairs(current.members) do adapters[class] = "current_adapter" end
                current.digest = lib._WeaponFingerprint(current, adapters)
                PW._Playlist.injectedWeaponScope = nil
                rawset(PW._Playlist, "weaponScope", function() return nil, "old cached builder" end)
                local builds = 0
                stub(lib, "_BuildWeaponScope").with(function()
                    builds = builds + 1
                    return current
                end)
                expect(lib.Start("pool_test")).to.beTrue()
                expect(builds > 0).to.beTrue()
                local accepted = assert(PW._Playlist.pendingAttempt)
                expect(accepted.mode).to.equal("ffa")
                expect(accepted.map).to.equal("gm_pool")
                local diskPath, writes = "privatewar/pw_test_builder_pending.json", 0
                stub(PW.Settings, "_ForFile").with(function() return {} end)
                stub(file, "CreateDir").with(function() end)
                stub(file, "Exists").with(function(path) return path == diskPath and writes == 1 end)
                stub(file, "Write").with(function(path, text)
                    expect(path).to.equal(diskPath)
                    writes = writes + 1
                    local written = assert(change._Decode(text))
                    expect(written.v).to.equal(2)
                    expect(written.mode).to.equal(accepted.mode)
                    expect(written.map).to.equal(accepted.map)
                    expect(written.playlist).to.equal("pool_test")
                    expect(written.playlistWeapons).to.equal(assert(current.digest))
                end)
                PW._MapChange = change._NewStore({
                    path = diskPath, changelevel = function() end, log = function() end
                })
                expect(change._Begin({ ClassName = accepted.mode }, accepted.map)).to.beTrue()
                expect(writes).to.equal(1)
            end
        },
        {
            name = "Weapon scope: stale restore refuses; accepted restore rechecks composition and abort clears it",
            func = function()
                local lib = playlists()
                expect(lib._RestoreStart("pool_test", "dom", "gm_pool", scope.digest)).to.beFalse()
                expect(lib._RestoreStart("pool_test", "tdm", "gm_pool", scope.digest)).to.beTrue()
                restrictDefinition = false
                PW._Playlist.entries, PW._Playlist.definitions = nil, nil
                expect(lib._CheckWeaponStart("tdm", "gm_pool")).to.beFalse() -- reload while readiness is waiting
                restrictDefinition = true
                PW._Playlist.entries, PW._Playlist.definitions = nil, nil
                allowed = false
                expect(lib._CheckWeaponStart("tdm", "gm_pool")).to.beFalse()
                expect(lib._WeaponScope()).to.beNil()
                allowed = true
                local ok, _, prepared = lib._CheckWeaponStart("tdm", "gm_pool")
                expect(ok).to.beTrue()
                lib._AcceptStart("tdm", "gm_pool", prepared)
                phase = "PREMATCH"
                lib._WeaponPhase(phase)
                expect(lib._WeaponScope()).to.exist()
                phase = "LOBBY"
                lib._WeaponPhase(phase)
                expect(lib._WeaponScope()).to.beNil()
            end
        },
        {
            name = "Weapon scope: custom locks are exact; a forged class pick cannot replace the saved normal pick",
            func = function()
                local lib, loadout = playlists(), classes()
                local ply = { IsBot = function() return false end } --[[@as Player]]
                if PW.Unlocks ~= nil then stub(PW.Unlocks, "IsUnlocked").with(function() return true, "default" end) end
                PW._LoadoutClasses.picks[ply] = "custom:1"
                loadout._OnClasses(ply, { { name = "Normal", loadout = { primary = "outside" } } })
                expect(assert(loadout.GetClass(ply)).primary).to.equal("outside")
                expect(lib.Start("pool_test")).to.beTrue()
                phase = "LIVE"
                lib._WeaponPhase("PREMATCH")
                local state = loadout.ClassState(ply)
                expect(#state.entries).to.equal(6)
                expect(loadout._ClassCards(state)[1].text).to.equal("Not allowed in Pool Test")
                expect(state.entries[1].reason).to.equal("Not allowed in Pool Test")
                expect(state.entries[1].loadout.primary).to.equal("outside")
                expect(state.selected).to.equal("playlist:playlist_1")
                expect(loadout._OnPick(ply, "custom:1")).to.beFalse()
                expect(loadout._OnPick(ply, "preset:run_and_gun")).to.beFalse()
                expect(loadout._OnPick(ply, "playlist:playlist_1")).to.beTrue()
                expect((loadout.Resolve(ply)).primary).to.equal("pool_primary_1")
                expect(loadout._OnPick(ply, "playlist:playlist_2")).to.beTrue()
                local retainedStore = PW._LoadoutClasses
                retainedStore.scopedApplied, retainedStore.scopedNotInstalled = nil, nil
                expect(loadout.ClassState(ply).selected).to.equal("playlist:playlist_2")
                expect((loadout.Resolve(ply)).primary).to.equal("pool_primary_2")
                phase = "LOBBY"
                lib._WeaponPhase(phase)
                expect(loadout.RefreshClasses(ply).selected).to.equal("custom:1")
                expect(assert(loadout.GetClass(ply)).primary).to.equal("outside")
            end
        },
        {
            name = "Weapon scope: only an exact resolved preset can grant borrowed weapons to its actor",
            func = function()
                local lib, loadout = playlists(), classes()
                local fixture = table.Copy(scope) --[[@as PW.PlaylistWeaponScope]]
                fixture.presetLevels = true
                PW._Playlist.injectedWeaponScope = function() return fixture end
                local budget, cost = 10, 2
                local definition = { Category = "ar", Unlock = 5 }
                local function lookup() definition.Cost = cost return definition end
                stub(PW._LoadoutClasses, "context").with(function()
                    return { budget = budget, maxattachments = 0, lookup = lookup }
                end)
                stub(loadout, "_RegistryLookup").with(lookup)
                stub(assert(PW.Unlocks), "IsUnlocked").with(function() return false, "level" end)
                stub(assert(PW.Unlocks), "Requirement").with(function()
                    return { unlocked = false, reason = "level", level = 5 }
                end)
                stub(PW, "Ask").with(function() return nil end)
                local setting = PW.Setting
                stub(PW, "Setting").with(function(id)
                    if id == "bots.classes" then return { preset = true, players = true } end
                    return setting(id)
                end)
                ---@param name string
                ---@param _ Player
                ---@param value any
                local function offerProvider(name, _, value)
                    if name ~= "PW_BotLoadoutCandidates" then return end
                    local candidates = value --[[@as PW.BotClassEntry[] ]]
                    candidates[1] = { ref = "preset:playlist_2", source = "generated", name = "Copy",
                        loadout = { primary = "pool_primary_2" } }
                end
                stub(PW, "Notify").with(offerProvider)
                local function actor(bot)
                    return { IsBot = function() return bot end, StripWeapons = function() end,
                        RemoveAllAmmo = function() end } --[[@as Player]]
                end
                local human, bot, rejoined = actor(false), actor(true), actor(false)
                local raw = { primary = "pool_primary_2" }
                local upload = { name = "Copied", loadout = raw }
                loadout._OnClasses(human, { upload })
                expect(loadout._OnPick(human, "playlist:playlist_2")).to.beFalse()
                expect(lib.Start("pool_test")).to.beTrue()
                phase = "PREMATCH"
                lib._WeaponPhase(phase)
                expect(loadout._OnPick(human, "custom:1")).to.beFalse()
                expect(loadout._OnPick(human, "playlist:playlist_2")).to.beTrue()
                expect(loadout.ClassState(rejoined).selected).to.equal("playlist:playlist_1")
                ---@type string[]
                local calls = {}
                ---@param ply Player
                ---@param class string
                local function recordGive(ply, class)
                    expect(lib._CanPickupWeapon(class, ply)).to.beNil()
                    expect(lib._CanPickupWeapon(class, rejoined)).to.beFalse()
                    calls[#calls + 1] = class
                end
                stub(PW.WeaponAmmo, "_GiveDeferred").with(recordGive)
                expect(lib._CanPickupWeapon(raw.primary, human)).to.beFalse()
                local abortReason = nil --[[@as string?]]
                stub(assert(PW.Match), "GetPhase").with(function() return phase end)
                stub(assert(PW.Match), "GetAbortReason").with(function() return abortReason end)
                stub(assert(PW.MatchIntro), "_Spawning").with(function() return phase == "PREMATCH" end)
                stub(loadout, "_SendSpawnPerks").with(function() end)
                local staged = loadout.Resolve(human)
                expect(staged.primary).to.equal(raw.primary)
                expect(loadout.Give(human, staged)).to.deepEqual({})
                expect(loadout._OnPlayerLoadout(human)).to.beTrue()
                expect(calls).to.deepEqual({})
                phase = "LIVE"
                loadout.Give(human, raw)
                expect(calls).to.deepEqual({})
                local resolved = loadout.Resolve(human)
                loadout.Give(rejoined, resolved)
                expect(calls).to.deepEqual({})
                expect(loadout._OnPlayerLoadout(human)).to.beTrue()
                expect(calls).to.deepEqual({ raw.primary })
                expect(lib._CanPickupWeapon(raw.primary, human)).to.beFalse()
                local botLib = bots()
                expect(#botLib.PoolFor(bot)).to.equal(5)
                PW._BotLoadouts.picks[bot] = "preset:playlist_2"
                expect(assert(botLib.Assign(bot, 0)).name).to.equal("Pool preset 2")
                local botLoadout = loadout.Resolve(bot)
                loadout.Give(bot, botLoadout)
                botLib.Clear(bot)
                loadout.Give(bot, botLoadout)
                local fallback = loadout.Resolve(bot)
                loadout.Give(bot, fallback)
                expect(calls).to.deepEqual({ raw.primary, raw.primary, "pool_primary_1" })
                local changed = loadout.Resolve(human)
                changed.secondary = "pool_primary_1"
                loadout.Give(human, changed)
                local overBudget = loadout.Resolve(human)
                budget = 1
                loadout.Give(human, overBudget)
                budget = 10
                local aborting = loadout.Resolve(human)
                abortReason = "queued abort"
                loadout.Give(human, aborting)
                abortReason = nil
                local stale = loadout.Resolve(human)
                phase = "LOBBY"
                lib._WeaponPhase(phase)
                loadout.Give(human, stale)
                expect(calls).to.deepEqual({ raw.primary, raw.primary, "pool_primary_1" })
                expect(loadout.RefreshClasses(human).selected).to.equal("")
                expect(loadout._OnPick(human, "custom:1")).to.beFalse()
                expect(PW._LoadoutClasses.uploads[human]).to.deepEqual({ upload })
                expect(loadout.GetClass(human)).to.beNil()
            end
        },
        {
            name = "Weapon scope: a queued abort during the registered pickup callback revokes a loan immediately",
            func = function()
                local lib, loadout, match = playlists(), classes(), assert(PW.Match)
                local fixture = table.Copy(scope) --[[@as PW.PlaylistWeaponScope]]
                fixture.presetLevels = true
                local strips, notifications, entered = 0, 0, 0
                local actor = { IsBot = function() return true end, RemoveAllAmmo = function() end,
                    StripWeapons = function() strips = strips + 1 end } --[[@as Player]]
                fixture.current = function(class)
                    if loadout._GivingScopedWeapon(actor, class) ~= nil then
                        entered = entered + 1
                        expect(match.Abort("adapter callback refused")).to.beTrue()
                    end
                    return true
                end
                PW._Match = match._NewStore({ log = function() end })
                PW._Playlist.phase = match.GetPhase
                PW._Playlist.injectedWeaponScope = function() return fixture end
                stub(assert(PW.Unlocks), "Requirement").with(function()
                    return { unlocked = false, reason = "level", level = 5 }
                end)
                stub(PW, "Ask").with(function() return nil end)
                stub(PW, "Notify").with(function(name)
                    if name == "PW_LoadoutGiven" then notifications = notifications + 1 end
                end)
                stub(assert(PW.MapChange), "_Cancel").with(function() end)
                stub(lib, "_StartFailed").with(function() end)
                expect(lib.Start("pool_test")).to.beTrue()
                PW._Match.phase, PW._Match.busy = "LIVE", true -- abort queues rollback until phase listeners return
                lib._WeaponPhase("PREMATCH")
                local owner = assert(PW.Modules.Get("playlists"))
                local handlers = hook.GetTable() --[[@as table<string, table<any, function>>]]
                local pickup = assert(handlers.PlayerCanPickupWeapon[owner])
                stub(PW.WeaponAmmo, "_GiveDeferred").with(function(_, class)
                    expect(pickup(owner, actor, { GetClass = function() return class end })).to.beFalse()
                end)
                local resolved = loadout.Resolve(actor)
                expect(resolved.primary).to.equal("pool_primary_1")
                loadout.Give(actor, resolved)
                expect({ entered, #PW._Match.queue, match.GetPhase() }).to.deepEqual({ 1, 1, "LIVE" })
                expect(match.GetAbortReason()).to.equal("adapter callback refused")
                expect({ strips, notifications }).to.deepEqual({ 1, 0 })
                local alreadyAborting = loadout.Resolve(actor)
                loadout.Give(actor, alreadyAborting)
                expect({ strips, notifications }).to.deepEqual({ 1, 0 })
            end
        },
        {
            name = "Weapon scope: entitled authored slot aliases keep their builds and still obey live checks",
            func = function()
                local lib, loadout = playlists(), classes()
                local fixture = table.Copy(scope) --[[@as PW.PlaylistWeaponScope]]
                local adapterOk, budget, banned = true, 5, false
                fixture.presetLevels = true
                fixture.current = function() return adapterOk end
                PW._Playlist.injectedWeaponScope = function() return fixture end
                local actor = { IsBot = function() return true end, StripWeapons = function() end,
                    RemoveAllAmmo = function() end } --[[@as Player]]
                local rifle = "pool_primary_1"
                stub(assert(PW.Unlocks), "IsUnlocked").with(function() return true, "purchase" end)
                stub(assert(PW.Unlocks), "Requirement").with(function()
                    return { unlocked = true, reason = "purchase" }
                end)
                stub(PW, "Ask").with(function() return nil end)
                stub(PW, "Notify").with(function() end)
                stub(loadout, "_ValidateBuild").with(function(_, _, build) return build, {} end)
                stub(PW._LoadoutClasses, "context").with(function()
                    return { budget = budget, maxattachments = 1, bannedWeapons = { [rifle] = banned },
                        lookup = function() return { Category = "ar", Cost = 2 } end }
                end)
                expect(lib.Start("pool_test")).to.beTrue()
                phase = "LIVE"
                lib._WeaponPhase("PREMATCH")
                local scalar = { primary = rifle, builds = { primary = { optic = "reddot" } } }
                local singleton = { primary = { rifle }, builds = scalar.builds }
                expect(loadout._ScopedRawAvailable(actor, scalar)).to.beTrue()
                expect(loadout._ScopedRawAvailable(actor, singleton)).to.beTrue()
                expect(loadout._ScopedRawAvailable(actor, { primary = { rifle, rifle } })).to.beFalse()
                local calls = 0
                stub(PW.WeaponAmmo, "_GiveDeferred").with(function() calls = calls + 1 end)
                loadout.Give(actor, singleton)
                expect(calls).to.equal(1)
                adapterOk = false
                expect(loadout._ScopedRawAvailable(actor, singleton)).to.beFalse()
                adapterOk, budget = true, 2
                expect(loadout._ScopedRawAvailable(actor, singleton)).to.beFalse()
                budget, banned = 5, true
                expect(loadout._ScopedRawAvailable(actor, singleton)).to.beFalse()
            end
        },
        {
            name = "Weapon scope: deleting earlier custom classes does not silently change the ordinary pick",
            func = function()
                local lib, loadout = playlists(), classes()
                local ply = { IsBot = function() return false end } --[[@as Player]]
                if PW.Unlocks ~= nil then stub(PW.Unlocks, "IsUnlocked").with(function() return true, "default" end) end
                local a = { name = "A", loadout = { primary = "outside_a" } }
                local b = { name = "B", loadout = { primary = "outside_b" } }
                local c = { name = "C", loadout = { primary = "outside_c" } }
                loadout._OnClasses(ply, { a, b, c })
                expect(loadout._OnPick(ply, "custom:2")).to.beTrue()
                expect(lib.Start("pool_test")).to.beTrue()
                phase = "LIVE"
                lib._WeaponPhase("PREMATCH")
                loadout._OnClasses(ply, { b, c })
                expect(PW._LoadoutClasses.picks[ply]).to.equal("custom:1")
                loadout._OnClasses(ply, { c })
                expect(PW._LoadoutClasses.picks[ply]).to.beNil()
                phase = "LOBBY"
                lib._WeaponPhase(phase)
                expect(loadout.RefreshClasses(ply).selected).to.equal("")
                expect(loadout.GetClass(ply)).to.beNil()
            end
        },
        {
            name = "Weapon scope: attachment mismatch repairs this match only and is absent from the next spawn",
            func = function()
                local lib, loadout = playlists(), classes()
                local ply = { IsBot = function() return false end } --[[@as Player]]
                if PW.Unlocks ~= nil then stub(PW.Unlocks, "IsUnlocked").with(function() return true, "default" end) end
                stub(assert(PW.Progression), "LockedOptions").with(function() return {} end)
                stub(assert(PW.Progression), "GetWeaponLevel").with(function() return 5 end)
                stub(PW.Loadout, "_ValidateBuild").with(function(_, _, build) return build, {} end)
                local class = { name = "Built", loadout = { primary = "pool_primary_1",
                    builds = { primary = { optic = "reddot" } } } }
                local alternate = { name = "Alternate", loadout = class.loadout }
                local initial = loadout._OnClasses(ply, { class, alternate })
                expect(initial.entries[1].reason).to.equal("slot primary holds 1 attachments, at most 0")
                expect(loadout._OnPick(ply, "custom:1")).to.beFalse()
                local baseContext = PW._LoadoutClasses.context
                stub(PW._LoadoutClasses, "context").with(function()
                    local ctx = baseContext()
                    ctx.maxattachments = 1
                    return ctx
                end)
                expect(loadout._OnPick(ply, "custom:1")).to.beTrue()
                expect(lib.Start("pool_test")).to.beTrue()
                phase = "LIVE"
                lib._WeaponPhase("PREMATCH")
                expect(loadout._OnPick(ply, "custom:1")).to.beTrue()
                local attempts, notices = 0, 0
                local api = { gunsmith = function() return true end,
                    apply = function() attempts = attempts + 1 return {} end,
                    tell = function() notices = notices + 1 end, name = function() return "Primary" end }
                local entities = { primary = {} }
                local firstLife = loadout.Resolve(ply)
                expect(loadout._OnPick(ply, "custom:2")).to.beTrue()
                loadout._GunsmithOnGive(ply, firstLife, entities, api)
                expect((loadout.Resolve(ply)).builds).to.deepEqual({ primary = { optic = "reddot" } })
                expect(loadout._OnPick(ply, "custom:1")).to.beTrue()
                local nextLife = loadout.Resolve(ply)
                expect(nextLife.builds).to.beNil()
                loadout._GunsmithOnGive(ply, nextLife, entities, api)
                expect(attempts).to.equal(1)
                expect(notices).to.equal(1)
                phase = "LOBBY"
                lib._WeaponPhase(phase)
                expect(loadout.RefreshClasses(ply).selected).to.equal("custom:1")
                expect(assert(loadout.GetClass(ply)).builds).to.deepEqual({ primary = { optic = "reddot" } })
            end
        },
        {
            name = "Weapon scope: equipped grenade Give is exact and synchronous for a human or bot",
            func = function()
                local lib, equip = playlists(), assert(PW.Equipment)
                expect(lib.Start("pool_test")).to.beTrue()
                phase = "LIVE"
                lib._WeaponPhase("PREMATCH")
                local grenade = "weapon_pw_frag"
                local nextActor = {} --[[@as Player]]
                stub(PW, "Ask").with(function() return nil end)
                local store = assert(equip._NewStore)({ publish = function() end })
                rawset(PW, "_Equipment", store)
                local valid = IsValid
                stub(_G, "IsValid").with(function(value) return istable(value) or valid(value) end)
                for _, bot in ipairs({ false, true }) do
                    local actor = { IsBot = function() return bot end, HasWeapon = function() return false end,
                        Give = function(ply, class)
                            expect(class).to.equal(grenade)
                            expect(lib._CanPickupWeapon(class, ply, true)).to.beNil()
                            expect(lib._CanPickupWeapon(class, ply, false)).to.beFalse()
                            expect(lib._CanPickupWeapon(class, nextActor, true)).to.beFalse()
                            expect(lib._CanPickupWeapon("weapon_pw_flash", ply, true)).to.beFalse()
                            error("simulated engine failure")
                        end } --[[@as Player]]
                    store.players[actor] = { lethal = { id = "frag", weapon = grenade, armed = true, count = 1,
                        instance = {} --[[@as any]], last = -math.huge } }
                    expect(lib._CanPickupWeapon(grenade, actor)).to.beFalse()
                    expect(pcall(assert(equip._GiveWeapons), actor)).to.beFalse()
                    expect(lib._CanPickupWeapon(grenade, actor)).to.beFalse()
                    expect(lib._CanPickupWeapon("weapon_smg1", actor)).to.beFalse()
                end
            end
        },
        {
            name = "Weapon scope: foreign bot custom, provider and trusted override cannot equip outside weapons",
            func = function()
                expect(playlists().Start("pool_test")).to.beTrue()
                phase = "LIVE"
                playlists()._WeaponPhase("PREMATCH")
                local bot = { IsBot = function() return true end, StripWeapons = function() end,
                    RemoveAllAmmo = function() end } --[[@as Player]]
                local outside = { primary = "outside" }
                local loadout = classes()
                stub(loadout, "_RegistryLookup").with(function() return { Category = "ar" } end)
                stub(PW, "Setting").with(function(id)
                    if id == "bots.classes" then return { preset = true, players = true } end
                end)
                stub(PW, "Ask").with(function(name)
                    if name == "PW_PlayerLoadout" then return outside end
                    if name == "PW_ValidateLoadout" then return true end
                end)
                stub(PW, "Notify").with(function(name, _, value)
                    if name == "PW_BotLoadoutCandidates" then
                        local list = value --[[@as PW.BotClassEntry[] ]]
                        list[1] = { ref = "provider:test", source = "generated", name = "Outside",
                            loadout = outside }
                    end
                end)
                PW._BotLoadouts.players.test = { { key = "test:1", name = "Outside", loadout = outside } }
                local pool = bots().PoolFor(bot)
                expect(#pool).to.equal(5)
                for _, entry in ipairs(pool) do expect(scope.members[tostring(entry.loadout.primary)]).to.beTrue() end
                loadout.SetClass(bot, outside)
                expect((loadout.Resolve(bot)).primary).to.equal("pool_primary_1")
                expect(loadout.Validate(bot, outside)).to.beFalse()
                ---@type string[]
                local calls = {}
                ---@param _ Player
                ---@param class string
                local function give(_, class) calls[#calls + 1] = class end
                stub(PW.WeaponAmmo, "_GiveDeferred").with(give)
                loadout.Give(bot, outside)
                expect(calls).to.deepEqual({ "pool_primary_1" })
            end
        }
    }
}
