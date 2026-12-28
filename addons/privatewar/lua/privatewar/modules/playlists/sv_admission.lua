-- Accepted playlist data belongs to one target. Never use a lobby selection as a match authorization.
local lib = assert(PW.Playlist)
local difficulty = "bots.difficulty"

-- PW_MatchEnd is dispatched before leaving LIVE. Selection changes affect only the next match.
function lib.GetMatchId()
    local st = PW._Playlist
    local phase = st.phase()
    if phase == "PREMATCH" or phase == "LIVE" then return st.matchId or "" end
    return ""
end

-- Startup already normalized authored Settings. Recheck against current schemas after reload; a malformed
-- continuation must fail closed rather than quietly starting a different match.
---@param id string
---@param values PW.SettingValues
---@param restoring boolean
---@return PW.SettingValues?
local function validated(id, values, restoring)
    local index = PW.Settings._CurrentIndex()
    ---@type PW.SettingValues
    local result = {}
    for key, value in pairs(values) do
        local def = index[key]
        if def ~= nil and def.scope == "match" then
            local ok, stored = PW.Settings._Validate(def, value)
            if ok then result[key] = stored end
        elseif def == nil and key == difficulty and value == "veteran" then
            -- The optional bots module may be absent. Core applies only keys present in its match schema.
            result[key] = value
        end
        if result[key] == nil then
            if restoring then return nil end
            PW._Playlist.log("playlist " .. id .. ": setting " .. tostring(key) .. " not applied: invalid match value")
        end
    end
    return result
end

function lib._AdmissionSettings(entry)
    local values = entry.Settings
    local strict = entry.RequiredModules ~= nil or entry.Weapons ~= nil
    local overrides = validated(entry.id, values, strict)
    if overrides == nil then return nil end
    if strict then
        local index = PW.Settings._CurrentIndex()
        for key, value in pairs(values) do
            if entry.Weapons ~= nil and not lib._WeaponSetting(key, index[key]) then return nil end
            if not istable(value) and overrides[key] ~= value then return nil end
        end
    end
    if values[difficulty] == nil then overrides[difficulty] = "veteran" end
    return overrides
end

-- Canonical arrays avoid relying on JSON object iteration order (including set settings).
---@param attempt PW.PlaylistAttempt
---@param digest string?
---@return string?
local function policy(attempt, digest)
    if attempt.required == nil then return nil end
    local values = assert(attempt.overrides)
    local keys = table.GetKeys(values) --[[@as string[] ]]
    table.sort(keys)
    local data = { attempt.id, attempt.mode, attempt.map, digest or "", attempt.required } --[[@as any[] ]]
    for _, key in ipairs(keys) do
        local value = values[key]
        if istable(value) then
            value = table.GetKeys(value)
            table.sort(value)
        end
        data[#data + 1] = { key, value }
    end
    return util.SHA256(util.TableToJSON(data))
end

-- Recheck a continuation after a readiness wait. Capture data before entering any phase or map-change callbacks.
function lib._CheckAdmission(entry, mode, map)
    local restored = PW._Playlist.restoreAttempt
    if restored ~= nil and (restored.restorePolicy ~= nil) ~= (entry.RequiredModules ~= nil) then return nil end
    if restored ~= nil and restored.restorePolicy == nil then return restored end
    local values = lib._AdmissionSettings(entry)
    if values == nil then return nil end
    local admission = { id = entry.id, mode = mode, map = map, overrides = values,
        required = entry.RequiredModules ~= nil and table.Copy(entry.RequiredModules) or nil }
    if restored == nil then return admission end
    if policy(admission, restored.restoreDigest) ~= restored.restorePolicy
        or policy(restored, restored.restoreDigest) ~= restored.restorePolicy then return nil end
    return restored
end

function lib._AcceptStart(mode, map, weaponsScope, checked)
    local st = PW._Playlist
    local attempt = checked or st.attempt or st.restoreAttempt
    if attempt == nil and (st.restoring or st.phase() == "VOTE") and lib.GetActive() ~= "" then
        attempt = { id = lib.GetActive(), mode = mode, map = map }
    end
    st.restoring, st.restoreAttempt = nil, nil
    st.activeWeapons, st.pendingAttempt, st.matchId = nil, nil, nil
    if attempt == nil or attempt.mode ~= mode or attempt.map ~= map then return end
    if attempt.overrides == nil then
        local entry = lib.Get(attempt.id)
        if entry == nil then return end
        local resolved = lib._CheckAdmission(entry, mode, map)
        if resolved == nil then return end
        attempt = resolved
    end
    if st.attempt ~= nil then st.attempt.accepted = true end
    st.matchId = attempt.id
    local overrides = weaponsScope ~= nil and weaponsScope.overrides or attempt.overrides
    st.pendingAttempt = table.Copy(attempt)
    st.pendingAttempt.overrides = table.Copy(assert(overrides))
    st.pendingAttempt.weapons = weaponsScope ~= nil and weaponsScope.presetLevels
        and table.Copy(weaponsScope) or weaponsScope
    return overrides, attempt.required
end

function lib._PendingStart(mode, map)
    local attempt = PW._Playlist.pendingAttempt
    if attempt ~= nil and attempt.mode == mode and attempt.map == map then
        -- A pre-fingerprint acceptance retained by hot reload must use the restricted schema and be refused.
        local digest = attempt.weapons ~= nil and (attempt.weapons.digest or "") or nil
        local overrides = attempt.overrides ~= nil and table.Copy(attempt.overrides) or nil
        return attempt.id, digest, overrides, policy(attempt, digest)
    end
end

---@param digest string?
---@param overrides PW.SettingValues
---@return boolean
local function legacySettings(digest, overrides)
    if digest ~= nil then return overrides[difficulty] == "veteran" and table.Count(overrides) == 1 end
    local index = PW.Settings._CurrentIndex()
    for key in pairs(overrides) do if lib._WeaponSetting(key, index[key]) then return false end end
    return true
end

function lib._RestoreStart(id, mode, map, digest, overrides, fingerprint)
    if not isstring(id) or #id > 64 then return false end
    local entry = lib.Get(id)
    if entry == nil or (mode ~= nil and entry.Modes[mode] == nil) then return false end
    if lib._RequirementProblem(entry) ~= nil then return false end
    if (entry.RequiredModules ~= nil) ~= (fingerprint ~= nil) then return false end
    if map ~= nil and entry.Maps ~= nil and not table.HasValue(entry.Maps, map) then return false end
    local st = PW._Playlist
    if entry.Weapons ~= nil then
        if digest == nil or mode == nil or map == nil or not st.fits(mode, map) then return false end
    elseif digest ~= nil then
        return false -- a restricted attempt may not turn into an unrestricted match
    end
    -- Legacy ordinary files already mixed explicit values into settings. Never guess them from today's entry.
    local accepted = digest ~= nil and { [difficulty] = "veteran" } or {}
    if overrides ~= nil then
        if not istable(overrides) or overrides[difficulty] == nil then return false end
        if fingerprint == nil and not legacySettings(digest, overrides) then return false end
        local checked = validated(id, overrides, true)
        if checked == nil then return false end
        for key, value in pairs(overrides) do
            if fingerprint ~= nil and not istable(value) and checked[key] ~= value then return false end
        end
        accepted = checked
    end
    ---@type PW.PlaylistAttempt?
    local attempt = mode ~= nil and map ~= nil and { id = id, mode = mode, map = map,
        restoreDigest = digest, restorePolicy = fingerprint, overrides = accepted,
        required = entry.RequiredModules ~= nil and table.Copy(entry.RequiredModules) or nil } or nil
    if fingerprint ~= nil then
        if attempt == nil or overrides == nil or policy(attempt, digest) ~= fingerprint then return false end
        attempt.overrides = lib._AdmissionSettings(entry)
        if attempt.overrides == nil or policy(attempt, digest) ~= fingerprint then return false end
        attempt.overrides = accepted
    end
    st.restoreAttempt = attempt
    st.setActive(id)
    st.selectedId, st.selectedActive, st.retained = nil, false, false
    st.pendingAttempt = nil
    st.restoring = true
    return true
end
