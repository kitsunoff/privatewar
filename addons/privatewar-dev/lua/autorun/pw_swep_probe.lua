-- Dev-only probe: Lua time of weapon methods that the engine calls directly (not hooks, so pw_dev_profile does not
-- see them), per weapon base and method, split by owner (client: the local player or another player; server: a bot
-- or a human). Never shipped. Shared. Changes/in-progress/deck-perf-frame-drops.md.
--   pw_dev_swepprobe start | stop        server (dev bridge line "pw_dev_swepprobe start")
--   pw_dev_swepprobe_cl start | stop     client (dev bridge: "client pw_dev_swepprobe_cl start")
-- Every second the probe wraps the listed methods on each weapon instance that is not wrapped yet; stop restores the
-- instance fields and prints "[PW] swepprobe <base>:<method>:<owner> ms_s=... calls_s=... us_call=... max_ms=...".

local methods = { "DrawWorldModel", "DrawWorldModelTranslucent", "Think", "ViewModelDrawn", "PreDrawViewModel",
    "PostDrawViewModel", "CalcViewModelView", "GetViewModelPosition", "DrawHUD", "FireAnimationEvent",
    "DoDrawCrosshair", "TranslateActivity", "CalcView", "DrawEffects", "RenderScreen", "PrimaryAttack",
    "SecondaryAttack", "Reload", "Deploy", "Holster", "OnRemove", "Equip", "OwnerChanged" }

AddCSLuaFile()

---@type table<string, { time: number, calls: integer, max: number }>?
local stats
---@type { tbl: table, name: string, original: any, had: boolean }[]
local wrapped = {}
---@type table<table, true>
local done = {}
local started = 0

---@param wep Weapon
---@return string
local function baseOf(wep)
    local base = (wep --[[@as table<string, any>]]).Base
    return isstring(base) and base or "engine"
end

---@param key string
---@param fn function
---@return function
local function timed(key, fn)
    return function(...)
        local s = SysTime()
        local a, b, c, d, e, f = fn(...) --[[@as any]]
        local elapsed = SysTime() - s
        local current = stats
        if current ~= nil then
            local entry = current[key]
            if entry == nil then
                entry = { time = 0, calls = 0, max = 0 }
                current[key] = entry
            end
            entry.time = entry.time + elapsed
            entry.calls = entry.calls + 1
            if elapsed > entry.max then entry.max = elapsed end
        end
        return a, b, c, d, e, f
    end
end

---@param wep Weapon
local function wrapWeapon(wep)
    local tbl = wep:GetTable()
    if tbl == nil or done[tbl] then return end
    done[tbl] = true
    local owner = wep:GetOwner()
    ---@type string
    local who
    if CLIENT then
        who = owner == LocalPlayer() and "local" or "other"
    else
        who = (IsValid(owner) and owner:IsPlayer() and (owner --[[@as Player]]):IsBot()) and "bot" or "human"
    end
    for _, name in ipairs(methods) do
        local fn = (wep --[[@as table<string, any>]])[name]
        if isfunction(fn) then
            local had = rawget(tbl, name) ~= nil
            wrapped[#wrapped + 1] = { tbl = tbl, name = name, original = rawget(tbl, name), had = had }
            rawset(tbl, name, timed(baseOf(wep) .. ":" .. name .. ":" .. who, fn))
        end
    end
end

local function scan()
    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) and ent:IsWeapon() then wrapWeapon(ent --[[@as Weapon]]) end
    end
end

local function stop()
    timer.Remove("PWDev.SwepProbe")
    for _, item in ipairs(wrapped) do rawset(item.tbl, item.name, item.had and item.original or nil) end
    wrapped, done = {}, {}
    local current = stats
    stats = nil
    if current == nil then return end
    local duration = math.max(SysTime() - started, 1e-6)
    ---@type string[]
    local keys = {}
    for key in pairs(current) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return current[a].time > current[b].time end)
    for i = 1, math.min(#keys, 25) do
        local e = current[keys[i]]
        print(string.format("[PW] swepprobe %s %s ms_s=%.3f calls_s=%.1f us_call=%.1f max_ms=%.3f",
            SERVER and "server" or "client", keys[i], e.time * 1000 / duration, e.calls / duration,
            e.time * 1e6 / math.max(1, e.calls), e.max * 1000))
    end
end

concommand.Add(SERVER and "pw_dev_swepprobe" or "pw_dev_swepprobe_cl", function(ply, _, args)
    if SERVER and IsValid(ply) and not ply:IsListenServerHost() then return end
    if args[1] == "start" and stats == nil then
        stats, started = {}, SysTime()
        scan()
        timer.Create("PWDev.SwepProbe", 1, 0, scan)
        print("[PW] swepprobe started")
    elseif args[1] == "stop" then
        stop()
    end
end, nil, "Private War dev: time weapon methods in this realm (start | stop)")
