-- Exercise the actual client element with owner-only equipment readers and a controlled simulation clock.
---@class PW16HudEquipmentDraw
---@field text string
---@field y number
---@field tint string

---@class PW16HudEquipmentFixture
---@field [string] any
---@field pos table<integer, table<integer, string|integer>>
---@field paint fun(): PW16HudEquipmentDraw[]
---@field draws PW16HudEquipmentDraw[]

---@return PW16HudEquipmentFixture
local function fixture()
    local source = assert(CompileFile("privatewar/hud/equipment.lua"))
    ---@type PW16HudEquipmentFixture
    local f
    f = {
        rows = {}, pos = { { "lethal", 1 }, { "tactical", 1 } },
        keys = { pw_key_lethal = "g", pw_key_tactical = "4" }, draws = {}, element = {},
        now = 10, visible = true, spectator = false, gamepad = false, active = "", lookups = 0,
        paint = function()
            f.draws = {}
            f.element.Draw(f.element)
            return f.draws
        end
    }
    local ply = {
        Alive = function() return f.visible end,
        GetObserverMode = function() return f.spectator and OBS_MODE_CHASE or OBS_MODE_NONE end,
        GetActiveWeapon = function() return f.weapon end
    }
    f.weapon = { GetClass = function() return f.active end }
    local function row(owner, slot, index)
        assert(owner == ply, "equipment HUD must read the local owner")
        return (f.rows[slot] or {})[index or 1] or {}
    end
    local base = assert(PW.HUD)
    local env = setmetatable({
        CLIENT = true, HUDELEMENT = f.element, LocalPlayer = function() return ply end,
        IsValid = function(value) return value == ply or value == f.weapon end,
        CurTime = function() return f.now end,
        GetConVar = function(name) return { GetString = function() return f.keys[name] or "" end } end,
        PW = {
            HUD = setmetatable({
                X = function(value) return value end, Y = function(value) return value end,
                Font = function() return "fixture" end, S = function(value) return value end,
                PlayerVisible = function() return f.visible and not f.spectator end
            }, { __index = base }),
            UI = {
                Style = { text = Color(255, 255, 255), text_muted = Color(150, 150, 150) },
                Gamepad = { HudGlyph = function(action)
                    if f.gamepad then return action == "lethal" and "D-DOWN" or "D-LEFT" end
                end },
                FontName = function() return "fixture" end
            },
            Equipment = {
                Slots = { "lethal", "tactical" }, Keys = assert(PW.Equipment).Keys,
                Position = function(owner, position)
                    assert(owner == ply)
                    local address = f.pos[position --[[@as integer]]]
                    if address ~= nil then return address[1], address[2] end
                end,
                Item = function(owner, slot, index) return row(owner, slot, index).id end,
                Count = function(owner, slot, index) return row(owner, slot, index).count or 0 end,
                Capacity = function(owner, slot, index) return row(owner, slot, index).cap or 0 end,
                Deadline = function(owner, slot, index) return row(owner, slot, index).deadline end
            },
            Registries = { equipment = { Get = function(id)
                f.lookups = f.lookups + 1
                return { Name = id, Weapon = id == "flash" and "weapon_pw_flash" or nil }
            end } }
        },
        draw = { SimpleText = function(text, _, _, y, tint)
            local ink = tint --[[@as Color]]
            table.insert(f.draws, {
                text = text --[[@as string]], y = y --[[@as number]],
                tint = string.format("%d/%d/%d/%d", ink.r, ink.g, ink.b, ink.a)
            })
            return 100, 16
        end }
    }, { __index = _G })
    setfenv(source, env)()
    return f
end

-- Locate a row without imposing the order in which its controls are painted.
---@param draws PW16HudEquipmentDraw[]
---@param hint string
---@return PW16HudEquipmentDraw?
local function byHint(draws, hint)
    for _, entry in ipairs(draws) do
        if string.find(entry.text, "[" .. hint .. "]", 1, true) then return entry end
    end
end

return {
    groupName = "PW 1.6 equipment HUD",
    cases = {
        {
            name = "Equipment HUD follows both physical binds in Classic and both dual layouts",
            func = function()
                local f = fixture()
                f.rows.lethal = { { id = "frag", count = 1 }, { id = "rock", count = 2 } }
                f.rows.tactical = { { id = "flash", count = 0 }, { id = "heal", count = 3 } }
                local classic = f.paint()
                expect(assert(byHint(classic, "G")).text).to.equal("[G] FRAG x1")
                local lowY = assert(byHint(classic, "4")).y
                local highY = assert(byHint(classic, "G")).y
                expect(highY < lowY).to.beTrue()
                f.pos[2] = { "lethal", 2 }
                expect(assert(byHint(f.paint(), "4")).text).to.equal("[4] ROCK x2")
                f.pos = { { "tactical", 1 }, { "tactical", 2 } }
                f.gamepad = true
                local dual = f.paint()
                expect(assert(byHint(dual, "D-DOWN")).text).to.equal("[D-DOWN] FLASH x0")
                expect(assert(byHint(dual, "D-LEFT")).text).to.equal("[D-LEFT] HEAL x3")
                expect(assert(byHint(dual, "D-DOWN")).y).to.equal(highY)
                expect(assert(byHint(dual, "D-LEFT")).y).to.equal(lowY)
                f.gamepad, f.keys.pw_key_lethal, f.keys.pw_key_tactical = false, "x", "c"
                local rebound = f.paint()
                expect(assert(byHint(rebound, "X")).text).to.equal("[X] FLASH x0")
                expect(assert(byHint(rebound, "C")).text).to.equal("[C] HEAL x3")
                f.rows.tactical[1] = nil
                local sparse = f.paint()
                expect(byHint(sparse, "X")).to.beNil()
                expect(assert(byHint(sparse, "C")).y).to.equal(lowY)
                f.rows.tactical[1], f.rows.tactical[2] = f.rows.tactical[2], nil
                expect(assert(byHint(f.paint(), "X")).y).to.equal(highY)
                expect(byHint(f.draws, "C")).to.beNil()
            end
        },
        {
            name = "Equipment HUD marks the exact selected item and caches unchanged rows",
            func = function()
                local f = fixture()
                f.pos = { { "tactical", 1 }, { "tactical", 2 } }
                f.rows.tactical = { { id = "heal", count = 2 }, { id = "flash", count = 1 } }
                local initial = f.paint()
                local unselected = assert(byHint(initial, "4"))
                local reads = f.lookups
                expect(reads > 0).to.beTrue()
                f.paint()
                expect(f.lookups).to.equal(reads)
                f.active = "weapon_pw_flash"
                local selected = f.paint()
                local flash = assert(byHint(selected, "4"))
                expect(flash.text ~= unselected.text or flash.tint ~= unselected.tint).to.beTrue()
                expect(assert(byHint(selected, "G"))).to.deepEqual(assert(byHint(initial, "G")))
            end
        },
        {
            name = "Equipment HUD counts down independent Restock deadlines and hides stale timers",
            func = function()
                local f = fixture()
                f.pos = { { "tactical", 1 }, { "tactical", 2 } }
                local first = { id = "flash", count = 0, cap = 1, deadline = 40 }
                local second = { id = "heal", count = 1, cap = 3, deadline = 45 }
                f.rows.tactical = { first, second }
                local initial = f.paint()
                expect(string.find(assert(byHint(initial, "G")).text, "30", 1, true) ~= nil).to.beTrue()
                expect(string.find(assert(byHint(initial, "4")).text, "35", 1, true) ~= nil).to.beTrue()
                local reads = f.lookups
                f.now = 10.1
                expect(f.paint()).to.deepEqual(initial)
                expect(f.lookups).to.equal(reads)
                f.now = 11
                expect(string.find(assert(byHint(f.paint(), "G")).text, "29", 1, true) ~= nil).to.beTrue()
                f.now, first.count = 40, 1
                local grant = f.paint()
                expect(assert(byHint(grant, "G")).text).to.equal("[G] FLASH x1")
                expect(string.find(assert(byHint(grant, "4")).text, "5", 1, true) ~= nil).to.beTrue()
                second.deadline = nil
                expect(assert(byHint(f.paint(), "4")).text).to.equal("[4] HEAL x1")
                second.deadline, f.spectator = 45, true
                expect(#f.paint()).to.equal(0)
                f.spectator, f.visible = false, false
                expect(#f.paint()).to.equal(0)
            end
        }
    }
}
