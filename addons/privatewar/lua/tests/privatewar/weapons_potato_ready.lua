---@param count integer
---@return table<string, PW.PotatoRegistered>
local function profiles(count)
    ---@type PW.PotatoActive
    local active = {}
    for i = 1, count do
        local class = "test_" .. i
        active[class] = { class = class, token = tostring(i), adapter = "test", stored = {} }
    end
    return active
end

---@param active table<string, PW.PotatoRegistered>
---@param tokens integer[]
---@param bits integer?
local function decode(active, tokens, bits)
    local index = 0
    return PW.Potato._ReadReport(active, bits or (16 + 32 * #tokens), function(width)
        if width == 16 then return #tokens end
        assert(width == 32)
        index = index + 1
        return assert(tokens[index])
    end)
end

---@type PW.AdapterStore, PW.PotatoActive, table<any, table<string, boolean>>
local savedAdapters, savedActive, savedPeers
---@type table<string, string>, boolean, PW.WeaponsCatalogStore
local savedSources, savedReady, savedCatalog
return {
    groupName = "PW Potato Guns: readiness",
    beforeEach = function()
        savedAdapters, PW._WeaponAdapters = PW._WeaponAdapters, PW.Adapters._NewStore()
        savedCatalog, PW._WeaponsCatalog = PW._WeaponsCatalog, { fills = {} }
        local lib = PW.Potato
        savedActive, savedPeers, savedSources, savedReady = lib.active, lib.peers, lib.sources, lib.catalogReady
        lib.sources = {}
    end,
    afterEach = function()
        PW._WeaponAdapters = savedAdapters
        PW._WeaponsCatalog = savedCatalog
        local lib = PW.Potato
        lib.active, lib.peers, lib.sources, lib.catalogReady = savedActive, savedPeers, savedSources, savedReady
    end,
    cases = {
        {
            name = "Refresh: lost assets and conflicting runtime definitions never grant or overwrite a weapon",
            func = function()
                local module = assert(PW.Modules.Get("weapons_potato")) --[[@as table<string, any>]]
                local row = { source = "fixture", name = "Test", world = "models/test.mdl", sound = "Test.Shot",
                    hold = "ar2", ammo = "AR2", rpm = 720, automatic = true, magazine = 30, pellets = 1,
                    near = 12, far = 6, start = 100, finish = 1100, spread = 0.03, reload = 2 }
                local adapter = { ClassName = "fixture", PotatoVersion = 1, IsAvailable = function() return true end,
                    ListPotatoWeapons = function() return { row } end }
                local runtime, stored, model, audio, registrations = "weapon_pw_potato_fixture", {}, true, true, 0
                stub(PW.WeaponAdapters, "GetEnabledList").returns({ adapter })
                stub(PW.Adapters, "Call").with(function(owner, method, ...) return owner[method](owner, ...) end)
                stub(PW.Adapters, "For").returns(adapter)
                PW._WeaponsCatalog.sources = { [adapter --[[@as PW.Adapter]]] = {} }
                stub(PW.Weapons, "Get").returns({})
                stub(PW.Weapons, "GetStored").with(function() return nil end)
                stub(player, "GetHumans").returns({})
                stub(weapons, "GetStored").with(function(class)
                    if class == runtime then return stored end
                    return {}
                end)
                stub(weapons, "Register").with(function(def) stored, registrations = def, registrations + 1 end)
                stub(file, "Exists").with(function(path) return path == row.world and model end)
                stub(util, "IsValidModel").returns(true)
                stub(game, "GetAmmoID").returns(1)
                stub(sound, "GetProperties").with(function() if audio then return {} end end)
                module:PW_WeaponsLoaded()
                expect(registrations).to.equal(0)
                stored = nil
                module:PW_WeaponsLoaded()
                expect(PW.Potato.active.fixture.class).to.equal(runtime)
                model = false
                module:PW_WeaponsLoaded()
                expect(PW.Potato.active.fixture).to.beNil()
                model, audio = true, false
                module:PW_WeaponsLoaded()
                expect(PW.Potato.active.fixture).to.beNil()
                audio = true
                module:PW_WeaponsLoaded()
                expect(PW.Potato.active.fixture.class).to.equal(runtime)
                stored = table.Copy(assert(stored))
                module:PW_WeaponsLoaded()
                expect(PW.Potato.active.fixture).to.beNil()
                expect(registrations).to.equal(1)
            end
        },
        {
            name = "Report requests wait for the catalogue and coalesce bursts below the receive rate",
            func = function()
                local delay = PW.Potato._ReportDelay
                expect(delay(false, nil, 0)).to.beNil()
                expect(delay(true, nil, 0)).to.equal(0)
                expect(assert(delay(true, 0, 0.1)) > 0.4).to.beTrue()
                expect(delay(true, 0, 1)).to.equal(0)
            end
        },
        {
            name = "Reports: 32, 33 and 200 profiles round trip; zero replaces an earlier acknowledgement",
            func = function()
                local peers = { a = { ["1"] = true } }
                for _, count in ipairs({ 32, 33, 200, 0 }) do
                    local active = profiles(count)
                    local tokens = PW.Potato._Tokens(active)
                    expect(#tokens).to.equal(count)
                    peers.a = decode(active, tokens)
                    expect(table.Count(peers.a)).to.equal(count)
                    expect(PW.Potato._Ready(peers, { "a" }, "1")).to.equal(count > 0)
                end
            end
        },
        {
            name = "Reports: reject malformed lengths, duplicate tokens and oversized reports without partial grants",
            func = function()
                local active = profiles(2)
                for _, bits in ipairs({ 0, 15, 16, 48, 79, 81, 112 }) do
                    expect(next(decode(active, { 1, 2 }, bits))).to.beNil()
                end
                expect(next(decode(active, { 1, 1 }))).to.beNil()
                local limit = PW.Potato._ReportLimit
                local tokens = PW.Potato._Tokens(profiles(limit + 1))
                expect(#tokens).to.equal(limit)
                expect(table.Count(decode(active, tokens))).to.equal(2)
                tokens[limit + 1] = limit + 1
                expect(next(decode(active, tokens))).to.beNil()
            end
        },
        {
            name = "Reports: peers veto individual profiles; unknown client tokens never enable a substitute",
            func = function()
                local active = profiles(200)
                local peers = { a = decode(active, { 1, 200, 201 }), b = decode(active, { 200 }) }
                expect(peers.a["201"]).to.beNil()
                expect(PW.Potato._Ready(peers, { "a", "b" }, "200")).to.beTrue()
                expect(PW.Potato._Ready(peers, { "a", "b" }, "1")).to.beFalse()
                expect(PW.Potato._Ready(peers, { "a", "new" }, "200")).to.beFalse()
            end
        },
        {
            name = "Categories: only conventional guns have substitute models and handling defaults",
            func = function()
                local models = { ar = "rif_m4a1", smg = "smg_mp5", pistol = "pist_deagle", dmr = "snip_awp",
                    lmg = "rif_ak47", sniper = "snip_awp", shotgun = "shot_m3super90" }
                for category, model in pairs(models) do
                    local row = assert(PW.Potato._Category(category))
                    expect(row.model).to.equal("models/weapons/w_" .. model .. ".mdl")
                    expect(#row.hold > 0 and row.spread > 0 and row.reload > 0).to.beTrue()
                end
                expect(PW.Potato._Category(nil)).to.beNil()
                expect(PW.Potato._Category("special")).to.beNil()
                expect(PW.Potato._Category("unknown")).to.beNil()
            end
        }
    }
}
