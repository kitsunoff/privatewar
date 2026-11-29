local defaults = {
    use_time = { "float", 0.4, 0, 2, "Stim injection time (s)" },
    heal_amount = { "int", 60, 10, 200, "Heal stim health" },
    heal_time = { "float", 1.5, 0, 5, "Heal stim duration (s)" },
    speed_mult = { "float", 1.2, 1, 2, "Speed stim multiplier" },
    speed_time = { "float", 6, 1, 30, "Speed stim duration (s)" },
    armor_amount = { "int", 50, 10, 150, "Armor stim armor" },
    armor_time = { "float", 1, 0, 5, "Armor stim duration (s)" },
    armor_max = { "int", 150, 50, 255, "Armor stim cap" }
}

---@return table<string, any>
local function lib()
    return assert(rawget(PW, "Stims"), "Stims module is not implemented")
end

-- The stims ship in the optional privatewar-stims addon; its suites skip when that addon is not mounted.
local absentLogged = false

---@return boolean
local function absent()
    if file.Exists("privatewar/modules/stims/shared.lua", "LUA") then return false end
    if not absentLogged then
        absentLogged = true
        print("[PW] pure stim rule cases SKIPPED: the optional privatewar-stims addon is not mounted")
    end
    return true
end

-- Lua paths (under lua/privatewar/) that belong to the privatewar-stims addon, not to the core gamemode addon.
local addonFiles = {
    "equipment/stim_heal.lua", "equipment/stim_speed.lua", "equipment/stim_armor.lua",
    "modules/stims/shared.lua", "modules/stims/init.lua", "modules/stims/cl_init.lua",
    "hud/stims.lua", "bot_behaviors/use_stim.lua", "types/stims.lua"
}

return {
    groupName = "PW pure stim rules",
    cases = {
        {
            name = "Ticks: 60 over 1.5 s at 0.25 s gives six ticks of 10",
            skip = absent,
            func = function()
                expect(lib()._Ticks(60, 1.5, 0.25)).to.deepEqual({ 10, 10, 10, 10, 10, 10 })
            end
        },
        {
            name = "Ticks: remainder is spread so the sum equals the amount",
            skip = absent,
            func = function()
                local ticks = lib()._Ticks(50, 1, 0.25) --[[@as number[] ]]
                expect(#ticks).to.equal(4)
                local total = 0
                for _, value in ipairs(ticks) do
                    expect(value == 12 or value == 13).to.beTrue()
                    total = total + value
                end
                expect(total).to.equal(50)
                expect(#lib()._Ticks(50, 0.51, 0.25)).to.equal(3)
            end
        },
        {
            name = "Ticks: zero duration gives one immediate tick",
            skip = absent,
            func = function()
                expect(lib()._Ticks(60, 0, 0.25)).to.deepEqual({ 60 })
            end
        },
        {
            name = "Step: clamps to the cap",
            skip = absent,
            func = function()
                expect(lib()._Step(395, 10, 400)).to.equal(400)
                expect(lib()._Step(80, 10, 100)).to.equal(90)
            end
        },
        {
            name = "Step: never lowers a value above the cap",
            skip = absent,
            func = function()
                expect(lib()._Step(175, 10, 150)).to.equal(175)
            end
        },
        {
            name = "Param: item field wins, nil falls back to the setting, Base-inherited field is used",
            skip = absent,
            func = function()
                stub(PW, "Setting").with(function(id)
                    assert(id == "stims.heal_amount")
                    return 62
                end)
                local registry = PW.Registry.New("test_stim_rules", { log = function() end })
                registry.Register({ Amount = 30 }, "base")
                registry.Register({ Base = "base" }, "derived")
                registry.Register({ Base = "base", Amount = 0 }, "override")
                registry.ResolveAll()
                expect(lib().Param({}, "Amount", "stims.heal_amount")).to.equal(62)
                expect(lib().Param(registry.Get("derived"), "Amount", "stims.heal_amount")).to.equal(30)
                expect(lib().Param(registry.Get("override"), "Amount", "stims.heal_amount")).to.equal(0)
            end
        },
        {
            name = "EffectLines: speed seconds rounded up to one decimal, then healing, then armor",
            skip = absent,
            func = function()
                local marks = { speed = 5.01, heal = 2, armor = 2.5 }
                expect(lib()._EffectLines(0.9, marks)).to.deepEqual({ "SPEED 4.2", "HEALING", "ARMOR" })
                expect(lib()._EffectLines(2, marks)).to.deepEqual({ "SPEED 3.1", "ARMOR" })
                expect(lib()._EffectLines(5.01, marks)).to.deepEqual({})
            end
        },
        {
            name = "Settings: defaults and bounds match the record",
            skip = absent,
            func = function()
                local module = assert(PW.Modules.Get("stims"), "stims settings module is not registered")
                local schema = PW.Settings._Schema(module, "modules", function(message) error(message) end)
                local checked = 0
                for id, expected in pairs(defaults) do
                    local def = assert(schema[id], id)
                    expect(def.scope).to.equal("match")
                    expect({ def.type, def.default, def.min, def.max, def.label }).to.deepEqual(expected)
                    checked = checked + 1
                end
                expect(table.Count(schema)).to.equal(checked)
            end
        },
        {
            name = "Mark writes each owner deadline only when it changes",
            skip = absent,
            func = function()
                ---@type table[]
                local writes = {}
                ---@type table<string, number>
                local marks = {}
                local owner = {
                    IsValid = function() return true end,
                    GetNW2Float = function(_, key, default) return marks[key] or default end,
                    SetNW2Float = function(_, key, deadline)
                        ---@cast key string
                        ---@cast deadline number
                        writes[#writes + 1], marks[key] = { key, deadline }, deadline
                    end
                }
                for _, key in ipairs({ "heal", "armor", "speed" }) do
                    lib().Mark(owner, key, 0)
                    lib().Mark(owner, key, 5)
                    lib().Mark(owner, key, 5)
                    lib().Mark(owner, key, 0)
                    lib().Mark(owner, key, 0)
                end
                expect(writes).to.deepEqual({
                    { "pw_stim_heal_until", 5 }, { "pw_stim_heal_until", 0 },
                    { "pw_stim_armor_until", 5 }, { "pw_stim_armor_until", 0 },
                    { "pw_stim_speed_until", 5 }, { "pw_stim_speed_until", 0 }
                })
            end
        },
        {
            name = "Stim client notifies once for a valid item index and ignores malformed or unknown data",
            skip = absent,
            func = function()
                local source = assert(CompileFile("privatewar/modules/stims/cl_init.lua"), "stim receiver is missing")
                ---@type string[][]
                local emitted = {}
                ---@type function?
                local receiver
                local value, reads = 2, 0
                local context = setmetatable({
                    MODULE = { IsValid = function() return true end },
                    PW = { Stims = lib(), Notify = function(name, id)
                        ---@cast name string
                        ---@cast id string
                        emitted[#emitted + 1] = { name, id }
                    end },
                    net = {
                        Receive = function(name, fn)
                            assert(name == "pw_stim_used")
                            receiver = fn
                        end,
                        ReadUInt = function(bits)
                            assert(bits == 8)
                            reads = reads + 1
                            return value
                        end
                    }
                }, { __index = _G })
                setfenv(source, context)()
                local receive = assert(receiver)
                receive(0)
                expect(reads).to.equal(0)
                receive(8)
                value = 255
                receive(8)
                expect(emitted).to.deepEqual({ { "PW_StimInjected", "stim_speed" } })
            end
        },
        {
            name = "Stims addon: items, module, HUD element and bot behaviour register from privatewar-stims, not core",
            skip = absent,
            func = function()
                ---@type string[]
                local missing = {}
                ---@type string[]
                local inCore = {}
                for _, path in ipairs(addonFiles) do
                    if not file.Exists("privatewar/" .. path, "LUA") then missing[#missing + 1] = path end
                    -- The core addon folder as deployed for development (addons/privatewar/).
                    if file.Exists("addons/privatewar/lua/privatewar/" .. path, "GAME") then
                        inCore[#inCore + 1] = path
                    end
                end
                expect(missing).to.deepEqual({})
                expect(inCore).to.deepEqual({})
                local registries = assert(PW.Registries)
                for _, id in ipairs({ "stim_heal", "stim_speed", "stim_armor" }) do
                    expect(registries.equipment.Get(id)).to.exist()
                end
                expect(PW.Modules.Get("stims")).to.exist()
                expect(registries.hud.Get("stims")).to.exist()
                expect(registries.bot_behaviors.Get("use_stim")).to.exist()
                expect(rawget(lib(), "_StimWanted")).to.exist()
                expect(rawget(assert(PW.BotTactics), "_StimWanted")).to.beNil()
            end
        }
    }
}
