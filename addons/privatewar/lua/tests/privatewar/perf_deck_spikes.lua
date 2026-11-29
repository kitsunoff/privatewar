-- Frame spikes on the Steam Deck (changes/in-progress/deck-perf-frame-drops.md, docs/perf-report.md "Deck frame
-- spikes"). Each case pins one fix: the same answer as before without the work that made a long frame.
--   * PW.Setting outside the match snapshot rebuilt the sorted mode and module lists on every call (about 23 us on
--     the Deck, called about 2000 times when a bot death harvests a human's classes: a 50 to 70 ms frame). The
--     registry now has a revision that changes whenever GetList can answer differently, and the settings index is
--     reused while both registries and their revisions stay the same.

---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

local testKind = "pwt_perf_spikes"

---@return PW.Registry
local function newRegistry()
    return PW.Registry.New(testKind, { log = function() end, preRegister = function() end })
end

---@class PWT.CountedRegistry
---@field revision integer
---@field lists integer GetList calls
---@field GetList fun(): table[]
---@field _Revision fun(): integer

---A registry stand-in with a revision and a GetList call counter.
---@param entities table[]
---@return PWT.CountedRegistry
local function countedRegistry(entities)
    ---@type PWT.CountedRegistry
    local fake = { revision = 1, lists = 0, GetList = function() return {} end, _Revision = function() return 0 end }
    fake.GetList = function()
        fake.lists = fake.lists + 1
        return { unpack(entities) }
    end
    fake._Revision = function() return fake.revision end
    return fake
end

---Runs body with a settings store over the given registries; the real store is restored afterwards.
---@param registries table
---@param body fun(settings: PW.SettingsLib)
local function withStore(registries, body)
    local settings = must(PW.Settings)
    local saved = PW._Settings
    PW._Settings = settings._NewStore({ registries = function() return registries --[[@as any]] end,
        log = function() end })
    local ok, err = pcall(body, settings)
    PW._Settings = saved
    if not ok then error(err, 0) end
end

return {
    groupName = "PW perf Deck spikes",
    cases = {
        {
            name = "Registry revision stays while GetList cannot change and moves on every resolution",
            func = function()
                local registry = newRegistry()
                registry.Register({}, "alpha")
                local before = registry._Revision()
                registry.ResolveAll()
                local loaded = registry._Revision()
                expect(loaded ~= before).to.beTrue()
                registry.GetList()
                registry._Disable("alpha", "test")
                registry._Enable("alpha")
                expect(registry._Revision()).to.equal(loaded)
                registry.Register({}, "beta")
                local late = registry._Revision()
                expect(late ~= loaded).to.beTrue()
                expect(#registry.GetList()).to.equal(2)
                registry.Register({ Base = "alpha" }, "alpha")
                expect(registry._Revision() ~= late).to.beTrue()
                registry._Release()
            end
        },
        {
            name = "Registry revision moves when a late registration fails its Base and leaves GetList",
            func = function()
                local registry = newRegistry()
                registry.Register({}, "alpha")
                registry.ResolveAll()
                local loaded = registry._Revision()
                registry.Register({ Base = "missing" }, "alpha")
                expect(registry._Revision() ~= loaded).to.beTrue()
                expect(#registry.GetList()).to.equal(0)
                registry._Release()
            end
        },
        {
            name = "Settings index reads no registry list while both revisions stay the same",
            func = function()
                local modes = countedRegistry({})
                local modules = countedRegistry({
                    { ClassName = "pwt_spike_a", Settings = { x = { type = "int", default = 1 } } } })
                withStore({ modes = modes, modules = modules }, function(settings)
                    local first = settings._CurrentIndex()
                    expect(first["pwt_spike_a.x"] ~= nil).to.beTrue()
                    local reads = modes.lists + modules.lists
                    for _ = 1, 5 do expect(settings._CurrentIndex()).to.equal(first) end
                    expect(modes.lists + modules.lists).to.equal(reads)
                end)
            end
        },
        {
            name = "Settings index is rebuilt when a revision moves or a registry is replaced",
            func = function()
                ---@type table[]
                local entities = { { ClassName = "pwt_spike_a", Settings = { x = { type = "int", default = 1 } } } }
                local modes = countedRegistry({})
                local modules = countedRegistry(entities)
                ---@type table<string, PWT.CountedRegistry>
                local registries = { modes = modes, modules = modules }
                withStore(registries, function(settings)
                    local first = settings._CurrentIndex()
                    entities[2] = { ClassName = "pwt_spike_b", Settings = { y = { type = "int", default = 2 } } }
                    expect(settings._CurrentIndex()).to.equal(first)
                    modules.revision = modules.revision + 1
                    local second = settings._CurrentIndex()
                    expect(second ~= first).to.beTrue()
                    expect(second["pwt_spike_b.y"] ~= nil).to.beTrue()
                    registries.modules = countedRegistry({ entities[1] })
                    local third = settings._CurrentIndex()
                    expect(third["pwt_spike_b.y"]).to.beNil()
                    expect(third["pwt_spike_a.x"] ~= nil).to.beTrue()
                end)
            end
        },
        {
            name = "PW.Setting of a server setting reads no registry list on a repeated lookup",
            func = function()
                local modes = countedRegistry({})
                local modules = countedRegistry({
                    { ClassName = "pwt_spike_a", Settings = { x = { type = "int", default = 7, scope = "server" } } } })
                withStore({ modes = modes, modules = modules }, function()
                    expect(PW.Setting("pwt_spike_a.x")).to.equal(7)
                    local reads = modes.lists + modules.lists
                    for _ = 1, 10 do expect(PW.Setting("pwt_spike_a.x")).to.equal(7) end
                    expect(modes.lists + modules.lists).to.equal(reads)
                end)
            end
        }
    }
}
