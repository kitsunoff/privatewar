-- Loadout module, server glue (T-4.1). During LIVE the engine hook PlayerLoadout (called by the base GM:PlayerSpawn)
-- is answered here: the player's weapons are replaced by the resolved loadout and the hook returns true, so the base
-- gamemode's own PlayerLoadout never runs. Outside LIVE the hook answers nothing and the base behaviour stays.

local lib = PW.Loadout --[[@as PW.LoadoutLib]]

include("privatewar/modules/loadout/sv_gunsmith.lua")
include("privatewar/modules/loadout/sv_classes.lua")

---@type { ply: Player, class: string, scope: PW.PlaylistWeaponScope }?
local granting

function lib._GivingScopedWeapon(ply, class)
    if granting ~= nil and granting.ply == ply and granting.class == class then return granting.scope end
end

---@param ply Player
---@param class string
---@param scope PW.PlaylistWeaponScope?
---@return Weapon?
local function giveWeapon(ply, class, scope)
    if scope == nil then return PW.WeaponAmmo._GiveDeferred(ply, class) end
    if not assert(PW.Playlist)._BorrowScopeLive(scope) then return nil end
    local previous = granting
    granting = { ply = ply, class = class, scope = scope }
    local ok, result = pcall(PW.WeaponAmmo._GiveDeferred, ply, class)
    granting = previous
    if not ok then error(result) end
    return result
end

---Gives the items of one weapons slot; the first weapon given carries the slot's build (T-4.8).
---@param ply Player
---@param items string[]
---@param given string[]
---@param entities Weapon[]
---@param scope PW.PlaylistWeaponScope?
---@param build any
---@return Weapon?
local function giveSlot(ply, items, given, entities, scope, build)
    ---@type Weapon?
    local first
    for index, class in ipairs(items) do
        local potato, runtime = PW.Potato, class
        ---@type Weapon?
        local wep
        if potato ~= nil and scope == nil and index == 1 then
            wep, runtime = potato._Issue(ply, class, potato._Resolve(ply, class, build), PW.WeaponAmmo._GiveDeferred)
        else
            wep = giveWeapon(ply, class, scope)
        end
        if wep ~= nil then
            given[#given + 1], entities[#entities + 1] = runtime, wep
            if index == 1 and runtime == class then first = wep end
        end
    end
    return first
end

function lib.Give(ply, loadout)
    local allowed, scope = lib._AuthorizeScopedGive(ply, loadout)
    if not allowed then return {} end
    -- Some server callers bypass Resolve (including mode-authored grants). Never pass a foreign weapon to Give.
    if scope ~= nil then
        if not assert(PW.Playlist)._BorrowScopeLive(scope) then return {} end
        loadout = table.Copy(loadout) -- do not expose the authorized table to engine callbacks during the transaction
    elseif lib._PlaylistRestriction(loadout) ~= nil then
        loadout = lib._ResolvePlaylistClass(ply) or {}
        if lib._PlaylistRestriction(loadout) ~= nil then loadout = {} end
    end
    local applied = lib._DistinctLoadout(loadout, PW._Loadout.slots, lib._RegistryLookup)
    ply:StripWeapons()
    ply:RemoveAllAmmo()
    ---@type string[]
    local given = {}
    ---@type Weapon[]
    local entities = {}
    ---@type table<string, Weapon>
    local firsts = {}
    local store = PW._Loadout
    for _, id in ipairs(store.order) do
        local slot = store.slots[id]
        local items = slot.kind == "weapons" and lib._Items(applied[id]) or nil
        if items ~= nil then
            local build = istable(applied.builds) and applied.builds[id] or nil
            firsts[id] = giveSlot(ply, items, given, entities, scope, build)
        end
    end
    if scope ~= nil and not assert(PW.Playlist)._BorrowScopeLive(scope) then return {} end
    -- The gunsmith identifies a normal selected class by the original loadout reference.
    lib._GunsmithOnGive(ply, loadout, firsts)
    ---@type Weapon[]
    local owned = {}
    if IsValid(ply) then
        for _, wep in ipairs(entities) do
            if IsValid(wep) and wep:GetOwner() == ply then owned[#owned + 1] = wep end
        end
    end
    lib._PrepareForBot(ply, owned)
    for _, wep in ipairs(owned) do
        if scope ~= nil and not assert(PW.Playlist)._BorrowScopeLive(scope) then return {} end
        PW.WeaponAmmo._Provision(ply, wep)
    end
    if given[1] ~= nil then ply:SelectWeapon(given[1]) end
    -- T-4.4: other slot kinds (perks) apply the new loadout here, on spawn and when a mode gives a new loadout.
    if scope == nil or assert(PW.Playlist)._BorrowScopeLive(scope) then PW.Notify("PW_LoadoutGiven", ply, applied) end
    return given
end

-- T-4.3: the wildcards a player has equipped (ply -> ids); their Stats reach PW.Stat through PW.Perks.StatSource.
---@type table<any, string[]>
PW._Wildcards = PW._Wildcards or setmetatable({}, { __mode = "k" })

function lib._EquipWildcards(ply, loadout, lookup)
    if PW.Ask("PW_CanUseLoadoutKind", ply, "wildcards") == false then
        PW._Wildcards[ply] = nil
        return
    end
    local ids = lib._Items(loadout[lib.WildcardSlot]) or {}
    ---@type string[]
    local equipped = {}
    for _, id in ipairs(ids) do
        if lookup("wildcards", id) ~= nil then equipped[#equipped + 1] = id end
    end
    PW._Wildcards[ply] = #equipped > 0 and equipped or nil
end

---@param ply any
---@return table<string, number>[]
local function wildcardStats(ply)
    local ids = PW._Wildcards[ply]
    if ids == nil then return {} end
    return lib._WildcardStats(ids, lib._RegistryLookup)
end

-- The perks module may load after this one: register on load and again when every registry is loaded.
local function registerStatSource()
    local perks = rawget(PW, "Perks") --[[@as PW.PerksLib?]]
    if perks ~= nil then perks.StatSource("wildcards", wildcardStats) end
end

registerStatSource()

function MODULE:PW_RegistriesLoaded()
    registerStatSource()
end

function MODULE:PW_LoadoutGiven(ply, loadout)
    if not istable(loadout) then return end
    lib._EquipWildcards(ply, loadout, lib._RegistryLookup)
    local perks = rawget(PW, "Perks") --[[@as PW.PerksLib?]]
    -- The perks module recomputes on the same notification; do it again in case it ran first.
    if perks ~= nil and perks._Recompute ~= nil then perks._Recompute(ply) end
end

---@param ply Player
function MODULE:PW_PlayerTeamChanged(ply)
    if PW.Ask("PW_CanUseLoadoutKind", ply, "wildcards") == false then PW._Wildcards[ply] = nil end
end

function MODULE:PW_MatchEnd()
    PW._Wildcards = setmetatable({}, { __mode = "k" })
end

util.AddNetworkString(lib._SpawnPerksChannel)

function lib._SendSpawnPerks(owner)
    if owner:IsBot() then return end
    local perks = PW.Perks
    -- Omit IDs outside the HUD wire limits instead of losing the whole snapshot (including empty resets).
    local data = lib._EncodeSpawnPerks(perks ~= nil and perks.Get(owner) or {}, PW._Wildcards[owner] or {}, true)
    if data == nil then return end
    net.Start(lib._SpawnPerksChannel)
    net.WriteFloat(CurTime())
    net.WriteUInt(PW.Phase._GetSeq(), 32)
    net.WriteData(data, #data)
    net.Send(owner)
end

function lib._OnPlayerLoadout(ply)
    local intro = PW.MatchIntro
    if intro ~= nil and intro._Spawning(ply) then return true end -- suppress the base give on the frozen life
    local match = PW.Match
    if match == nil or match.GetPhase() ~= "LIVE" then return nil end
    local loadout = lib.Resolve(ply)
    lib.Give(ply, loadout)
    -- Give synchronously equips perks and wildcards; do not preview the selection for the next life here.
    lib._SendSpawnPerks(ply)
    return true
end

PW.HookFor(MODULE, "PlayerLoadout", function(_, ply)
    return lib._OnPlayerLoadout(ply)
end)
