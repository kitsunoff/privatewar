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

---@param id string
---@return PW.SettingValues
local function admissionSettings(id)
    local entry = lib.Get(id)
    local values = entry ~= nil and entry.Weapons == nil and entry.Settings or {}
    local overrides = assert(validated(id, values, false))
    if values[difficulty] == nil then overrides[difficulty] = "veteran" end
    return overrides
end

function lib._AcceptStart(mode, map, weaponsScope)
    local st = PW._Playlist
    local attempt = st.attempt or st.restoreAttempt
    if attempt == nil and (st.restoring or st.phase() == "VOTE") and lib.GetActive() ~= "" then
        attempt = { id = lib.GetActive(), mode = mode, map = map }
    end
    st.restoring, st.restoreAttempt = nil, nil
    st.activeWeapons, st.pendingAttempt, st.matchId = nil, nil, nil
    if attempt == nil or attempt.mode ~= mode or attempt.map ~= map then return end
    attempt.accepted = true
    st.matchId = attempt.id
    local overrides = attempt.overrides or admissionSettings(attempt.id)
    st.pendingAttempt = table.Copy(attempt)
    st.pendingAttempt.overrides = table.Copy(overrides)
    st.pendingAttempt.weapons = weaponsScope ~= nil and weaponsScope.presetLevels
        and table.Copy(weaponsScope) or weaponsScope
    return overrides
end

function lib._PendingStart(mode, map)
    local attempt = PW._Playlist.pendingAttempt
    if attempt ~= nil and attempt.mode == mode and attempt.map == map then
        -- A pre-fingerprint acceptance retained by hot reload must use the restricted schema and be refused.
        local digest = attempt.weapons ~= nil and (attempt.weapons.digest or "") or nil
        return attempt.id, digest, attempt.overrides ~= nil and table.Copy(attempt.overrides) or nil
    end
end

function lib._RestoreStart(id, mode, map, digest, overrides)
    if not isstring(id) or #id > 64 then return false end
    local entry = lib.Get(id)
    if entry == nil or (mode ~= nil and entry.Modes[mode] == nil) then return false end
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
        if digest ~= nil and (overrides[difficulty] ~= "veteran" or table.Count(overrides) ~= 1) then return false end
        local checked = validated(id, overrides, true)
        if checked == nil then return false end
        accepted = checked
    end
    st.restoreAttempt = mode ~= nil and map ~= nil and { id = id, mode = mode, map = map,
        restoreDigest = digest, overrides = accepted } or nil
    st.setActive(id)
    st.selectedId, st.selectedActive, st.retained = nil, false, false
    st.pendingAttempt = nil
    st.restoring = true
    return true
end
