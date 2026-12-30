-- Exercise the actual streak HUD with owner snapshots, parked Classic data and independent radar state.
---@class PW16HudSpecialistFixture
---@field [string] any
---@field paint fun(): string

---@return PW16HudSpecialistFixture
local function fixture()
    local source = assert(CompileFile("privatewar/hud/streaks.lua"))
    local streaks = assert(PW.Streaks)
    local base = assert(PW.HUD)
    ---@type PW16HudSpecialistFixture
    local f
    f = {
        view = nil, draws = {}, element = {}, alive = true, spectator = false, jammed = false, blips = {},
        classicReads = 0, perkLookups = 0, hintMode = "keyboard",
        paint = function()
            f.draws = {}
            f.element.Draw(f.element)
            return table.concat(f.draws, " | ")
        end
    }
    local held = { "uav", "airstrike" }
    local set = { { id = "uav", cost = 3 }, { id = "airstrike", cost = 5 } }
    local ply = {
        Alive = function() return f.alive end,
        GetObserverMode = function() return f.spectator and OBS_MODE_CHASE or OBS_MODE_NONE end,
        GetNW2Int = function() f.classicReads = f.classicReads + 1 return 3 end,
        GetNW2String = function(_, key)
            f.classicReads = f.classicReads + 1
            return key == streaks.InventoryKey and "uav,airstrike" or "uav:3,airstrike:5"
        end
    }
    local env = setmetatable({
        CLIENT = true, HUDELEMENT = f.element, LocalPlayer = function() return ply end,
        IsValid = function(value) return value == ply or value == f.element end,
        FrameTime = function() return 0.016 end, FrameNumber = function() return 1 end,
        GetConVar = function(name)
            return { GetString = function() return name == streaks.Keys.use.convar and "5" or "6" end }
        end,
        PW = {
            HUD = setmetatable({
                X = function(x) return x end, Y = function(y) return y end, S = function(s) return s end,
                Font = function() return "fixture" end,
                PlayerVisible = function() return f.alive and not f.spectator end
            }, { __index = base }),
            Streaks = {
                Keys = streaks.Keys, InventoryKey = streaks.InventoryKey, SetKey = streaks.SetKey,
                ProgressKey = streaks.ProgressKey, Selected = 1,
                Progress = function() return 3 end, Set = function() return set end,
                Inventory = function() return held end, Blips = function() return f.blips end,
                Jammed = function() return f.jammed end,
                Specialist = function(owner)
                    assert(owner == ply, "Specialist view belongs only to the local player")
                    return f.view
                end
            },
            Registries = {
                perks = { Get = function(id) f.perkLookups = f.perkLookups + 1 return { Name = id } end },
                streaks = { Get = function(id) return { Name = id } end }
            },
            UI = { Gamepad = { HudGlyph = function(action)
                if f.hintMode == "gamepad" then return action == "streak" and "D-UP" or "D-RIGHT" end
            end } }
        },
        draw = { SimpleText = function(text)
            table.insert(f.draws, string.upper(text))
            return 100, 16
        end },
        surface = { SetDrawColor = function() end, DrawRect = function() end, DrawOutlinedRect = function() end }
    }, { __index = _G })
    setfenv(source, env)()
    return f
end

---@param text string
---@param token string
---@return boolean
local function has(text, token)
    return string.find(text, token, 1, true) ~= nil
end

return {
    groupName = "PW 1.6 Specialist HUD",
    cases = {
        {
            name = "Specialist replaces parked Classic rewards but keeps both radar notices and restores Classic",
            func = function()
                local f = fixture()
                f.blips = { {} }
                local classic = f.paint()
                expect(has(classic, "[5]")).to.beTrue()
                expect(has(classic, "[6]")).to.beTrue()
                expect(has(classic, "UAV ONLINE")).to.beTrue()
                local classicReads = f.classicReads
                f.view = { generation = 1, earn = "kills", progress = 2, tiers = {
                    { id = "ALFA", cost = 3, state = "locked" },
                    { id = "BETA", cost = 6, state = "locked" }, { cost = 9, state = "empty" }
                } }
                local specialist = f.paint()
                expect(has(specialist, "ALFA")).to.beTrue()
                expect(has(specialist, "AIR")).to.beFalse()
                expect(has(specialist, "[5]")).to.beFalse()
                expect(has(specialist, "[6]")).to.beFalse()
                expect(has(specialist, "UAV ONLINE")).to.beTrue()
                f.hintMode, f.jammed = "gamepad", true
                specialist = f.paint()
                expect(has(specialist, "D-UP")).to.beFalse()
                expect(has(specialist, "D-RIGHT")).to.beFalse()
                expect(has(specialist, "RADAR JAMMED")).to.beTrue()
                expect(has(specialist, "UAV ONLINE")).to.beFalse()
                expect(f.classicReads).to.equal(classicReads)
                f.view = nil
                local restored = f.paint()
                expect(has(restored, "[D-UP]")).to.beTrue()
                expect(has(restored, "[D-RIGHT]")).to.beTrue()
                expect(has(restored, "ALFA")).to.beFalse()
                expect(has(restored, "RADAR JAMMED")).to.beTrue()
            end
        },
        {
            name = "Specialist caches ordered tiers with earn units, current progress and next target",
            func = function()
                local f = fixture()
                f.view = { generation = 1, earn = "kills", progress = 4, tiers = {
                    { id = "ALFA", cost = 3, state = "active" }, { id = "BETA", cost = 6, state = "locked" },
                    { id = "GAMA", cost = 9, state = "locked" }
                } }
                local kills = f.paint()
                expect(has(kills, "KILL")).to.beTrue()
                expect(has(kills, "4")).to.beTrue()
                expect(has(kills, "6")).to.beTrue()
                local first = assert(string.find(kills, "ALFA", 1, true))
                local second = assert(string.find(kills, "BETA", 1, true))
                local third = assert(string.find(kills, "GAMA", 1, true))
                expect(first < second and second < third).to.beTrue()
                local reads = f.perkLookups
                expect(reads > 0).to.beTrue()
                expect(f.paint()).to.equal(kills)
                expect(f.perkLookups).to.equal(reads)
                f.view = { generation = 2, earn = "score", progress = 650, tiers = {
                    { id = "ALFA", cost = 300, state = "active" }, { id = "BETA", cost = 600, state = "withheld" },
                    { id = "GAMA", cost = 900, state = "locked" }
                } }
                local score = f.paint()
                expect(has(score, "SCORE") or has(score, "POINT")).to.beTrue()
                expect(has(score, "650")).to.beTrue()
                expect(has(score, "900")).to.beTrue()
                expect(has(score, "WITHHELD")).to.beTrue()
                f.alive = false
                expect(has(f.paint(), "ALFA")).to.beFalse()
                f.alive, f.spectator = true, true
                expect(has(f.paint(), "ALFA")).to.beFalse()
            end
        }
    }
}
