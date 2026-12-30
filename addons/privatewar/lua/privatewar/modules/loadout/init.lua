-- Loadout module, server glue (T-4.1). During LIVE the engine hook PlayerLoadout (called by the base GM:PlayerSpawn)
-- is answered here: the player's weapons are replaced by the resolved loadout and the hook returns true, so the base
-- gamemode's own PlayerLoadout never runs. Outside LIVE the hook answers nothing and the base behaviour stays.

local lib = PW.Loadout --[[@as PW.LoadoutLib]]

include("privatewar/modules/loadout/sv_gunsmith.lua")
include("privatewar/modules/loadout/sv_classes.lua")

---@class PW.LoadoutIssue
---@field scope? PW.PlaylistWeaponScope
---@field ticket? PW.Loadout exact borrowed reference, never a copy
---@field loadout PW.Loadout
---@field bot boolean
---@field cancelled? boolean

---@type { ply: Player, class: string, scope: PW.PlaylistWeaponScope, source: string?, loan: boolean }?
local granting

function lib._GivingScopedWeapon(ply, class)
    if granting ~= nil and granting.ply == ply and granting.class == class then
        return granting.scope, granting.source, granting.loan
    end
end

---@return PW.PlaylistWeaponScope?
local function currentScope()
    return PW.Playlist ~= nil and PW.Playlist._WeaponScope ~= nil and PW.Playlist._WeaponScope() or nil
end

---@param issue PW.LoadoutIssue
---@return boolean
local function live(issue)
    if issue.cancelled then return false end
    if issue.scope ~= nil then return assert(PW.Playlist)._BorrowScopeLive(issue.scope) end
    return not issue.bot or currentScope() == nil
end

---@param ply Player
---@param issue PW.LoadoutIssue
---@return boolean
local function recheck(ply, issue)
    if not live(issue) then return false end
    if issue.bot and issue.scope ~= nil
        and not lib._ScopedBotAllowed(ply, issue.scope, issue.loadout, issue.ticket) then
        issue.cancelled = true
        return false
    end
    return true
end

---@param ply Player
---@param class string
---@param issue PW.LoadoutIssue
---@param source? string only for a verified replacement
---@return Weapon?
local function giveWeapon(ply, class, issue, source)
    if not live(issue) then return nil end
    local scope = issue.scope
    if scope == nil then return PW.WeaponAmmo._GiveDeferred(ply, class) end
    local previous = granting
    granting = { ply = ply, class = class, scope = scope, source = source, loan = issue.ticket ~= nil }
    local ok, result = pcall(PW.WeaponAmmo._GiveDeferred, ply, class)
    granting = previous
    if not ok then error(result) end
    return result
end

---@param ply Player
---@param source string
---@param build PW.Build?
---@return string?
local function proposal(ply, source, build)
    if build ~= nil and not istable(build) then return end
    local runtime = PW.Ask("PW_BotWeaponSubstitute", ply, source, build and table.Copy(build) or nil)
    if not isstring(runtime) or runtime == "" or runtime == source then return end
    if PW.Adapters.CatalogClass(runtime) ~= source then return end
    local entry = PW.Weapons.Get(source)
    if entry == nil or not entry:IsValid() then return end
    local ctx = lib._LiveContext(lib._RegistryLookup)
    local banned = ctx.bannedWeapons or {}
    if banned[source] or banned[runtime] then return end
    for _, option in pairs(build or {}) do
        if option and (ctx.bannedAttachments or {})[option] then return end
    end
    return runtime
end

---@param ply Player
---@param source string
---@param build PW.Build?
---@param issue PW.LoadoutIssue
---@return Weapon?, string?
local function substitute(ply, source, build, issue)
    -- Bare third-party hooks can throw or revoke the grant. Check even on an error or a declined offer,
    -- so a failed proposal cannot authorize a native fallback under a different policy.
    local ok, runtime = pcall(proposal, ply, source, build)
    if not recheck(ply, issue) or not ok or runtime == nil then return end
    if PW.Adapters.CatalogClass(runtime) ~= source then return end
    local issued, wep = pcall(giveWeapon, ply, runtime, issue, source)
    if issued and wep ~= nil and IsValid(wep) and wep:GetOwner() == ply then return wep, runtime end
    recheck(ply, issue)
end

---Gives the items of one weapons slot; the first native weapon carries the slot's build (T-4.8).
---@param ply Player
---@param items string[]
---@param given string[]
---@param entities Weapon[]
---@param issue PW.LoadoutIssue
---@param build any
---@return Weapon?
local function giveSlot(ply, items, given, entities, issue, build)
    ---@type Weapon?
    local first
    for index, class in ipairs(items) do
        if not live(issue) then return nil end
        local runtime = class
        ---@type Weapon?
        local wep
        if issue.bot and index == 1 then
            local alternate, replacement = substitute(ply, class, build, issue)
            if alternate ~= nil and replacement ~= nil then wep, runtime = alternate, replacement end
        end
        if wep == nil then wep = giveWeapon(ply, class, issue) end
        if wep ~= nil then
            given[#given + 1], entities[#entities + 1] = runtime, wep
            if index == 1 and runtime == class then first = wep end
        end
    end
    return first
end

---@param ply Player
---@param loadout PW.Loadout
---@return PW.LoadoutIssue?
local function authorize(ply, loadout)
    local bot = IsValid(ply) and ply:IsBot()
    local scope = bot and currentScope() or nil
    local allowed, loan = lib._AuthorizeScopedGive(ply, loadout)
    if not allowed then return nil end
    -- Some server callers bypass Resolve (including mode-authored grants). Never pass a foreign weapon to Give.
    if loan == nil and lib._PlaylistRestriction(loadout) ~= nil then
        loadout = lib._ResolvePlaylistClass(ply) or {}
        if lib._PlaylistRestriction(loadout) ~= nil then loadout = {} end
    end
    if bot and currentScope() ~= scope then return nil end
    scope = loan or scope
    local issue = { bot = bot, scope = scope, ticket = loan and loadout or nil,
        loadout = scope and table.Copy(loadout) or loadout } --[[@as PW.LoadoutIssue]]
    if recheck(ply, issue) then return issue end
end

function lib.Give(ply, loadout)
    local issue = authorize(ply, loadout)
    if issue == nil then return {} end
    loadout = issue.loadout
    local lookup = lib._RegistryLookup
    if loadout[lib.WildcardSlot] ~= nil and PW.Ask("PW_CanUseLoadoutKind", ply, "wildcards") == false then
        lookup = function(kind, id)
            if kind ~= "wildcards" then return lib._RegistryLookup(kind, id) end
        end
    end
    local applied = lib._AppliedLoadout(PW._Loadout.slots, loadout, lookup)
    if not live(issue) then return {} end
    local equipment = PW.Equipment
    local nativeReissue = equipment ~= nil and equipment._CaptureNativeReissue ~= nil
        and equipment._CaptureNativeReissue(ply, applied) or nil
    if not live(issue) then return {} end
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
            firsts[id] = giveSlot(ply, items, given, entities, issue, build)
        end
    end
    if not live(issue) then return {} end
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
        if not live(issue) then return {} end
        PW.WeaponAmmo._Provision(ply, wep)
    end
    if given[1] ~= nil then ply:SelectWeapon(given[1]) end
    -- T-4.4: other slot kinds (perks) apply the new loadout here, on spawn and when a mode gives a new loadout.
    if live(issue) then
        if nativeReissue ~= nil then PW.Notify("PW_LoadoutGiven", ply, applied, nativeReissue)
        else PW.Notify("PW_LoadoutGiven", ply, applied) end
    end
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
