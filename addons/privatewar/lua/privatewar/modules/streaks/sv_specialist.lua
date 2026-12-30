-- Specialist contributes no ordinary inventory or events; its ordered rewards are temporary perk instances.
local lib = assert(PW.Streaks)

util.AddNetworkString(lib._SpecialistNet)

---@return PW.StreaksStore
local function store() return assert(PW._Streaks) end

---@param ply Player
---@param revision integer
---@param view? PW.SpecialistView
local function send(ply, revision, view)
    if not isentity(ply) or not IsValid(ply) or not ply:IsPlayer() or ply:IsBot() then return end
    net.Start(lib._SpecialistNet)
    net.WriteUInt(revision, 32)
    net.WriteBool(view ~= nil)
    if view ~= nil then
        net.WriteBool(view.earn == "score")
        net.WriteUInt(view.progress, 10)
        for _, tier in ipairs(view.tiers) do
            net.WriteString(tier.id or "")
            net.WriteUInt(lib._SpecialistStateCodes[tier.state], 2)
        end
    end
    net.Send(ply)
end

---@return integer
local function nextGeneration()
    local limit = lib._SpecialistRevisionMod / lib._SpecialistRevisions
    lib._SpecialistGeneration = ((lib._SpecialistGeneration or 0) + 1) % limit
    return lib._SpecialistGeneration
end

---@param life PW.SpecialistLife
---@param index integer
---@param ply Player
---@return PW.SpecialistTier
local function tierView(life, index, ply)
    local id, instance = life.ids[index], life.instances[index]
    local state = "empty"
    if id ~= nil then
        local perks = PW.Perks
        if instance ~= nil and perks ~= nil and perks.IsEarned(ply, instance) then
            state = "active"
        else
            state = index >= life.nextTier and "locked" or "withheld"
        end
    end
    return { id = id, state = state, cost = lib._SpecialistCost(index, life.earn) }
end

---@param ply Player
---@param life PW.SpecialistLife
local function publish(ply, life)
    local before = life.view
    local progress = math.floor(life.progress)
    local changed = before == nil or before.progress ~= progress
    ---@type PW.SpecialistTier[]
    local tiers = {}
    for index = 1, lib._SpecialistTierCount do
        tiers[index] = tierView(life, index, ply)
        if before ~= nil and before.tiers[index].state ~= tiers[index].state then changed = true end
    end
    if not changed then return end
    life.serial = life.serial + 1
    local revision = life.generation * lib._SpecialistRevisions + life.serial
    local view = { generation = life.generation, revision = revision, earn = life.earn,
        progress = progress, tiers = tiers }
    life.view = view
    send(ply, revision, view)
end

function lib.Specialist(ply)
    local state = store().players[ply]
    return state ~= nil and state.specialist ~= nil and state.specialist.view or nil
end

---@param ply Player
---@return boolean
local function roleAllows(ply)
    local perks = PW.Perks
    return perks ~= nil and perks._Active ~= nil and perks._Active()
        and PW.Ask("PW_CanUseLoadoutKind", ply, "wildcards") ~= false
        and PW.Ask("PW_CanUseLoadoutKind", ply, "perks") ~= false
end

---@param s PW.StreaksStore
---@param ply Player
---@return boolean
local function participant(s, ply)
    return s.alive(ply) and ply:IsPlayer() and ply:Team() ~= TEAM_SPECTATOR
        and ply:GetObserverMode() == OBS_MODE_NONE and not ply:GetNW2Bool("pw_spectating", false)
end

---@param ply Player
---@return boolean
local function aborting(ply)
    local match = PW.Match
    return isentity(ply) and match ~= nil and match.GetAbortReason() ~= nil
end

function lib._HasSpecialist(applied)
    local loadout = PW.Loadout
    if loadout == nil or loadout._RegistryLookup("wildcards", "specialist") == nil then return false end
    return table.HasValue(loadout._Items(applied[loadout.WildcardSlot]) or {}, "specialist")
end

function lib._InvalidateSpecialist(ply)
    local st = store().players[ply]
    if st == nil or not st.specialistTrack then return end
    local previous = st.specialist
    st.applied, st.specialist = nil, nil
    if previous ~= nil then send(ply, nextGeneration() * lib._SpecialistRevisions, nil) end
end

function lib._RetireSpecialist(ply)
    local st = store().players[ply]
    if st == nil or not st.specialistTrack then return end
    lib._InvalidateSpecialist(ply)
    local perks = PW.Perks
    if perks ~= nil and perks._ClearSpecialist ~= nil then perks._ClearSpecialist(ply) end
end

function lib._BeginSpecialist(ply, applied)
    local s = store()
    local st = s.players[ply]
    if st == nil or st.applied ~= applied or s.specialistRound == "intermission" or s.specialistEnding
        or aborting(ply) or not participant(s, ply) or not roleAllows(ply) then return end
    if s.players[ply] ~= st or st.applied ~= applied then return end
    local raw = applied.specialist
    local items = istable(raw) and raw --[[@as any[] ]] or { raw }
    ---@type PW.SpecialistLife
    local life = { applied = applied, generation = nextGeneration(), serial = 0,
        earn = s.setting("earn") == "score" and "score" or "kills", ids = {}, instances = {}, nextTier = 1,
        progress = 0 }
    for index = 1, lib._SpecialistTierCount do life.ids[index] = lib._SpecialistId(items[index]) end
    st.specialist = life
    if s.specialistRound ~= "preparing" then publish(ply, life) end
end

---@param s PW.StreaksStore
---@param ply Player
---@param life PW.SpecialistLife
---@return boolean
local function current(s, ply, life)
    local st = s.players[ply]
    if st == nil or st.specialist ~= life or s.phase() ~= "LIVE" or s.specialistEnding or aborting(ply)
        or s.specialistRound == "preparing" or s.specialistRound == "intermission" or not participant(s, ply) then
        return false
    end
    local intro = PW.MatchIntro
    if intro ~= nil and intro.Freezes(ply) then return false end
    if not roleAllows(ply) then
        if st.specialist == life then lib._RetireSpecialist(ply) end
        return false
    end
    return s.players[ply] == st and st.specialist == life
end

function lib._EarnSpecialist(ply, event, points)
    local s = store()
    local st = s.players[ply]
    local life = st ~= nil and st.specialist or nil
    if life == nil or event == "match_win" or not current(s, ply, life) then return end
    local perks = PW.Perks
    -- A callback during loadout construction cannot earn into the preceding ordinary kit.
    if perks == nil or perks._MatchesApplied == nil or not perks._MatchesApplied(ply, life.applied) then return end
    if not isnumber(points) or points ~= points or math.abs(points) == math.huge then return end
    local gain = lib._Gain(life.earn, event, points)
    if gain <= 0 then return end
    local cap = lib._SpecialistCost(lib._SpecialistTierCount, life.earn)
    if life.progress >= cap then return end
    life.progress = math.min(cap, life.progress + gain)
    if life.processing then return end
    life.processing = true
    local function stillCurrent() return current(s, ply, life) end
    while life.nextTier <= lib._SpecialistTierCount
        and life.progress >= lib._SpecialistCost(life.nextTier, life.earn) and stillCurrent() do
        local index = life.nextTier
        life.nextTier = index + 1 -- Consume before construction: callbacks can award score, switch kits or die.
        local id = life.ids[index]
        if id == nil or perks._GrantSpecialist == nil then continue end
        local instance = perks._GrantSpecialist(ply, id, life.applied, stillCurrent)
        if instance ~= nil and stillCurrent() then
            life.instances[index] = instance
            publish(ply, life)
            PW.Notify("PW_SpecialistPerkEarned", ply, id, instance)
        end
    end
    life.processing = false
    if st ~= nil and st.specialist == life then publish(ply, life) end
end

function lib._SpecialistBoundary(round)
    local s = store()
    s.specialistRound = round
    for ply, st in pairs(s.players) do
        if not st.specialistTrack then continue end
        if round == "open" then
            local life = st.specialist
            if life ~= nil then publish(ply, life) end
        else
            lib._RetireSpecialist(ply)
        end
    end
end

-- These cleanup listeners must still run when the disabled module loses its regular hooks.
hook.Add("PW_EntityDisabled", "PW.Streaks.Specialist", function(kind, id)
    local retire = (kind == "modules" and (id == "perks" or id == "streaks" or id == "loadout"))
        or (kind == "wildcards" and id == "specialist")
    if not retire and kind ~= "perks" then return end
    for ply, st in pairs(store().players) do
        local life = st.specialist
        if retire and st.specialistTrack then
            lib._RetireSpecialist(ply)
        elseif life ~= nil and life.view ~= nil then
            publish(ply, life)
        end
    end
end)

hook.Add("PW_RegistriesLoaded", "PW.Streaks.Specialist", function()
    for ply, st in pairs(store().players) do if st.specialistTrack then lib._RetireSpecialist(ply) end end
end)
