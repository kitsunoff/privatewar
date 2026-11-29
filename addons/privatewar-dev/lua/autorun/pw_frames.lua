-- Dev-only frame-time sampler for spikes (changes/in-progress/deck-perf-frame-drops.md). Never shipped. Shared.
-- Lighter than pw_dev_profile: it wraps nothing, so it does not change what it measures. While running, one Think
-- hook per realm records the interval between frames (SysTime), and for every frame longer than the spike threshold
-- the moment, whether the Lua heap shrank in that frame (a garbage collector step finished), the entities created
-- since the previous frame and, on the client, the local player's weapon. The pure aggregation (Tail, spikes) is in
-- privatewar_dev/profile_stats.lua (tests: lua/tests/privatewar/dev_profile.lua).
-- Commands:
--   pw_dev_frames start [tag] | stop    server (bridge or host); it starts and stops the host's client too
--   pw_dev_frames_cl start [tag] | stop the client alone
-- Report lines: "[PW] frames <tag> <realm> ..." (scripts/deck/logs.sh --once).

AddCSLuaFile()

local stats = include("privatewar_dev/profile_stats.lua") --[[@as PWDev.ProfileStats]]

local hookId = "PWDev.Frames"
local capacity = 200000
local spikeMs = 50
local thresholds = { 33, 50, 100, 200 }
local spikeLimit = 40

---@class PWDev.FramesRun
---@field tag string
---@field started number
---@field last number
---@field lastMem number
---@field series PWDev.ProfileSeries
---@field spikes PWDev.Spikes
---@field created integer entities created since the previous frame
---@field createdTotal integer
---@field kinds table<string, true> what happened since the previous frame
---@field kindFrames table<string, integer> frames in which each kind happened
---@field kindSpikes table<string, integer> spike frames in which each kind happened

---@type PWDev.FramesRun?
local run
---@type function?
local effectOriginal

---@return string
local function heldWeapon()
    if SERVER then return "-" end
    local ply = LocalPlayer()
    if not IsValid(ply) then return "-" end
    local wep = ply:GetActiveWeapon()
    return IsValid(wep) and wep:GetClass() or "-"
end

---@param kind string
local function mark(kind)
    local current = run
    if current ~= nil then current.kinds[kind] = true end
end

---@param counts table<string, integer>
---@param kinds table<string, true>
local function countKinds(counts, kinds)
    for kind in pairs(kinds) do counts[kind] = (counts[kind] or 0) + 1 end
end

---@param kinds table<string, true>
---@return string
local function kindList(kinds)
    ---@type string[]
    local list = {}
    for kind in pairs(kinds) do list[#list + 1] = kind end
    table.sort(list)
    return #list > 0 and table.concat(list, ",") or "-"
end

local function onFrame()
    local current = run
    if current == nil then return end
    local now = SysTime()
    local ms = (now - current.last) * 1000
    current.last = now
    local mem = collectgarbage("count")
    if mem < current.lastMem then current.kinds.gc = true end
    current.lastMem = mem
    current.kinds.any = true
    stats.Add(current.series, ms)
    countKinds(current.kindFrames, current.kinds)
    if ms > spikeMs then
        countKinds(current.kindSpikes, current.kinds)
        stats.AddSpike(current.spikes, { t = now - current.started, ms = ms, created = current.created,
            kinds = kindList(current.kinds), wep = heldWeapon() })
    end
    current.created, current.kinds = 0, {}
end

---@param ent Entity
local function onCreated(ent)
    local current = run
    if current == nil then return end
    current.created = current.created + 1
    current.createdTotal = current.createdTotal + 1
    if not IsValid(ent) then return end
    local class = ent:GetClass()
    if string.find(string.lower(class), "ragdoll", 1, true) ~= nil then
        current.kinds.ragdoll = true
    elseif ent:IsWeapon() then
        current.kinds.weapon = true
    elseif class ~= "class CLuaEffect" then
        current.kinds["ent:" .. class] = true
    end
end

local function wrapEffect()
    if effectOriginal ~= nil then return end
    local original = util.Effect
    effectOriginal = original
    rawset(util, "Effect", function(name, ...)
        mark("fx:" .. tostring(name))
        return original(name, ...)
    end)
end

local function unwrapEffect()
    if effectOriginal ~= nil then rawset(util, "Effect", effectOriginal) end
    effectOriginal = nil
end

---@param tag string?
local function start(tag)
    if run ~= nil then
        print("[PW] frames: already running (" .. run.tag .. ")")
        return
    end
    local now = SysTime()
    run = { tag = (tag ~= nil and tag ~= "") and tag or "run", started = now, last = now,
        lastMem = collectgarbage("count"), series = stats.NewSeries(capacity), spikes = stats.NewSpikes(spikeLimit),
        created = 0, createdTotal = 0, kinds = {}, kindFrames = {}, kindSpikes = {} }
    wrapEffect()
    hook.Add("Think", hookId, onFrame)
    hook.Add("OnEntityCreated", hookId, onCreated)
    print(string.format("[PW] frames %s %s started", run.tag, SERVER and "server" or "client"))
end

local function stop()
    local current = run
    if current == nil then
        print("[PW] frames: not running")
        return
    end
    hook.Remove("Think", hookId)
    hook.Remove("OnEntityCreated", hookId)
    unwrapEffect()
    run = nil
    local head = string.format("[PW] frames %s %s ", current.tag, SERVER and "server" or "client")
    local tail = stats.Tail(current.series, thresholds)
    print(head .. string.format("duration_s=%.1f ", SysTime() - current.started) .. stats.TailLine("frame_ms", tail))
    print(head .. string.format("spikes=%d created=%d spikes_dropped=%d heap_KB=%.0f", tail.over[spikeMs] or 0,
        current.createdTotal, current.spikes.dropped, collectgarbage("count")))
    ---@type string[]
    local kinds = {}
    for kind in pairs(current.kindSpikes) do kinds[#kinds + 1] = kind end
    table.sort(kinds, function(a, b) return current.kindSpikes[a] > current.kindSpikes[b] end)
    for i = 1, math.min(#kinds, 25) do
        local kind = kinds[i]
        print(head .. string.format("kind %s spikes=%d frames=%d", kind, current.kindSpikes[kind],
            current.kindFrames[kind] or 0))
    end
    for _, spike in ipairs(current.spikes.list) do
        print(head .. string.format("spike t=%.2f ms=%.1f created=%d wep=%s kinds=%s", spike.t, spike.ms,
            spike.created, spike.wep, spike.kinds))
    end
end

---@param action string?
---@param tag string?
local function command(action, tag)
    if action == "start" then
        start(tag)
    elseif action == "stop" then
        stop()
    else
        print("[PW] frames: usage start [tag] | stop")
    end
end

if SERVER then
    concommand.Add("pw_dev_frames", function(ply, _, args)
        if IsValid(ply) and not ply:IsListenServerHost() then return end
        command(args[1], args[2])
        local host = Entity(1)
        if IsValid(host) and host:IsPlayer() and not (host --[[@as Player]]):IsBot() then
            ---@cast host Player
            host:ConCommand("pw_dev_frames_cl " .. tostring(args[1]) .. " " .. tostring(args[2] or "run"))
        end
    end, nil, "Private War dev: frame-time spikes (start [tag] | stop)")
else
    concommand.Add("pw_dev_frames_cl", function(_, _, args) command(args[1], args[2]) end, nil,
        "Private War dev: frame-time spikes of the client (start [tag] | stop)")
end
