-- Both client hooks must use the same gate: no Specialist command and no swallowed engine bind.
---@return table<string, any>
local function fixture()
    local source = assert(CompileFile("privatewar/modules/ui_kit/cl_gamepad.lua"))
    local pad = assert(assert(PW.UI).Gamepad)
    ---@type table<string, function>
    local hooks = {}
    local f = {
        commands = {}, phase = "LIVE", root = false, board = false, enabled = true, active = false
    } --[[@as table<string, any>]]
    local ply = {}
    local env = setmetatable({
        CLIENT = true, LocalPlayer = function() return ply end,
        IsValid = function(value) return value == ply end,
        IsFirstTimePredicted = function() return true end,
        GetConVar = function()
            return { GetBool = function() return f.enabled end, GetString = function() return "gamepad" end }
        end,
        RunConsoleCommand = function(command) table.insert(f.commands, command) end,
        hook = { Add = function(name, _, fn) hooks[name --[[@as string]]] = fn --[[@as function]] end },
        PW = {
            UI = {
                Gamepad = setmetatable({}, { __index = pad }), RootOpen = function() return f.root end,
                Scoreboard = { IsOpen = function() return f.board end }
            },
            Streaks = { Specialist = function(owner)
                assert(owner == ply)
                if f.active then return { generation = 1, earn = "kills", progress = 0, tiers = {} } end
            end },
            Phase = { GetPhase = function() return f.phase end },
            Modules = { Get = function() return { IsValid = function() return true end } end }
        }
    }, { __index = _G })
    setfenv(source, env)()
    f.press = function(code)
        assert(hooks.PlayerButtonDown)(ply, code)
        return assert(hooks.PlayerBindPress)(ply, "engine_binding", true, code)
    end
    return f
end

return {
    groupName = "PW 1.6 controller pass-through",
    cases = {
        {
            name = "Only Specialist streak buttons pass through; equipment and Classic commands survive",
            func = function()
                local f = fixture()
                expect(f.press(KEY_XBUTTON_UP)).to.equal(true)
                expect(f.press(KEY_XBUTTON_RIGHT)).to.equal(true)
                expect(f.commands).to.deepEqual({ "pw_streak", "pw_streak_next" })
                f.active = true
                expect(f.press(KEY_XBUTTON_UP)).to.beNil()
                expect(f.press(KEY_XBUTTON_RIGHT)).to.beNil()
                expect(f.commands).to.deepEqual({ "pw_streak", "pw_streak_next" })
                expect(f.press(KEY_XBUTTON_DOWN)).to.equal(true)
                expect(f.press(KEY_XBUTTON_LEFT)).to.equal(true)
                f.active = false
                expect(f.press(KEY_XBUTTON_UP)).to.equal(true)
                expect(f.press(KEY_XBUTTON_RIGHT)).to.equal(true)
                expect(f.commands).to.deepEqual({
                    "pw_streak", "pw_streak_next", "pw_lethal", "pw_tactical", "pw_streak", "pw_streak_next"
                })
            end
        },
        {
            name = "Specialist preserves menu and scoreboard navigation, phase and gamepad setting gates",
            func = function()
                local f = fixture()
                f.active = true
                for _, gate in ipairs({ "root", "board", "phase", "enabled" }) do
                    f.root, f.board, f.phase, f.enabled = gate == "root", gate == "board",
                        gate == "phase" and "PREMATCH" or "LIVE", gate ~= "enabled"
                    for _, code in ipairs({ KEY_XBUTTON_UP, KEY_XBUTTON_RIGHT, KEY_XBUTTON_DOWN, KEY_XBUTTON_LEFT }) do
                        expect(f.press(code)).to.beNil()
                    end
                end
                expect(f.commands).to.deepEqual({})
            end
        }
    }
}
