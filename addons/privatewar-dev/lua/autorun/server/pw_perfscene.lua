-- Dev-only repeatable combat scene for frame-spike measurements (changes/in-progress/deck-perf-frame-drops.md).
-- Never shipped. Server only; driven through the dev bridge ("lua PWDev.Scene.Start{...}").
-- While running:
--   * the host (Entity(1)) is invulnerable, holds opts.host, has its clip and reserve refilled every 0.5 s, fires in
--     bursts (+attack for opts.burst seconds, then -attack for opts.pause seconds, through its own console so the
--     client predicts the shots and draws its own effects) and turns to the nearest visible living enemy 10 times a
--     second;
--   * every living bot that holds anything outside opts.bots gets one of those classes (PW.WeaponAmmo.Give) once a
--     second; an empty opts.bots leaves the bots' own loadouts alone.
-- PWDev.Scene.Stop() releases the trigger, removes the timers and makes the host mortal again.

---@class PWDev.SceneOpts
---@field host string? the host's weapon class
---@field bots string[]? classes for the bots; empty or nil: the bots keep their loadouts
---@field burst number? seconds of +attack (default 2)
---@field pause number? seconds of -attack (default 0.7)
---@field ads boolean? the host aims down the sights (+attack2) for the whole scene

PWDev = PWDev or {}
local lib = {}
PWDev.Scene = lib

local timers = { "PWDev.Scene.Fire", "PWDev.Scene.Aim", "PWDev.Scene.Bots", "PWDev.Scene.Ammo" }

---@return Player?
local function host()
    local ply = Entity(1)
    if IsValid(ply) and ply:IsPlayer() and not (ply --[[@as Player]]):IsBot() then return ply --[[@as Player]] end
    return nil
end

---@param ply Player
---@param class string
local function hold(ply, class)
    if not ply:HasWeapon(class) then PW.WeaponAmmo.Give(ply, class) end
    if ply:HasWeapon(class) then ply:SelectWeapon(class) end
end

---@param ply Player
local function refill(ply)
    local wep = ply:GetActiveWeapon()
    if not IsValid(wep) then return end
    local clip = wep:GetMaxClip1()
    if clip > 0 and wep:Clip1() < clip then wep:SetClip1(clip) end
    local ammo = wep:GetPrimaryAmmoType()
    if ammo >= 0 then ply:SetAmmo(999, ammo) end
end

---@param ply Player
---@param bot Player
---@return boolean
local function enemy(ply, bot)
    return bot:Alive() and (bot:Team() ~= ply:Team() or ply:Team() == TEAM_UNASSIGNED)
end

---@param ply Player
---@param bot Player
---@return boolean
local function visible(ply, bot)
    local tr = util.TraceLine({ start = ply:EyePos(), endpos = bot:WorldSpaceCenter(), filter = { ply, bot },
        mask = MASK_SHOT })
    return not tr.Hit
end

---@param ply Player
local function aim(ply)
    if not ply:Alive() then return end
    local eye = ply:EyePos()
    ---@type Player?
    local best
    local bestDist = math.huge
    for _, bot in ipairs(player.GetBots()) do
        local dist = eye:DistToSqr(bot:WorldSpaceCenter())
        if dist < bestDist and enemy(ply, bot) and visible(ply, bot) then best, bestDist = bot, dist end
    end
    if best ~= nil then ply:SetEyeAngles((best:WorldSpaceCenter() - eye):Angle()) end
end

---@param bots string[]
---@param allowed table<string, true>
local function armBots(bots, allowed)
    for _, bot in ipairs(player.GetBots()) do
        local wep = bot:GetActiveWeapon()
        if bot:Alive() and not (IsValid(wep) and allowed[wep:GetClass()]) then hold(bot, bots[math.random(#bots)]) end
    end
end

---@param opts PWDev.SceneOpts
function lib.Start(opts)
    lib.Stop()
    local burst, pause = opts.burst or 2, opts.pause or 0.7
    local bots = opts.bots or {}
    ---@type table<string, true>
    local allowed = {}
    for _, class in ipairs(bots) do allowed[class] = true end
    local firing = false
    local function fireStep()
        local ply = host()
        if ply == nil then return end
        firing = not firing
        ply:ConCommand(firing and "+attack" or "-attack")
        timer.Create("PWDev.Scene.Fire", firing and burst or pause, 1, fireStep)
    end
    timer.Create("PWDev.Scene.Fire", 1, 1, fireStep)
    local first = host()
    if first ~= nil then first:ConCommand(opts.ads and "+attack2" or "-attack2") end
    timer.Create("PWDev.Scene.Aim", 0.1, 0, function()
        local ply = host()
        if ply ~= nil then aim(ply) end
    end)
    timer.Create("PWDev.Scene.Ammo", 0.5, 0, function()
        local ply = host()
        if ply == nil then return end
        ply:GodEnable()
        if opts.host ~= nil and ply:Alive() then
            local wep = ply:GetActiveWeapon()
            if not IsValid(wep) or wep:GetClass() ~= opts.host then hold(ply, opts.host) end
            refill(ply)
        end
    end)
    if #bots > 0 then
        timer.Create("PWDev.Scene.Bots", 1, 0, function() armBots(bots, allowed) end)
    end
    print(string.format("[PW] scene started host=%s bots=%d burst=%.1f pause=%.1f", tostring(opts.host), #bots,
        burst, pause))
end

function lib.Stop()
    for _, name in ipairs(timers) do timer.Remove(name) end
    local ply = host()
    if ply ~= nil then
        ply:ConCommand("-attack")
        ply:ConCommand("-attack2")
        ply:GodDisable()
    end
end

---@param class string
---@return string
local function baseOf(class)
    local stored = weapons.GetStored(class) --[[@as table<string, any>?]]
    local base = stored ~= nil and stored.Base or nil
    return isstring(base) and base --[[@as string]] or "engine"
end

---Prints the living bots and the weapon bases they hold (a probe line for the report).
function lib.Probe()
    ---@type table<string, integer>
    local bases = {}
    local alive = 0
    for _, bot in ipairs(player.GetBots()) do
        local wep = bot:GetActiveWeapon()
        if bot:Alive() and IsValid(wep) then
            alive = alive + 1
            local base = baseOf(wep:GetClass())
            bases[base] = (bases[base] or 0) + 1
        end
    end
    ---@type string[]
    local parts = {}
    ---@type string[]
    local names = {}
    for base in pairs(bases) do names[#names + 1] = base end
    table.sort(names)
    for _, base in ipairs(names) do parts[#parts + 1] = base .. "=" .. bases[base] end
    local ply = host()
    local wep = ply ~= nil and ply:GetActiveWeapon() or NULL
    print(string.format("[PW] scene probe bots_armed=%d %s host=%s arc9.perf=%s mwbase.perf=%s", alive,
        table.concat(parts, " "), IsValid(wep) and wep:GetClass() or "-", tostring(PW.Setting("arc9.perf")),
        tostring(PW.Setting("mwbase.perf"))))
end

---@param ent Entity
---@return boolean
local function botSource(ent)
    if not IsValid(ent) then return false end
    if ent:IsPlayer() then return (ent --[[@as Player]]):IsBot() end
    local owner = ent:GetOwner()
    return IsValid(owner) and owner:IsPlayer() and (owner --[[@as Player]]):IsBot()
end

---A/B experiment: sounds emitted by bots and their weapons on the server are dropped while on.
---@param on boolean
function lib.MuteBots(on)
    if not on then
        hook.Remove("EntityEmitSound", "PWDev.Scene.Mute")
        return
    end
    hook.Add("EntityEmitSound", "PWDev.Scene.Mute", function(data)
        if botSource(data.Entity) then return false end
    end)
end
