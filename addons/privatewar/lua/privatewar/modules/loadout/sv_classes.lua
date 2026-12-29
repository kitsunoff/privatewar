-- Classes, server glue (T-4.7; 05-loadout.md d.12, d.13). Thin wrappers around the pure part (sh_classes*.lua):
--   pw_loadout_classes (client -> server, PW.Net.Receive: any player, 0.5 per s, ClassesMaxBytes): the player's
--     custom classes, sent on join. Kept as sent (at most loadout.classes of them) and repaired on every use.
--   pw_loadout_pick (client -> server, PW.Net.Receive: any player, 4 per s, 64 bytes): a class ref to use.
--   pw_loadout_class_state (server -> client): presets and custom classes, each repaired under the current match
--     settings with its availability and reason, and the ref in use. Sent after an upload, a pick and a phase
--     change (the match settings may have changed).
-- An available pick becomes the player's class (PW.Loadout.SetClass) and applies at the next spawn through
-- Resolve. When the settings make the picked class unavailable, the pick is kept (shown N/A) and the player gets
-- the default loadout for that match. Engine calls (net, settings) are store fields, so tests inject them.

---A file-local class: methods of the global MODULE defined in two files are reported as duplicates.
---@class PW.LoadoutModuleServer : PW.Module
local module = MODULE --[[@as PW.LoadoutModuleServer]]

local lib = PW.Loadout --[[@as PW.LoadoutLib]]

util.AddNetworkString("pw_loadout_class_state")

---@return integer
local function maxClasses()
    local value = PW.Setting("loadout.classes")
    return isnumber(value) and math.floor(value --[[@as number]]) or 10
end

---@param ply Player
---@param state PW.LoadoutClassState
local function sendState(ply, state)
    net.Start("pw_loadout_class_state")
    lib._EncodeClassState(state, lib._NetWriter())
    net.Send(ply)
end

function lib._NewClassStore(opts)
    opts = opts or {}
    return {
        uploads = setmetatable({}, { __mode = "k" }),
        picks = setmetatable({}, { __mode = "k" }),
        notInstalled = setmetatable({}, { __mode = "k" }),
        borrowed = setmetatable({}, { __mode = "k" }),
        read = opts.read or function() return lib._DecodeClasses(lib._NetReader(), maxClasses()) end,
        readPick = opts.readPick or function() return net.ReadString() end,
        send = opts.send or sendState,
        -- T-4.8: the live context also carries the adapter's save-time checks (sv_gunsmith.lua).
        context = opts.context or function() return lib._GunsmithContext(lib._LiveContext(lib._RegistryLookup)) end
    }
end

do -- a reload keeps the uploads and picks, the functions are new
    local previous = rawget(PW, "_LoadoutClasses") --[[@as PW.LoadoutClassStore?]]
    local store = lib._NewClassStore()
    if previous ~= nil then
        store.uploads, store.picks = previous.uploads, previous.picks
        store.notInstalled = previous.notInstalled or store.notInstalled
        store.borrowed = previous.borrowed or store.borrowed
        store.scope, store.scopedPicks = previous.scope, previous.scopedPicks
        store.scopedApplied, store.scopedNotInstalled = previous.scopedApplied, previous.scopedNotInstalled
    end
    PW._LoadoutClasses = store
end

---@return PW.ClassPreset[]
local function presets()
    local registry = rawget(PW, "Classes") --[[@as PW.Registry?]]
    if registry == nil then return {} end
    return registry.GetEnabledList() --[[@as PW.ClassPreset[] ]]
end

---@param ply Player
---@param ref string
---@param raw PW.Loadout
---@param ctx PW.LoadoutContext
---@return PW.LoadoutClassStatus
local function statusOf(ply, ref, raw, ctx)
    local restriction = lib._PlaylistRestriction(raw)
    if restriction ~= nil then
        return { loadout = table.Copy(raw), removed = {}, available = false, reason = restriction }
    end
    local slots = PW._Loadout.slots
    -- T-4.8: options that did not stick on the live weapon are dropped from this class first.
    local store = PW._LoadoutClasses
    local dropsByPlayer = store.scope ~= nil and assert(store.scopedNotInstalled) or store.notInstalled
    local drops = (dropsByPlayer[ply] or {})[ref]
    local loadout, notInstalled = lib._DropOptions(raw, drops, "not installed")
    local status = lib._ClassStatus(slots, loadout, ctx, function(value)
        local ok, err = lib._Validate(slots, value, ctx.lookup, ctx)
        if not ok then return false, err end
        return lib._AskValidate(ply, value)
    end)
    for _, line in ipairs(status.removed) do notInstalled[#notInstalled + 1] = line end
    status.removed = notInstalled
    return status
end

---@param ref string
---@param name string
---@param status PW.LoadoutClassStatus
---@return PW.LoadoutClassEntry
local function entryOf(ref, name, status)
    return {
        ref = ref, name = name, loadout = status.loadout, removed = status.removed,
        available = status.available, reason = status.reason
    }
end

---The context of one player: the match rules plus the unlock checks of the progression module, when it exists.
---@param ply Player
---@return PW.LoadoutContext
local function contextFor(ply)
    local ctx = PW._LoadoutClasses.context()
    local progression = rawget(PW, "Progression") --[[@as PW.ProgressionLib?]]
    local unlocks = PW.Unlocks
    if progression == nil or unlocks == nil then return ctx end
    ctx.isUnlocked = function(kind, id) return (unlocks.IsUnlocked(ply, kind, id)) end
    ctx.requirement = function(kind, id) return unlocks.Requirement(ply, kind, id) end
    ctx.lockedOptions = function(weaponId, build) return progression.LockedOptions(ply, weaponId, build) end
    ctx.entitledOption = function(weaponId, option) return progression._EntitledOptionOf(ply, weaponId, option) end
    -- T-4.8: the progression count limit is the weapon level; the match cap (with wildcards) is checked apart.
    ctx.attachmentLimit = function(weaponId)
        if PW.Setting("progression.unlockall") == true or lib._RegistryLookup("weapons", weaponId) == nil then
            return nil
        end
        return progression.GetWeaponLevel(ply, weaponId)
    end
    return ctx
end

---@return PW.PlaylistWeaponScope?
local function weaponScope()
    local playlist = PW.Playlist
    return playlist ~= nil and playlist._WeaponScope ~= nil and playlist._WeaponScope() or nil
end

---@param scope PW.PlaylistWeaponScope?
---@return table<any, string>
local function picksOf(scope)
    local store = PW._LoadoutClasses
    if store.scope ~= scope then
        store.scope = scope
        store.scopedPicks, store.scopedNotInstalled, store.scopedApplied = nil, nil, nil
    end
    if scope == nil then return store.picks end
    -- An in-flight scope may survive reload without the repair fields introduced later.
    store.scopedPicks = store.scopedPicks or setmetatable({}, { __mode = "k" })
    store.scopedNotInstalled = store.scopedNotInstalled or setmetatable({}, { __mode = "k" })
    store.scopedApplied = store.scopedApplied or setmetatable({}, { __mode = "k" })
    return store.scopedPicks
end

---@param entries PW.LoadoutClassEntry[]
---@param selected string?
---@return string
local function scopedSelection(entries, selected)
    for _, entry in ipairs(entries) do
        if entry.ref == selected and entry.available then return entry.ref end
    end
    for _, entry in ipairs(entries) do
        if entry.available and lib._ParseRef(entry.ref) == "playlist" then return entry.ref end
    end
    return ""
end

function lib.ClassState(ply)
    local store = PW._LoadoutClasses
    local scope = weaponScope()
    local picks = picksOf(scope)
    local ctx = contextFor(ply)
    ---@type PW.LoadoutClassEntry[]
    local entries = {}
    for index, class in ipairs(store.uploads[ply] or {}) do
        local ref = "custom:" .. index
        entries[#entries + 1] = entryOf(ref, class.name, statusOf(ply, ref, class.loadout, ctx))
    end
    if scope ~= nil then
        for _, preset in ipairs(scope.presets) do
            local ref = "playlist:" .. preset.ClassName
            local status = scope.presetLevels and lib._BorrowedPreset(ply, scope, preset)
                or statusOf(ply, ref, preset.Loadout, ctx)
            if #status.removed > 0 and status.available then
                status.available, status.reason = false, "Playlist preset no longer meets class requirements"
            end
            entries[#entries + 1] = entryOf(ref, preset.Name, status)
        end
        return lib.HumanClassState({ selected = scopedSelection(entries, picks[ply]), entries = entries })
    end
    for _, preset in ipairs(presets()) do
        -- Hidden technical definitions are not human classes to repair, invalidate or offer for selection.
        if preset.Hidden ~= true then
            entries[#entries + 1] = entryOf("preset:" .. preset.ClassName, preset.Name,
                statusOf(ply, "preset:" .. preset.ClassName, preset.Loadout, ctx))
        end
    end
    return lib.HumanClassState({ selected = picks[ply] or "", entries = entries })
end

---@param ref? string
---@return boolean
local function hiddenPick(ref)
    local source, id = lib._ParseRef(ref)
    if source ~= "preset" then return false end
    local registry = rawget(PW, "Classes") --[[@as PW.Registry?]]
    local preset = registry ~= nil and registry.Get(id --[[@as string]]) or nil
    return preset ~= nil and preset.Hidden == true
end

---@param ply Player
local function sanitizePick(ply)
    if not hiddenPick(PW._LoadoutClasses.picks[ply]) then return end
    PW._LoadoutClasses.picks[ply] = nil
    lib.SetClass(ply, nil) -- the existing default fallback; custom slot contents and mode overrides are untouched
end

---@param state PW.LoadoutClassState
---@param ref string
---@return PW.LoadoutClassEntry?
local function findEntry(state, ref)
    for _, entry in ipairs(state.entries) do
        if entry.ref == ref then return entry end
    end
    return nil
end

---@type table<Player, PW.Loadout>
local latestBorrow = setmetatable({}, { __mode = "kv" }) -- reload invalidates existing grants, not their history

---@param ply Player
---@param scope PW.PlaylistWeaponScope
---@param ref string
---@param loadout PW.Loadout
---@return PW.Loadout
local function borrow(ply, scope, ref, loadout)
    PW._LoadoutClasses.borrowed[loadout] = { ply = ply, scope = scope, ref = ref }
    latestBorrow[ply] = loadout
    return loadout
end

---@param ply Player
---@param scope PW.PlaylistWeaponScope
---@return PW.Loadout?
local function resolveBot(ply, scope)
    local chosen = lib.GetClass(ply)
    if not scope.presetLevels then
        if chosen ~= nil and lib.Validate(ply, chosen) then return chosen end
        for _, preset in ipairs(scope.presets) do
            local candidate = table.Copy(preset.Loadout)
            if lib.Validate(ply, candidate) then return candidate end
        end
        return nil
    end
    local selected = picksOf(scope)[ply]
    for _, preset in ipairs(scope.presets) do
        if selected ~= "playlist:" .. preset.ClassName then continue end
        local status = lib._BorrowedPreset(ply, scope, preset)
        if status.available then return borrow(ply, scope, selected, status.loadout) end
    end
    if chosen ~= nil and lib._ScopedRawAvailable(ply, chosen) then return chosen end
    for _, preset in ipairs(scope.presets) do
        local status = lib._BorrowedPreset(ply, scope, preset)
        if status.available then return borrow(ply, scope, "playlist:" .. preset.ClassName, status.loadout) end
    end
end

function lib._SelectBotPreset(ply, scope, ref)
    if scope ~= nil and scope.presetLevels and scope == weaponScope() then
        picksOf(scope)[ply], latestBorrow[ply] = ref, nil
    end
end

function lib._ResolvePlaylistClass(ply)
    local scope = weaponScope()
    if scope == nil then return nil end
    if ply:IsBot() then return resolveBot(ply, scope) or {} end
    local state = lib.ClassState(ply)
    local entry = findEntry(state, state.selected)
    local applied = assert(PW._LoadoutClasses.scopedApplied)
    applied[ply] = entry ~= nil and entry.available and { ref = entry.ref, loadout = entry.loadout } or nil
    if entry == nil or not entry.available then return {} end -- no foreign ordinary fallback
    if scope.presetLevels and lib._ParseRef(entry.ref) == "playlist" then
        return borrow(ply, scope, entry.ref, entry.loadout)
    end
    return entry.loadout
end

function lib._RepairTarget(ply, loadout)
    local store = PW._LoadoutClasses
    local scope = weaponScope()
    if scope ~= nil then
        picksOf(scope)
        local applied = assert(store.scopedApplied)[ply]
        if applied ~= nil and applied.loadout == loadout then
            return applied.ref, assert(store.scopedNotInstalled)
        end
    elseif lib.GetClass(ply) == loadout then
        return store.picks[ply], store.notInstalled
    end
end

function lib.RefreshClasses(ply)
    local store = PW._LoadoutClasses
    local scope = weaponScope()
    if scope == nil then sanitizePick(ply) end
    local state = lib.ClassState(ply)
    if scope == nil and store.picks[ply] ~= nil then
        local entry = findEntry(state, state.selected)
        lib.SetClass(ply, entry ~= nil and entry.available and entry.loadout or nil)
    end
    store.send(ply, state)
    return state
end

---@param a any
---@param b any
---@param slotAliases? boolean compare ordinary slot ids as lists, never attachment builds or preset proofs
---@return boolean
local function sameData(a, b, slotAliases)
    if a == b then return true end
    if not istable(a) or not istable(b) or table.Count(a) ~= table.Count(b) then return false end
    local left, right = a --[[@as table<any, any>]], b --[[@as table<any, any>]]
    for key, value in pairs(left) do
        local other = right[key]
        if slotAliases and key ~= "builds" then value, other = lib._Items(value), lib._Items(other) end
        if not sameData(value, other) then return false end
    end
    return true
end

function lib._BorrowedPreset(ply, scope, preset)
    local loadout = table.Copy(preset.Loadout) -- validation hooks never receive the canonical preset
    local ctx, playlist = contextFor(ply), assert(PW.Playlist)
    local reason = lib._PlaylistRestriction(loadout)
    local valid = reason == nil and loadout.builds == nil and playlist._WeaponPresetItems(scope, loadout, ctx)
    if valid and ctx.requirement ~= nil then
        for slotId, id in pairs(loadout --[[@as table<string, any>]]) do
            local slot = PW._Loadout.slots[slotId]
            if slot == nil or slot.kind ~= "weapons" or not isstring(id) then valid = false break end
            local req = ctx.requirement("weapons", id --[[@as string]])
            if not req.unlocked and req.reason ~= "level" then valid = false break end
        end
    end
    if valid then valid, reason = lib._Validate(PW._Loadout.slots, loadout, ctx.lookup, ctx) end
    if valid then valid, reason = lib._AskValidate(ply, loadout) end
    valid = valid and scope == weaponScope() and sameData(loadout, preset.Loadout)
        and lib._PlaylistRestriction(loadout) == nil
    return { loadout = table.Copy(preset.Loadout), removed = {}, available = valid,
        reason = not valid and (reason or "Playlist preset no longer meets class requirements") or nil }
end

function lib._ScopedRawAvailable(ply, loadout)
    if next(loadout) == nil then return true end -- an empty fallback must still strip weapons
    picksOf(weaponScope())
    local ctx = contextFor(ply)
    local status = statusOf(ply, "", loadout, ctx)
    return status.available and #status.removed == 0 and sameData(status.loadout, loadout, true)
        and lib._PlaylistRestriction(loadout) == nil
end

function lib._AuthorizeScopedGive(ply, loadout)
    local scope = weaponScope()
    local ticket = PW._LoadoutClasses.borrowed[loadout]
    if ticket == nil then
        return scope == nil or not scope.presetLevels or lib._ScopedRawAvailable(ply, loadout)
    end
    if scope == nil or scope ~= ticket.scope or ticket.ply ~= ply or latestBorrow[ply] ~= loadout then return false end
    if not assert(PW.Playlist)._BorrowScopeLive(scope) then return false end
    for _, preset in ipairs(scope.presets) do
        if ticket.ref == "playlist:" .. preset.ClassName and sameData(loadout, preset.Loadout) then
            local status = lib._BorrowedPreset(ply, scope, preset)
            return status.available and latestBorrow[ply] == loadout and sameData(loadout, status.loadout), scope
        end
    end
    return false
end

-- A copied preset is never a loan. Recheck the original ticket after external calls and require the
-- unchanged snapshot we are about to issue. Ordinary restricted classes must pass without repairs.
function lib._ScopedBotAllowed(ply, scope, snapshot, ticket)
    local playlist = assert(PW.Playlist)
    if not playlist._BorrowScopeLive(scope) or not IsValid(ply) or not ply:IsBot() then return false end
    if ticket ~= nil then
        local allowed, loan = lib._AuthorizeScopedGive(ply, ticket)
        if not allowed or loan ~= scope or not sameData(ticket, snapshot) then return false end
    elseif not lib._ScopedRawAvailable(ply, snapshot) then
        return false
    end
    return playlist._BorrowScopeLive(scope)
end

---@param selected PW.LoadoutClass
---@param classes PW.LoadoutClass[]
---@return integer?
local function uniqueIndex(selected, classes)
    ---@type integer?
    local found
    for index, class in ipairs(classes) do
        if sameData(selected, class) then
            if found ~= nil then return nil end
            found = index
        end
    end
    return found
end

---@param ply Player
---@param kept PW.LoadoutClass[]
local function preserveNormalPick(ply, kept)
    local store = PW._LoadoutClasses
    local source, index = lib._ParseRef(store.picks[ply])
    local previous = store.uploads[ply]
    if source ~= "custom" or previous == nil or #kept >= #previous then return end
    local selected = previous[index --[[@as integer]]]
    local nextIndex = selected ~= nil and uniqueIndex(selected, previous) ~= nil and uniqueIndex(selected, kept) or nil
    store.picks[ply] = nextIndex ~= nil and ("custom:" .. nextIndex) or nil
    if nextIndex == nil then lib.SetClass(ply, nil) end
end

function lib._OnClasses(ply, classes)
    ---@type PW.LoadoutClass[]
    local kept = {}
    for index = 1, math.min(#classes, maxClasses()) do kept[index] = classes[index] end
    local store = PW._LoadoutClasses
    local scope = weaponScope()
    if scope ~= nil then
        preserveNormalPick(ply, kept)
        latestBorrow[ply] = nil
        picksOf(scope)
        assert(store.scopedApplied)[ply] = nil
        assert(store.scopedNotInstalled)[ply] = nil
    end
    store.uploads[ply] = kept
    -- A new upload is a new set of builds: what did not stick before is tried again at the next spawn.
    store.notInstalled[ply] = nil
    return lib.RefreshClasses(ply)
end

function lib._OnPick(ply, ref)
    local store = PW._LoadoutClasses
    local scope = weaponScope()
    if scope == nil then sanitizePick(ply) end
    local state = lib.ClassState(ply)
    local entry = lib._ParseRef(ref) ~= nil and findEntry(state, ref) or nil
    local taken = entry ~= nil and entry.available
    if taken then
        latestBorrow[ply] = nil
        picksOf(scope)[ply] = ref
        state.selected = ref
        if scope == nil then lib.SetClass(ply, (entry --[[@as PW.LoadoutClassEntry]]).loadout) end
    end
    store.send(ply, state)
    return taken
end

function lib._RegisterClassNet(owner)
    PW.Net.Receive("pw_loadout_classes", { who = "any", rate = 0.5, maxLen = lib.ClassesMaxBytes, owner = owner },
        function(ply) lib._OnClasses(ply, PW._LoadoutClasses.read()) end)
    PW.Net.Receive("pw_loadout_pick", { who = "any", rate = 4, maxLen = 64, owner = owner },
        function(ply) lib._OnPick(ply, PW._LoadoutClasses.readPick()) end)
end

lib._RegisterClassNet(module)

---The match settings may change with the phase (the snapshot is taken on entering PREMATCH, dropped in LOBBY):
---every player who uploaded gets the state again, one frame later, after the snapshot.
function module:PW_PhaseChange(phase)
    if phase ~= "PREMATCH" and phase ~= "LIVE" then picksOf(nil) end
    timer.Simple(0, function()
        if not IsValid(module) then return end
        for ply in pairs(PW._LoadoutClasses.uploads) do
            if IsValid(ply) then lib.RefreshClasses(ply) end
        end
    end)
end

---A code reload may hide a previously selected preset. Wait for the complete weapon catalogue before refreshing.
function module:PW_WeaponsLoaded()
    for ply, ref in pairs(PW._LoadoutClasses.picks) do
        if IsValid(ply) and hiddenPick(ref) then lib.RefreshClasses(ply) end
    end
end
