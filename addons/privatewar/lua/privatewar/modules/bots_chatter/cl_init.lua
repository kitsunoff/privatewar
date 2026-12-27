local lib = PW.BotChatter --[[@as PW.BotChatterLib]]
local definition = MODULE
---@type table<Player, {channel: IGModAudioChannel?, expires: number, dead: boolean, all: boolean}>
local voices = {}

---@param ply Player
---@param playing boolean
local function indicate(ply, playing)
    if PW.Voice ~= nil then PW.Voice.Playing[ply] = playing or nil end
end

local function stop()
    for ply, entry in pairs(voices) do
        indicate(ply, false)
        if IsValid(entry.channel) then entry.channel:Stop() end
    end
    voices = {}
end

-- Reload must stop channels owned by the previous module instance as well.
local previous = rawget(PW, "_StopBotChatter")
if isfunction(previous) then previous() end
rawset(PW, "_StopBotChatter", stop)

---@return number
local function volume()
    return math.Clamp(tonumber(PW.Setting("bots_chatter.volume")) or 1, 0, 1)
end

---@param ply Player
---@param channel IGModAudioChannel
---@param all boolean
---@return boolean
local function update(ply, channel, all)
    local routing = PW.Voice
    local audible = routing == nil or routing.Audible(LocalPlayer(), ply, all)
    local gain = audible and volume() * ply:GetVoiceVolumeScale() or 0
    if not all then channel:SetPos(ply:WorldSpaceCenter()) end
    channel:SetVolume(math.min(gain, 1))
    return gain > 0
end

net.Receive("pw_bot_voice_stop", function()
    if net.ReadBool() then stop() return end
    local ply = net.ReadEntity() --[[@as Player]]
    local entry = voices[ply]
    indicate(ply, false)
    if entry ~= nil and IsValid(entry.channel) then entry.channel:Stop() end
    voices[ply] = nil
end)
net.Receive("pw_bot_voice", function()
    local ply = net.ReadEntity() --[[@as Player]]
    local path, dead = net.ReadString(), net.ReadBool()
    local elapsed = net.BytesLeft() >= 4 and net.ReadFloat() or 0
    if not (elapsed >= 0 and elapsed < 12) then return end
    if not definition:IsValid() or volume() <= 0 or not IsValid(ply) or not ply:IsPlayer() or not ply:IsBot()
        or not lib._SoundPath(path) or not file.Exists("sound/" .. path, "GAME") then return end
    local count = 0
    for _ in pairs(voices) do count = count + 1 end
    if voices[ply] ~= nil or count >= 4 then return end
    local all = PW.Voice ~= nil and PW.Voice.All()
    local start = CurTime() - elapsed
    ---@type {channel: IGModAudioChannel?, expires: number, dead: boolean, all: boolean}
    local entry = { expires = start + 12, dead = dead, all = all }
    voices[ply] = entry
    local flags = all and "noplay" or "3d mono noplay"
    if elapsed > 0 then flags = flags .. " noblock" end
    sound.PlayFile("sound/" .. path, flags, function(channel)
        if not IsValid(channel) then
            if voices[ply] == entry then voices[ply] = nil end
            return
        end
        if voices[ply] ~= entry or CurTime() >= entry.expires or not IsValid(ply)
            or all ~= (PW.Voice ~= nil and PW.Voice.All()) then channel:Stop() return end
        if elapsed > 0 then
            -- A listener entering during a phrase hears its tail, never a replay of a finished line.
            local offset = CurTime() - start
            if channel:GetLength() <= offset then
                channel:Stop()
                voices[ply] = nil
                return
            end
            channel:SetTime(offset)
        end
        entry.channel = channel
        if not all then channel:Set3DFadeDistance(200, PW.Voice and PW.Voice.Range or 1800) end
        update(ply, channel, all)
        channel:Play()
    end)
end)

-- Plain Think keeps cleanup active even after the module is disabled.
hook.Add("Think", "PW.BotChatter.Audio", function()
    for ply, entry in pairs(voices) do
        local invalid = not definition:IsValid() or not IsValid(ply) or CurTime() >= entry.expires or volume() <= 0
        -- Death messages can beat the replicated Alive() change. The reliable spawn-stop message owns respawn cleanup.
        if not invalid then invalid = not entry.dead and not ply:Alive() end
        -- Never keep an old non-spatial stream alive across a switch to Proximity.
        invalid = invalid or entry.all ~= (PW.Voice ~= nil and PW.Voice.All())
            or (entry.channel ~= nil and (not IsValid(entry.channel)
                or entry.channel:GetState() == (GMOD_CHANNEL_STOPPED or 0)))
        if invalid then
            indicate(ply, false)
            if IsValid(entry.channel) then entry.channel:Stop() end
            voices[ply] = nil
        elseif IsValid(entry.channel) then
            local audible = update(ply, entry.channel, entry.all)
            indicate(ply, audible and entry.channel:GetState() == (GMOD_CHANNEL_PLAYING or 1))
        end
    end
end)
