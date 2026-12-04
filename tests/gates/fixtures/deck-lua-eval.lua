-- LuaJIT stand-ins for the existing dev bridge's engine boundaries. Never connects to GMod.
local root = assert(os.getenv("MOCK_ROOT"))
local data = assert(os.getenv("MOCK_GAME")) .. "/data/"
local poll
local later = {}
local clientCommands = {}
local originalPrint = print
SERVER, CLIENT = true, false

file = {}
function file.Read(path)
    local handle = io.open(data .. path, "rb")
    if not handle then return nil end
    local result = handle:read("*a")
    handle:close()
    return result
end
function file.Write(path, bytes)
    local handle = assert(io.open(data .. path, "wb"))
    assert(handle:write(bytes))
    assert(handle:close())
end
function file.Delete(path) os.remove(data .. path) end
function file.Rename(a, b) return os.rename(data .. a, data .. b) == true end
function file.CreateDir() end

function CreateConVar()
    return { GetBool = function() return true end, GetString = function() return "1" end }
end
string.Trim = function(s) return s:match("^%s*(.-)%s*$") end
timer = {
    Create = function(_, _, _, callback) poll = callback end,
    Simple = function(_, callback) later[#later + 1] = callback end,
}
-- CompileString returns the compiler error as its *first* result in GMod.
function CompileString(code, name)
    local fn, err = loadstring(code, "@" .. name)
    return fn or err
end
function RunString(code, name)
    local fn, err = loadstring(code, "@" .. name)
    if not fn then return err end
    local ok, runtimeError = pcall(fn)
    if not ok then error(runtimeError) end
    return nil
end

local guest = {
    IsListenServerHost = function() return false end,
    ConCommand = function() error("sent to a guest") end,
}
local host = {
    IsListenServerHost = function() return true end,
    ConCommand = function(_, command)
        assert(#command <= 160 and not command:find('[;"\r\n]'), "unsafe client console command")
        local name, code = command:match("^(%S+) (.+)$")
        assert(name == "pw_dev_lua_cl")
        SERVER, CLIENT = false, true
        clientCommands[name](nil, nil, nil, code)
        SERVER, CLIENT = true, false
    end,
}
player = { GetHumans = function() return os.getenv("MOCK_HOST") == "off" and { guest } or { guest, host } end }
concommand = { Add = function(name, callback) clientCommands[name] = callback end }
assert(loadfile(root .. "/addons/privatewar-dev/lua/autorun/client/pw_dev_lua_cl.lua"))()
assert(loadfile(root .. "/addons/privatewar-dev/lua/autorun/server/pw_devbridge.lua"))()
poll()
assert(print == originalPrint, "print was not restored after the invocation")
for _, callback in ipairs(later) do callback() end
