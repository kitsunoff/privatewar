-- Run the client draw paths at 1280x720 without requiring a client renderer.
---@param expect fun(subject: any): GLuaTest_Expect
local function fixture(expect)
    local element = {} --[[@as table<string, function>]]
    ---@type string[], string[]
    local backed, plain = {}, {}
    local player = { GetActiveWeapon = function() return NULL end }
    local base = assert(PW.HUD)
    ---@type table<string, any>
    local mock = {
        HUD = setmetatable({
            X = function(x) return x * 2 / 3 end, Y = function(y) return y * 2 / 3 end,
            S = function(s) return s * 2 / 3 end, Font = function() return "fixture" end,
            PlayerVisible = function() return true end
        }, { __index = base })
    }
    local env = setmetatable({
        HUDELEMENT = element, LocalPlayer = function() return player end,
        IsValid = function(value) return value == player end, FrameNumber = function() return 1 end,
        FrameTime = function() return 0 end, CurTime = function() return 10 end,
        GetConVar = function() return nil end,
        PW = mock,
        draw = {
            SimpleText = function(text) plain[#plain + 1] = text --[[@as string]] return 100, 12 end,
            WordBox = function(_, x, y, text, _, shade, _, xAlign, yAlign)
                expect(shade.r < 32 and shade.g < 32 and shade.b < 32 and shade.a >= 200).to.beTrue()
                expect(x >= 1253 and x <= 1254).to.beTrue()
                expect(y > 0 and y <= 600).to.beTrue()
                expect(xAlign).to.equal(TEXT_ALIGN_RIGHT)
                expect(yAlign).to.equal(TEXT_ALIGN_BOTTOM)
                backed[#backed + 1] = text --[[@as string]]
                return 100, 12
            end
        }
    }, { __index = _G })
    return env, mock, element, backed, plain
end

return {
    groupName = "PW 1.6 HUD contrast",
    cases = {
        {
            name = "Equipment paints a dark backdrop for each occupied bind, including spent equipment",
            func = function()
                local env, mock, element, backed, plain = fixture(expect)
                mock.Equipment = {
                    Keys = assert(PW.Equipment).Keys,
                    Item = function(_, slot) return slot end,
                    Count = function(_, slot) return slot == "lethal" and 1 or 0 end
                }
                setfenv(assert(CompileFile("privatewar/hud/equipment.lua")), env)()
                element:Draw()
                expect(backed).to.deepEqual({ "[G] LETHAL x1", "[4] TACTICAL x0" })
                expect(#plain).to.equal(0)
            end
        },
        {
            name = "Specialist backs its title and tiers but leaves the independent radar notice unbacked",
            func = function()
                local env, mock, element, backed, plain = fixture(expect)
                mock.Streaks = {
                    Specialist = function() return { generation = 1, earn = "kills", progress = 3, tiers = {
                        { id = "alfa", cost = 3, state = "active" }, { id = "beta", cost = 6, state = "locked" }
                    } } end,
                    Jammed = function() return true end, Blips = function() return {} end
                }
                setfenv(assert(CompileFile("privatewar/hud/streaks.lua")), env)()
                element:Draw()
                expect(#backed).to.equal(5)
                expect(backed[1]).to.equal("ALFA")
                expect(backed[3]).to.equal("BETA")
                expect(backed[5]).to.equal("SPECIALIST  3 / 6 KILLS")
                expect(plain).to.deepEqual({ "RADAR JAMMED" })
            end
        }
    }
}
