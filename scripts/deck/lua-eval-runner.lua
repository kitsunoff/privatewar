-- Staged transiently by lua-eval.sh, with arguments supplied by the generated loader.
---@type string, string, string
local prefix, realm, launch = ...
local read, write, delete, rename = file.Read, file.Write, file.Delete, file.Rename
local sourcePath = prefix .. "_source.txt"
local source = read(sourcePath, "DATA")
if source == nil then return end -- Already consumed, or cancelled before the bridge got to it.

---@type string[]
local stdout = {}
local stdoutSize = 0
local limit, overflow = 65536, false
---@param text string
local function append(text)
    local remaining = limit - stdoutSize
    if #text > remaining then
        overflow = true
        text = string.sub(text, 1, remaining)
    end
    if #text == 0 then return end
    stdout[#stdout + 1] = text
    stdoutSize = stdoutSize + #text
end

---@param diagnostic string?
local function finish(diagnostic)
    if overflow then
        local message = "lua-eval: print output exceeds 65536 bytes (truncated)"
        diagnostic = diagnostic and message .. "\n" .. diagnostic or message
    end
    local body = diagnostic and (diagnostic:sub(1, 8191) .. "\n") or ""
    local tmp, result = prefix .. "_partial.txt", prefix .. "_result.txt"
    write(tmp, (diagnostic and "error" or "ok") .. " " .. stdoutSize .. "\n" .. table.concat(stdout) .. body)
    rename(tmp, result) -- Publish only a complete result for the terminal reader.
end

if realm == "client" and SERVER then
    -- The legacy client prefix targets Entity(1), which is not necessarily the listen host.
    for _, ply in ipairs(player.GetHumans()) do
        if ply:IsListenServerHost() then
            ply:ConCommand("pw_dev_lua_cl " .. launch)
            return
        end
    end
    delete(sourcePath)
    finish("lua-eval: no listen host; wait for the host to enter the map")
    return
end

delete(sourcePath)
local chunk = CompileString(source, "lua-eval.lua", false)
if type(chunk) ~= "function" then
    finish(tostring(chunk or "lua-eval: CompileString returned no chunk"))
    return
end

-- Capture ordinary Lua print, including synchronous helpers, without retaining a global detour.
local originalPrint = print
local stringify = tostring
local traceback = debug.traceback
local active = true
print = function(...)
    if not active then return originalPrint(...) end -- A callback may have saved the temporary print.
    for i = 1, select("#", ...) do
        if i > 1 then append("\t") end
        append(stringify(select(i, ...)))
        if overflow then return end
    end
    append("\n")
end
local ok, failure = xpcall(chunk, function(err) return traceback(stringify(err), 2) end)
active = false
print = originalPrint
if ok then finish(nil) else finish(stringify(failure)) end
