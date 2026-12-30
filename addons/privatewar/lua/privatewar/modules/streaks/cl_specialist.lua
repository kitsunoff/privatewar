-- Receive the local player's bounded passive-track snapshot; no grant or activation request is needed.
local lib = assert(PW.Streaks)
local replica = lib._SpecialistClient or {}
lib._SpecialistClient = replica

function lib.Specialist(ply)
    if ply == LocalPlayer() and PW.Phase.GetPhase() == "LIVE" then return replica.view end
end

---@param revision integer
---@return boolean
local function newer(revision)
    if replica.revision == nil then return true end
    local mod = lib._SpecialistRevisionMod
    local delta = (revision - replica.revision) % mod
    return delta > 0 and delta < mod / 2
end

---@param revision integer
---@return PW.SpecialistView?
local function readView(revision)
    local earn = net.ReadBool() and "score" or "kills"
    local progress = net.ReadUInt(10)
    if progress > lib._SpecialistCost(lib._SpecialistTierCount, earn) then return nil end
    ---@type PW.SpecialistTier[]
    local tiers = {}
    for index = 1, lib._SpecialistTierCount do
        local raw = net.ReadString()
        local id, state = lib._SpecialistId(raw), lib._SpecialistStates[net.ReadUInt(2)]
        if (id == nil and raw ~= "") or (id == nil) ~= (state == "empty") then return nil end
        tiers[index] = { id = id, cost = lib._SpecialistCost(index, earn), state = state }
    end
    return { revision = revision, generation = math.floor(revision / lib._SpecialistRevisions), earn = earn,
        progress = progress, tiers = tiers }
end

net.Receive(lib._SpecialistNet, function(bits)
    if bits < 33 or bits > 50 + 8 * (lib._SpecialistIdMax + 1) * lib._SpecialistTierCount then return end
    local revision, active = net.ReadUInt(32), net.ReadBool()
    if (active and bits < 74) or (not active and bits ~= 33) then return end
    if not newer(revision) then return end
    local view = active and readView(revision) or nil
    if active and view == nil then return end
    replica.revision, replica.view = revision, view
    lib.Selected = 1
end)
