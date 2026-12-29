local lib = PW.BotChatter --[[@as PW.BotChatterLib]]
local definition = MODULE
---@class PW.BotVoiceStream
---@field channel? IGModAudioChannel
---@field expires number
---@field dead boolean
---@field all boolean
---@field endIndicator? fun(ply: Player)

---@type table<Player, PW.BotVoiceStream>
local voices = {}

---@param ply Player
---@param entry PW.BotVoiceStream
---@param audible boolean
local function indicate(ply, entry, audible)
    local routing = PW.Voice
    -- Pair the end with the exact owner that accepted the start, even across a voice reload.
    local finish = audible and routing ~= nil and routing.Enabled() and routing.BotEnded or nil
    if entry.endIndicator == finish then return end
    if entry.endIndicator ~= nil then entry.endIndicator(ply) end
    entry.endIndicator = finish
    if finish ~= nil and routing ~= nil then routing.BotStarted(ply) end
end

---@param ply Player
---@param entry PW.BotVoiceStream
local function close(ply, entry)
    voices[ply] = nil
    indicate(ply, entry, false)
    if IsValid(entry.channel) then entry.channel:Stop() end
end

local function stop()
    for ply, entry in pairs(voices) do close(ply, entry) end
end

-- Reload must stop channels owned by the previous module instance as well.
local previous = rawget(PW, "_StopBotChatter")
if isfunction(previous) then previous() end
rawset(PW, "_StopBotChatter", stop)

hook.Add("PW_EntityDisabled", "PW.BotChatter.Audio", function(kind, id)
    if kind ~= "modules" then return end
    if id == "bots_chatter" then stop() end
    if id == "voice" then
        for ply, entry in pairs(voices) do indicate(ply, entry, false) end
    end
end)

---@return number
local function volume()
    return math.Clamp(tonumber(PW.Setting("bots_chatter.volume")) or 1, 0, 1)
end

---@param ply Player
---@param entry PW.BotVoiceStream
local function expired(ply, entry)
    -- Death messages can beat the replicated Alive() change. The reliable spawn-stop owns respawn cleanup.
    return not definition:IsValid() or not IsValid(ply) or CurTime() >= entry.expires or volume() <= 0
        or (not entry.dead and not ply:Alive()) or entry.all ~= (PW.Voice ~= nil and PW.Voice.All())
end

---@param ply Player
---@param channel IGModAudioChannel
---@param all boolean
---@return boolean
local function update(ply, channel, all)
    local routing = PW.Voice
    local audible = routing ~= nil and routing.Audible(LocalPlayer(), ply, all)
        or (routing == nil and not ply:IsMuted())
    local gain = audible and volume() * ply:GetVoiceVolumeScale() or 0
    if not all then channel:SetPos(ply:WorldSpaceCenter()) end
    channel:SetVolume(math.min(gain, 1))
    return gain > 0
end

net.Receive("pw_bot_voice_stop", function()
    if net.ReadBool() then stop() return end
    local ply = net.ReadEntity() --[[@as Player]]
    local entry = voices[ply]
    if entry ~= nil then close(ply, entry) end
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
    ---@type PW.BotVoiceStream
    local entry = { expires = start + 12, dead = dead, all = all }
    voices[ply] = entry
    local flags = all and "noplay" or "3d mono noplay"
    if elapsed > 0 then flags = flags .. " noblock" end
    sound.PlayFile("sound/" .. path, flags, function(channel)
        if not IsValid(channel) then
            if voices[ply] == entry then voices[ply] = nil end
            return
        end
        if voices[ply] ~= entry then channel:Stop() return end
        if expired(ply, entry) then
            voices[ply] = nil
            channel:Stop()
            return
        end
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
        local audible = update(ply, channel, all)
        channel:Play()
        indicate(ply, entry, audible and channel:GetState() == (GMOD_CHANNEL_PLAYING or 1))
    end)
end)

-- Plain Think keeps cleanup active even after the module is disabled.
hook.Add("Think", "PW.BotChatter.Audio", function()
    for ply, entry in pairs(voices) do
        if expired(ply, entry) or (entry.channel ~= nil and (not IsValid(entry.channel)
            or entry.channel:GetState() == (GMOD_CHANNEL_STOPPED or 0))) then
            close(ply, entry)
        elseif IsValid(entry.channel) then
            local audible = update(ply, entry.channel, entry.all)
            indicate(ply, entry, audible and entry.channel:GetState() == (GMOD_CHANNEL_PLAYING or 1))
        end
    end
end)
