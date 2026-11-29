-- Dev-only: run Lua on the listen host's client from the dev bridge ("client pw_dev_lua_cl <code>"), for client
-- experiments such as the frame-spike A/B runs (changes/in-progress/deck-perf-frame-drops.md). Never shipped. The
-- console splits on double quotes and cuts long lines, so the code uses single-quoted strings and the helpers below.

PWDev = PWDev or {}

concommand.Add("pw_dev_lua_cl", function(_, _, _, code)
    local err = RunString(code, "pw_dev_lua_cl", false)
    if err ~= nil then print("[PW] dev lua_cl error: " .. tostring(err)) end
end, nil, "Private War dev: run Lua on this client")

---Prints the values of ConVars ("a,b,c").
---@param names string
function PWDev.CV(names)
    ---@type string[]
    local parts = {}
    for _, name in ipairs(string.Explode(",", names)) do
        local convar = GetConVar(name)
        parts[#parts + 1] = name .. "=" .. (convar ~= nil and convar:GetString() or "nil")
    end
    print("[PW] clcvars " .. table.concat(parts, " "))
end

---A/B experiment: other players' active weapons are not drawn while on.
---@param on boolean
function PWDev.HideOthers(on)
    timer.Remove("PWDev.HideOthers")
    local function apply(hidden)
        for _, ply in ipairs(player.GetAll()) do
            local wep = ply:GetActiveWeapon()
            if ply ~= LocalPlayer() and IsValid(wep) then wep:SetNoDraw(hidden) end
        end
    end
    if on then
        timer.Create("PWDev.HideOthers", 0.2, 0, function() apply(true) end)
    else
        apply(false)
    end
end
