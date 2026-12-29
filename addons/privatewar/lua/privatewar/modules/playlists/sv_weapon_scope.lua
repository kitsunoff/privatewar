-- Weapon playlist composition is resolved against the server's current registries, then frozen per accepted match.
local lib = assert(PW.Playlist)

---@param kind string
---@param id string
---@return boolean
local function nextEnabled(kind, id)
    local enable = PW.Enable
    local name = enable ~= nil and enable.ConVarName(kind, id) or nil
    local flag = name ~= nil and GetConVar(name) or nil
    return flag == nil or flag:GetBool()
end

function lib._RequirementProblem(entry)
    if not nextEnabled("playlists", entry.id) then return "Playlist is disabled for the next match" end
    local ids = entry.RequiredModules
    if ids == nil then return nil end
    local declared = { Dependencies = { modules = ids } }
    local snapshot, reason = assert(PW.Match)._CheckDependencies(declared, PW.Registries or {})
    if snapshot == nil then return reason end
    for _, id in ipairs(ids) do
        if not nextEnabled("modules", id) then return "Required module disabled for the next match: " .. id end
    end
    if lib._AdmissionSettings(entry) == nil then return "Required match settings unavailable" end
end

function lib._WeaponEnableMatches(registries, pendingEnabled, convarReason)
    for _, kind in ipairs({ "weapons", "weapon_adapters" }) do
        local registry = registries[kind]
        if registry == nil then return false end
        for _, entry in ipairs(registry.GetList()) do
            local id = entry.ClassName
            local reason = registry._DisabledReason(id)
            -- Hard failures are not toggled by _NewMatch and cannot be projected back into the catalog.
            if reason ~= nil and reason ~= convarReason then continue end
            if pendingEnabled(kind, id) ~= (reason == nil) then return false end
        end
    end
    return true
end

---@param class string
---@return string?
local function adapterId(class)
    local adapter = PW.Adapters ~= nil and PW.Adapters.For(class) or nil
    if adapter == nil or not adapter:IsValid() or PW.Call(adapter, "IsAvailable") ~= true then return nil end
    return adapter.ClassName
end

---@return PW.PlaylistWeaponFact[], table<string, string>
local function catalog()
    local loadout = PW.Loadout
    local primary, secondary = loadout.GetSlot("primary"), loadout.GetSlot("secondary")
    ---@type PW.PlaylistWeaponFact[]
    local facts = {}
    ---@type table<string, string>
    local adapters = {}
    for _, entity in ipairs(PW.Weapons.GetEnabledList()) do
        local weapon = entity --[[@as PW.Weapon]]
        local class = weapon.ClassName
        local adapter = adapterId(class)
        local stored = weapons.GetStored(class)
        if adapter == nil then continue end
        if stored == nil or (stored.Spawnable == true and stored.AdminOnly ~= true) then
            local unlocks = PW.Unlocks
            local spec = unlocks ~= nil and unlocks._Spec(weapon.Unlock) or nil
            facts[#facts + 1] = {
                class = class, adapter = adapter, category = weapon.Category or weapon.Kind or "",
                primary = primary ~= nil and loadout._Matches(primary, entity),
                secondary = secondary ~= nil and loadout._Matches(secondary, entity),
                level = spec ~= nil and (spec.level or math.huge) or 0
            }
            adapters[class] = adapter
        end
    end
    return facts, adapters
end

---@param defs any
---@return PW.PlaylistPreset[]?, string?
local function curated(defs)
    if not istable(defs) or #defs ~= 5 or table.Count(defs) ~= 5 then
        return nil, "Classes must give exactly five presets"
    end
    ---@type PW.PlaylistPreset[]
    local result = {}
    for index = 1, 5 do
        local preset = defs[index] --[[@as any]]
        if isstring(preset) then
            preset = PW.Classes ~= nil and PW.Classes.Get(preset) or nil
            if preset == nil or not preset:IsValid() or preset.Hidden == true then
                return nil, "Classes includes an unavailable preset ID"
            end
        end
        if not istable(preset) or not isstring(preset.Name) or #preset.Name == 0 or #preset.Name > 64
            or string.find(preset.Name, "%c") or not utf8.len(preset.Name) or not istable(preset.Loadout) then
            return nil, "Classes includes an invalid preset name or loadout"
        end
        result[index] = { ClassName = "playlist_" .. index, Name = preset.Name, Loadout = table.Copy(preset.Loadout) }
    end
    return result
end

local officialBases = { arc9_only = "arc9", tfa_only = "tfa", mwbase_only = "mwbase" }

---@param entry PW.PlaylistEntry
---@return boolean
local function borrowsLevels(entry)
    local base, selector = officialBases[entry.id], entry.Weapons
    if base == nil or not entry._BorrowPresetLevels or entry.Classes ~= nil or not istable(selector)
        or next(entry.Settings) ~= nil then
        return false
    end
    local fields = selector --[[@as { bases: string[]? }]]
    local bases = fields.bases
    return table.Count(fields) == 1 and bases ~= nil and istable(bases) and table.Count(bases) == 1 and bases[1] == base
end

function lib._WeaponPresetItems(scope, loadout, ctx)
    local unlocks = PW.Unlocks
    if unlocks == nil then return not scope.presetLevels end
    for id, value in pairs(loadout) do
        local slot = PW._Loadout.slots[id]
        if slot == nil then return false end
        for _, item in ipairs(PW.Loadout._Items(value) or {}) do
            local def = ctx.lookup(slot.kind, item)
            local req = unlocks._StaticRequirement(def, false)
            local borrowable = scope.presetLevels and slot.kind == "weapons" and def ~= nil
            if borrowable and def ~= nil
                and (unlocks._Price(def) ~= nil or (istable(def.Unlock) and def.Unlock.reward ~= nil)) then
                return false
            end
            if not req.unlocked and not (req.reason == "level" and (borrowable or req.level == 1)) then
                return false
            end
        end
    end
    return true
end

---@param scope PW.PlaylistWeaponScope
---@param ctx PW.LoadoutContext
---@param loadout PW.Loadout
---@return boolean
local function presetFits(scope, ctx, loadout)
    -- There is no global unlock override or generated attachment policy in this slice.
    if loadout.builds ~= nil or lib._WeaponRestriction(scope, PW._Loadout.slots, loadout, scope.current) ~= nil then
        return false
    end
    if loadout.primary == nil and loadout.secondary == nil and loadout.melee == nil then return false end
    if not lib._WeaponPresetItems(scope, loadout, ctx) then return false end
    return (PW.Loadout._Validate(PW._Loadout.slots, loadout, ctx.lookup, ctx))
end

---@param declared any
---@param facts PW.PlaylistWeaponFact[]
---@param members table<string, true>
---@param check PW.PlaylistPresetCheck
---@return PW.PlaylistPreset[]?, string?
local function resolveCurated(declared, facts, members, check)
    if not isfunction(declared) then return curated(declared) end
    ---@type PW.PlaylistWeaponFact[]
    local pool = {}
    for _, weapon in ipairs(facts) do
        if members[weapon.class] then pool[#pool + 1] = table.Copy(weapon) end
    end
    table.sort(pool, function(a, b) return a.class < b.class end)
    local ok, provided = pcall(declared, pool, table.Copy(members), check)
    if not ok then return nil, "Classes resolver failed" end
    return curated(provided)
end

function lib._BuildWeaponScope(entry, mode)
    local registries = PW.Registries or {}
    local modules = registries.modules
    local forFile = PW.Settings._ForFile
    if modules == nil or forFile == nil then return nil, "Weapons requires the loaded module registry and settings" end
    for _, id in ipairs({ "loadout", "weapons_ammo", "playlists" }) do
        local def = modules.Get(id)
        if def == nil or not def:IsValid() or not nextEnabled("modules", id) then
            return nil, "Weapons requires enabled " .. id .. " module"
        end
    end
    if not nextEnabled("playlists", entry.id) then return nil, "Weapon playlist is disabled for the next match" end
    local enable = PW.Enable
    if enable == nil or not lib._WeaponEnableMatches(registries, nextEnabled, enable._Reason) then
        return nil, "Apply pending weapon and adapter enable changes before starting a weapon playlist"
    end
    local facts, adapters = catalog()
    local members, reason = lib._ResolvePool(entry.Weapons, facts)
    if members == nil then return nil, reason end
    local overrides = lib._AdmissionSettings(entry)
    if overrides == nil then return nil, "Weapon playlist settings unavailable" end
    local values = PW.Settings._WithOverrides(forFile(mode), overrides)
    local ctx = PW.Loadout._Context(function(id) return values[id] end, PW.Loadout._RegistryLookup)
    ---@type PW.PlaylistWeaponScope
    local scope = {
        reason = "Not allowed in " .. entry.Name, members = members, presets = {}, presetLevels = borrowsLevels(entry),
        overrides = overrides,
        current = function(class)
            return PW.Loadout._RegistryLookup("weapons", class) ~= nil and adapterId(class) == adapters[class]
        end
    }
    ---@param value PW.Loadout
    local check = function(value) return presetFits(scope, ctx, value) end
    local declared = entry.Classes --[[@as any]]
    ---@type PW.PlaylistPreset[]?
    local presets
    if declared == nil then
        presets, reason = lib._GeneratePresets(members, facts, check)
    else
        ---@param value PW.Loadout
        local function eligible(value)
            local perks = PW.Perks
            return istable(value) and check(value) and (perks == nil or perks._Validate(value) == nil)
        end
        presets, reason = resolveCurated(declared, facts, members, eligible)
        -- Probes are advisory: validate the actual returned copies, including unchecked or changed loadouts.
        for _, preset in ipairs(presets or {}) do
            if not eligible(preset.Loadout) then
                return nil, "Classes includes an ineligible or locked preset"
            end
        end
    end
    if presets == nil then return nil, reason end
    scope.presets = presets
    scope.digest = lib._WeaponFingerprint(scope, adapters)
    if scope.digest == nil then return nil, "Weapon playlist composition exceeds continuation bounds" end
    return scope
end

---@param entry PW.PlaylistEntry
---@param modeId string
---@return PW.PlaylistWeaponScope?, string?
local function prepare(entry, modeId)
    local store = PW._Playlist
    local definition = (store.definitions or {})[entry.id]
    local available = definition ~= nil and definition.IsAvailable or nil
    if available ~= nil then
        if not isfunction(available) then return nil, "IsAvailable must be a function" end
        local ok, result, reason = pcall(available, definition)
        if not ok or result ~= true then
            return nil, ok and isstring(reason) and reason or "IsAvailable refused: check required installed content"
        end
    end
    local registry = (PW.Registries or {}).modes
    -- The legacy field also held the old production builder, so it cannot be treated as a test injection.
    return (store.injectedWeaponScope or lib._BuildWeaponScope)(entry, registry ~= nil and registry.Get(modeId) or nil)
end

---@param store PW.PlaylistStore
---@param mode string
---@param maps string[]
---@return table<string, true>
local function fittingMaps(store, mode, maps)
    ---@type table<string, true>
    local fits = {}
    for _, map in ipairs(maps) do if store.fits(mode, map) then fits[map] = true end end
    return fits
end

function lib._WeaponsAvailable(entry)
    local store = PW._Playlist
    store.weaponProblems = store.weaponProblems or {}
    store.weaponTargets = store.weaponTargets or {}
    ---@type PW.PlaylistWeaponTargets
    local prepared = { modes = {}, maps = table.Copy(entry.Maps or store.pool()), byMode = {} }
    store.weaponTargets[entry.id] = prepared
    ---@type string?
    local reason
    local modes = table.GetKeys(entry.Modes) --[[@as string[] ]]
    table.sort(modes)
    for _, mode in ipairs(modes) do
        local maps = fittingMaps(store, mode, prepared.maps)
        if next(maps) == nil then continue end
        local scope, problem = prepare(entry, mode)
        reason = reason or problem
        if scope == nil then continue end
        prepared.modes[mode], prepared.byMode[mode] = entry.Modes[mode], { scope = scope, maps = maps }
    end
    if next(prepared.byMode) ~= nil then
        store.weaponProblems[entry.id] = nil
        return true
    end
    reason = reason or "weapon playlist has no eligible mode on any installed map"
    if store.weaponProblems[entry.id] ~= reason then store.log("playlist " .. entry.id .. ": " .. reason) end
    store.weaponProblems[entry.id] = reason
    return false
end

function lib._EligibleModes(entry)
    if entry.Weapons == nil then return entry.Modes, entry.Maps end
    local prepared = (PW._Playlist.weaponTargets or {})[entry.id]
    if prepared == nil then return {}, {} end
    return prepared.modes, prepared.maps
end

function lib._WeaponTarget(entry, mode, map)
    if entry.Weapons == nil then return nil end
    local prepared = (PW._Playlist.weaponTargets or {})[entry.id]
    local target = prepared ~= nil and prepared.byMode[mode] or nil
    if target ~= nil and target.maps[map] then return target.scope end
end

function lib._CheckWeaponStart(mode, map)
    local store = PW._Playlist
    local attempt = store.attempt or store.restoreAttempt
    local id = attempt ~= nil and attempt.id or (store.phase() == "VOTE" and store.getActive() or "")
    if id == "" then return true end
    if attempt ~= nil and (attempt.mode ~= mode or attempt.map ~= map) then
        return false, "Playlist start target changed"
    end
    local entry = lib.Get(id)
    if entry == nil then return false, "Selected playlist is no longer available" end
    local problem = lib._RequirementProblem(entry)
    if problem ~= nil then return false, problem end
    local changer = PW.MapChange
    if entry.RequiredModules ~= nil and (changer == nil or changer._PolicyVersion ~= 3)
        and map ~= (changer ~= nil and PW._MapChange.map() or game.GetMap()) then
        return false, "Reload the map before starting this playlist on another map"
    end
    local admission = lib._CheckAdmission(entry, mode, map)
    if admission == nil then return false, "Accepted playlist settings or requirements changed" end
    if entry.Weapons == nil then
        if store.restoreAttempt ~= nil and store.restoreAttempt.restoreDigest ~= nil then
            return false, "Accepted weapon playlist is no longer restricted"
        end
        return true, nil, nil, admission
    end
    if entry.Modes[mode] == nil then
        return false, "Weapon playlist start target changed"
    end
    if (changer == nil or changer._WeaponVersion ~= 2)
        and map ~= (changer ~= nil and PW._MapChange.map() or game.GetMap()) then
        return false, "Reload the map before starting a weapon playlist on another map"
    end
    if store.restoreAttempt ~= nil then
        if store.restoreAttempt.restoreDigest == nil then return false, "Accepted playlist became restricted" end
        if (entry.Maps ~= nil and not table.HasValue(entry.Maps, map)) or not store.fits(mode, map) then
            return false, "Accepted weapon playlist target is no longer available"
        end
        local scope, reason = prepare(entry, mode)
        if scope == nil then return false, reason or "Weapon playlist composition unavailable" end
        if scope.digest ~= store.restoreAttempt.restoreDigest then return false, "Accepted weapon playlist changed" end
        return true, nil, scope, admission
    end
    local scope = lib._WeaponTarget(entry, mode, map)
    if scope == nil then return false, "Weapon playlist target is no longer available" end
    return true, nil, scope, admission
end

function lib._WeaponScope()
    local store = PW._Playlist
    local phase = store.phase()
    if phase ~= "PREMATCH" and phase ~= "LIVE" then return nil end
    return store.activeWeapons or (store.pendingAttempt ~= nil and store.pendingAttempt.weapons or nil)
end

function lib._BorrowScopeLive(scope)
    return PW.Match ~= nil and PW.Match.GetAbortReason() == nil and PW._Playlist.phase() == "LIVE"
        and lib._WeaponScope() == scope
end

function lib._CanPickupWeapon(class, ply, grenade, presetAccessOnly)
    local scope = lib._WeaponScope()
    ---@type PW.PlaylistWeaponScope?, string?, boolean?
    local grant, source, loan
    if ply ~= nil then grant, source, loan = PW.Loadout._GivingScopedWeapon(ply, class) end
    if presetAccessOnly and grant == nil and (scope == nil or not scope.presetLevels) then return nil end
    -- Only a synchronous grant to this actor can stand in for a member. Never translate a world pickup.
    local original = source or class
    local member = scope ~= nil and scope.members[original] and scope.current(original)
    if source ~= nil then
        if not member or ply == nil or not IsValid(ply) or not ply:IsBot() then return false end
        if not loan and (PW.Unlocks == nil or not PW.Unlocks.IsUnlocked(ply, "weapons", original)) then return false end
    end
    if grant ~= nil and (grant ~= scope or not lib._BorrowScopeLive(grant)) then return false end
    if scope == nil then return nil end
    if member then
        if not scope.presetLevels or loan or source ~= nil then return nil end
        if ply ~= nil and PW.Unlocks ~= nil and PW.Unlocks.IsUnlocked(ply, "weapons", class) then return nil end
        return false
    end
    local equipment = PW.Equipment
    if grenade == true and ply ~= nil and equipment ~= nil and equipment._IsGrantingWeapon ~= nil
        and equipment._IsGrantingWeapon(ply, class) then return nil end
    return false
end

function lib._WeaponPhase(phase, previous)
    local store = PW._Playlist
    if phase == "PREMATCH" then
        if previous == "PREMATCH" then return end -- readiness countdown is a self-transition
        store.activeWeapons = store.pendingAttempt ~= nil and store.pendingAttempt.weapons or nil
    elseif phase ~= "LIVE" then
        store.activeWeapons = nil
        if phase == "LOBBY" then store.restoreAttempt = nil end
    end
end
