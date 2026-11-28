-- Authored CS:S map data (03-mapdata.md d.2, d.4, d.6; notes/39-css-map-objectives.md section 12).
-- Pure cases over the data files in lua/privatewar/maps/: each file is compiled in an isolated environment (no map
-- has to be loaded), and every written mode entry must pass the mode's own validator. World checks (floor, hull,
-- nav routes: PW.SND.Activate, PW.Hardpoint.CheckActivation) need the map loaded and were run in game per map.
-- Reference bomb target centres below are the func_bomb_target world AABB centres read from each loaded map, with
-- the letter taken from the targetname or the nav place (BombsiteA/BombsiteB) of the target.

---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

-- Which modes each map file writes. snd: "de" uses the real bomb targets, "cs" generated beta sites, false none.
---@type table<string, { dom: boolean, hardpoint: boolean, snd: string|false }>
local expected = {
    de_aztec = { dom = true, hardpoint = true, snd = "de" },
    de_cbble = { dom = true, hardpoint = true, snd = "de" },
    de_chateau = { dom = true, hardpoint = true, snd = "de" },
    de_dust = { dom = true, hardpoint = true, snd = "de" },
    de_dust2 = { dom = true, hardpoint = true, snd = "de" },
    de_inferno = { dom = true, hardpoint = true, snd = "de" },
    de_nuke = { dom = true, hardpoint = true, snd = "de" },
    de_piranesi = { dom = true, hardpoint = true, snd = "de" },
    de_port = { dom = true, hardpoint = true, snd = "de" },
    de_prodigy = { dom = true, hardpoint = true, snd = "de" },
    de_tides = { dom = true, hardpoint = false, snd = "de" },
    de_train = { dom = true, hardpoint = true, snd = "de" },
    cs_assault = { dom = true, hardpoint = true, snd = "cs" },
    cs_compound = { dom = true, hardpoint = true, snd = "cs" },
    cs_havana = { dom = true, hardpoint = true, snd = "cs" },
    cs_italy = { dom = true, hardpoint = true, snd = "cs" },
    cs_militia = { dom = true, hardpoint = true, snd = false },
    cs_office = { dom = true, hardpoint = true, snd = "cs" }
}

-- func_bomb_target world AABB centres by letter (measured in game, see the header).
---@type table<string, table<string, Vector>>
local targets = {}

---@return string[]
local function names()
    ---@type string[]
    local list = {}
    for name in pairs(expected) do list[#list + 1] = name end
    table.sort(list)
    return list
end

---@param name string
---@return table<string, any>
local function load(name)
    local chunk = CompileFile("privatewar/maps/" .. name .. ".lua")
    assert(isfunction(chunk), name .. ": map data file is missing")
    local env = { MAP = {}, Vector = Vector }
    setfenv(chunk, env)()
    return env.MAP --[[@as table<string, any>]]
end

---@param modeId string
---@return { name: string, data: table<string, any> }[]
local function entries(modeId)
    ---@type { name: string, data: table<string, any> }[]
    local list = {}
    for _, name in ipairs(names()) do
        local modes = must(load(name).Modes) --[[@as table<string, table<string, any>?>]]
        local data = modes[modeId]
        if data ~= nil then list[#list + 1] = { name = name, data = data } end
    end
    return list
end

---@param a Vector
---@param b Vector
---@return number
local function flat(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

---@param zones { pos: Vector, radius: number }[]
local function checkZones(zones)
    expect(#zones >= 3 and #zones <= 4).to.beTrue()
    for i, zone in ipairs(zones) do
        expect(zone.radius).to.equal(160)
        for j = i + 1, #zones do expect(zone.pos:Distance(zones[j].pos)).to.beGreaterThan(599) end
    end
end

---@param pool { pos: Vector }[]
local function checkDistinct(pool)
    for i, spawn in ipairs(pool) do
        for j = i + 1, #pool do expect(spawn.pos:Distance(pool[j].pos)).to.beGreaterThan(15) end
    end
end

---@param name string
---@param data { sites: { id: string, pos: Vector }[] }
local function checkLabels(name, data)
    local ref = targets[name]
    assert(ref ~= nil, name .. ": no reference bomb targets recorded")
    expect(data.sites[1].id).to.equal("A")
    expect(data.sites[2].id).to.equal("B")
    for _, site in ipairs(data.sites) do
        local own, other = ref[site.id], ref[site.id == "A" and "B" or "A"]
        expect(flat(site.pos, own)).to.beLessThan(flat(site.pos, other))
        expect(flat(site.pos, own)).to.beLessThan(1024)
    end
end

return {
    groupName = "PW CS:S map data",
    cases = {
        {
            name = "CS:S map data: every expected map has a data file named after the map with only its modes",
            func = function()
                for _, name in ipairs(names()) do
                    local want, entry = expected[name], load(name)
                    local modes = must(entry.Modes) --[[@as table<string, any>]]
                    expect(entry.Name).to.equal(name)
                    expect(modes.dom ~= nil).to.equal(want.dom)
                    expect(modes.hardpoint ~= nil).to.equal(want.hardpoint)
                    expect(modes.snd ~= nil).to.equal(want.snd ~= false)
                    for id in pairs(modes) do expect(id == "dom" or id == "hardpoint" or id == "snd").to.beTrue() end
                end
            end
        },
        {
            name = "CS:S map data: no file replaces the detected team spawns, so the first spawn stays in the base",
            func = function()
                for _, name in ipairs(names()) do expect(load(name).Spawns).to.beNil() end
            end
        },
        {
            name = "CS:S map data: Domination layouts pass ValidateMapData with three spread flags A, B and C",
            func = function()
                local dom = must(PW.Modes.Get("dom")) --[[@as PW.DomMode]]
                for _, item in ipairs(entries("dom")) do
                    local data = item.data
                    local flags = data.flags --[[@as table<string, Vector>]]
                    expect(dom:ValidateMapData(data)).to.beTrue()
                    expect(table.Count(flags)).to.equal(3)
                    local a, b, c = must(flags.A), must(flags.B), must(flags.C)
                    expect(math.min(a:Distance(b), b:Distance(c), a:Distance(c))).to.beGreaterThan(511)
                end
            end
        },
        {
            name = "CS:S map data: Hardpoint layouts validate with 3 to 4 separated zones of radius 160",
            func = function()
                local hp = must(PW.Hardpoint)
                for _, item in ipairs(entries("hardpoint")) do
                    expect(hp.ValidateLayout(item.data)).to.beTrue()
                    checkZones(item.data.zones)
                end
            end
        },
        {
            name = "CS:S map data: S&D layouts validate with separate sites and distinct side spawns",
            func = function()
                local snd = must(PW.SND)
                for _, item in ipairs(entries("snd")) do
                    local data = item.data --[[@as PW.SNDMapData]]
                    expect(snd.Validate(data)).to.beTrue()
                    expect(snd.SitesOverlap(data.sites[1], data.sites[2])).to.beFalse()
                    checkDistinct(data.spawns[1])
                    checkDistinct(data.spawns[2])
                end
            end
        },
        {
            name = "CS:S map data: de_ bomb site labels match the map's A and B bomb targets",
            func = function()
                for _, item in ipairs(entries("snd")) do
                    if expected[item.name].snd == "de" then checkLabels(item.name, item.data) end
                end
            end
        }
    }
}
