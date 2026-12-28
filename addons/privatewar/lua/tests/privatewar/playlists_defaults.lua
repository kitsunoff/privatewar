local function lib() return assert(PW.Playlist) end
local monday, day = 1794182400, 86400 -- 2026-11-09 UTC
local windows = {
    { id = "tfa_only", first = 0, last = 2 },
    { id = "mwbase_only", first = 2, last = 4 },
    { id = "arc9_only", first = 4, last = 7 }
}

-- Exercise the real server admission and match snapshot with an isolated catalogue and no live map change.
---@param definition table
---@param now number
---@return { phase: PW.PhaseName, refuse: boolean, missing: boolean }
local function install(definition, now)
    local active = ""
    local state = { phase = "LOBBY" --[[@as PW.PhaseName]], refuse = false, missing = false }
    PW._Playlist = lib()._NewStore({
        luaEntries = function() return { definition } end, facts = function() return {} end,
        phase = function() return state.phase end, time = function() return now end,
        broadcast = function() end, log = function() end,
        pool = function() return { "gm_construct" } end, fits = function() return true end,
        getActive = function() return active end, setActive = function(id) active = id end,
        weaponScope = function()
            if state.missing then return nil, "missing weapons" end
            return { members = {}, presets = {}, current = function() return true end, reason = "fixture" }
        end,
        start = function(mode, map)
            if state.refuse then return false end
            local ok, _, scope = lib()._CheckWeaponStart(mode, map)
            if not ok then return false end
            local overrides = lib()._AcceptStart(mode, map, scope)
            PW.Settings._NewMatch(assert(PW.Registries.modes.Get(mode)), overrides)
            return true
        end
    })
    return state
end

---@param id string
---@return table?
local function content(id)
    local source = assert(PW.Playlists).GetStored(id)
    if source == nil then return nil end
    -- Copy only content fields, never the registry owner or frozen startup cache.
    return { ClassName = id, Name = source.Name, Description = source.Description,
        Modes = source.Modes, Maps = source.Maps, Settings = source.Settings, IsActive = source.IsActive,
        Weapons = source.Weapons, _BorrowPresetLevels = source._BorrowPresetLevels }
end

---@param expect any
---@param id string
---@param now number
local function checkStart(expect, id, now)
    install(assert(content(id)), now)
    expect(lib().Start(id)).to.beTrue()
    expect(PW.Setting("bots.difficulty")).to.equal("veteran")
    if id == "ground_war" then
        local entry = assert(lib().Get(id))
        local card = lib()._Summary(entry, entry.Settings["bots.fill"])
        expect(card.name).to.equal("Ground War TDM 24")
        expect(card.fill).to.equal(24)
        expect(string.find(card.summary, "24-player", 1, true) ~= nil).to.beTrue()
        expect(PW.Setting("bots.fill")).to.equal(24)
    end
    PW.Settings._EndMatch()
    expect(PW.Setting("bots.difficulty")).to.equal("recruit")
end

return {
    groupName = "Playlist calendar and match defaults",
    beforeEach = function(state)
        state.store, state.settings = PW._Playlist, PW._Settings
        PW._Settings = PW.Settings._NewStore()
        assert(PW.Settings.Set("bots.difficulty", "recruit"))
    end,
    afterEach = function(state)
        PW._Playlist, PW._Settings = state.store, state.settings
    end,
    cases = {
        {
            name = "Only windows switch at UTC midnight and report the next start even across Sunday",
            func = function()
                stub(lib(), "_RotationWindow").with(function() error("optional calendar used a core helper") end)
                for _, window in ipairs(windows) do
                    local first, last = monday + window.first * day, monday + window.last * day
                    local source = assert(PW.Playlists).GetStored(window.id)
                    if source == nil then
                        expect(lib().Get(window.id)).to.beNil()
                        continue
                    end
                    ---@type fun(self: table, now: number): boolean, number
                    local predicate = assert(source.IsActive)
                    for _, sample in ipairs({ { first - 1, false, first }, { first, true, last },
                        { last - 1, true, last }, { last, false, first + 7 * day },
                        { first + 7 * day, true, last + 7 * day }, { first, true, last } }) do
                        local now = sample[1] --[[@as number]]
                        local active, boundary = predicate(source, now)
                        expect(active).to.equal(sample[2])
                        expect(boundary).to.equal(sample[3])
                        expect(lib()._Evaluate(source, now)).to.deepEqual({ valid = true, active = active,
                            nextChange = boundary })
                    end
                end
            end
        },
        {
            name = "Missing weapons suppress both current and upcoming Only boundaries and prevent launch",
            func = function()
                for _, window in ipairs(windows) do
                    local first = monday + window.first * day
                    -- Even without the integration, exercise both sides of the weapon-availability gate.
                    local definition = content(window.id) or { ClassName = window.id, Name = window.id,
                        Modes = { tdm = 1 },
                        Weapons = {}, IsActive = function(_, utc)
                            if utc < first then return false, first end
                            return true, monday + window.last * day
                        end }
                    for _, now in ipairs({ first - 1, first }) do
                        local state = install(definition, now)
                        state.missing = true
                        lib().RefreshAvailability(now)
                        expect(lib().GetAvailability(window.id)).to.deepEqual({ active = false, valid = false })
                        expect(lib().Start(window.id)).to.beFalse()
                    end
                end
            end
        },
        {
            name = "Shipped playlists start with Veteran including installed optional entries and Ground War 24",
            func = function()
                stub(lib(), "_RotationFacts").with(function()
                    return { maps = { "gm_construct", "mp_shipment" }, infection = true,
                        modes = { tdm = true, ffa = true, dom = true, kc = true,
                            hardpoint = true, pw_infection = true },
                        fits = function() return true end }
                end)
                if lib().Get("pack1_crossfire") ~= nil then checkStart(expect, "pack1_crossfire", monday) end
                for _, id in ipairs({ "free_for_all", "tdm_ffa", "small_map_moshpit", "ffa_frenzy" }) do
                    checkStart(expect, id, monday)
                end
                checkStart(expect, "objective_chaos", monday + day)
                checkStart(expect, "shipment_weekends", monday + 5 * day)
                checkStart(expect, "ground_war", monday + 5 * day)
                if PW.Registries.modes.Get("pw_infection") ~= nil then
                    checkStart(expect, "infected", monday + 18 * 3600)
                end
                for _, window in ipairs(windows) do
                    if assert(PW.Playlists).GetStored(window.id) ~= nil then
                        checkStart(expect, window.id, monday + window.first * day)
                    end
                end
            end
        },
        {
            name = "Vote reapplies Veteran but refused starts and subsequent Custom snapshots keep host difficulty",
            func = function()
                local mode = assert(PW.Registries.modes.Get("tdm"))
                local state = install({ ClassName = "example", Name = "Example", Modes = { tdm = 1 } }, monday)
                state.refuse = true
                expect(lib().Start("example")).to.beFalse()
                expect(PW.Setting("bots.difficulty")).to.equal("recruit")
                expect(lib().SetActive("example")).to.beTrue()
                state.phase = "VOTE"
                PW.Settings._NewMatch(mode, lib()._AcceptStart("tdm", "gm_construct"))
                expect(PW.Setting("bots.difficulty")).to.equal("veteran")
                PW.Settings._EndMatch()
                state.phase = "LOBBY"
                -- An archived selection is not an accepted playlist start.
                PW.Settings._NewMatch(mode, lib()._AcceptStart("tdm", "gm_construct"))
                expect(PW.Setting("bots.difficulty")).to.equal("recruit")
            end
        },
        {
            name = "Explicit addon difficulty overrides the playlist default",
            func = function()
                install({ ClassName = "example", Name = "Example", Modes = { tdm = 1 },
                    Settings = { ["bots.difficulty"] = "hardened" } }, monday)
                expect(lib().Start("example")).to.beTrue()
                expect(PW.Setting("bots.difficulty")).to.equal("hardened")
            end
        }
    }
}
