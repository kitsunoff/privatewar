-- One session week, with separate track plans and owner-local progress/file batches.
local lib = assert(PW.Challenges)

function lib._ChallengeHuman(server, ply)
    return server.deps.isPlayer(ply) and not ply:IsBot()
end

function lib._ChallengeParticipant(server, ply)
    return lib._ChallengeHuman(server, ply) and ply:Team() ~= TEAM_SPECTATOR and ply:GetObserverMode() == OBS_MODE_NONE
end

---@param key string
---@param provider PW.ChallengeTrackProvider
---@param index integer
---@return PW.ChallengeTrack
local function selectTrack(key, provider, index)
    local candidates = provider.catalogue()
    local week = lib._Select(index, candidates, provider.options ~= nil and provider.options() or {})
    ---@type table<string, PW.ChallengeTemplate>
    local templates = {}
    for _, candidate in ipairs(candidates) do templates[candidate.template.id] = candidate.template end
    ---@type table<string, PW.ChallengeCombine>
    local modes = {}
    for _, instance in ipairs(week.items) do modes[instance.id] = templates[instance.template].mode end
    return { key = key, week = week, templates = templates, modes = modes, provider = provider,
        source = provider.source, claimPrefix = provider.claimPrefix .. ":" .. week.label,
        plan = lib._ProgressPlan(week, templates, false) }
end

---@param deps PW.ChallengeServerDeps
---@return PW.ChallengeTrackProvider
local function weeklyProvider(deps)
    return { source = "challenge", claimPrefix = "challenge", catalogue = deps.catalogue, options = deps.options }
end

function lib._NewServer(deps)
    local index = lib.WeekIndex(deps.utc())
    local weekly = selectTrack("weekly", weeklyProvider(deps), index)
    ---@type PW.ChallengeServer
    local server = { deps = deps, week = weekly.week, tracks = { weekly = weekly }, providers = {},
        players = {}, serial = 0, roundOpen = false, backwardsLogged = false, weaponFacts = {} }
    lib._ScheduleServer(server)
    return server
end

-- Upgrade in place if the challenges module was reloaded during an older server session.
function lib._RestoreChallengeTracks(server)
    if rawget(server, "tracks") ~= nil then return end
    local provider = weeklyProvider(server.deps)
    local track = selectTrack("weekly", provider, server.week.index)
    track.week = server.week
    track.plan = rawget(server, "plan") --[[@as PW.ChallengeProgressPlan]]
    track.templates = rawget(server, "templates") --[[@as table<string, PW.ChallengeTemplate>]]
    track.modes = rawget(server, "modes") --[[@as table<string, PW.ChallengeCombine>]]
    server.tracks, server.providers = { weekly = track }, {}
end

function lib._ChallengeConnection(server, ply)
    local existing = server.players[ply]
    if existing ~= nil then return existing end
    local plan = server.tracks.weekly.plan
    ---@type PW.ChallengeConnection
    local connection = { progress = lib._NewProgress(plan), dirty = {}, persist = false,
        lifeKills = 0, attachments = {} }
    server.players[ply] = connection
    if server.match ~= nil then
        lib._ResetProgress(plan, connection.progress, "match_start")
        if server.roundOpen then lib._ResetProgress(plan, connection.progress, "round_start") end
    end
    return connection
end

function lib._ChallengeTrackProgress(server, ply, track)
    local connection = lib._ChallengeConnection(server, ply)
    if track.key == "weekly" then return connection end
    local tracks = connection.tracks or {}
    connection.tracks = tracks
    local row = tracks[track.key]
    if row ~= nil then return row end
    local load = track.provider.load
    local saved = load ~= nil and load(ply, track.week.label) or nil
    row = { progress = lib._NewProgress(track.plan, saved), dirty = {}, persist = false }
    tracks[track.key] = row
    if server.match ~= nil then
        lib._ResetProgress(track.plan, row.progress, "match_start")
        if server.roundOpen then lib._ResetProgress(track.plan, row.progress, "round_start") end
    end
    return row
end

---@param server PW.ChallengeServer
---@param ply Player
---@param keys? table<string, boolean>
---@return PW.ChallengeFileItems
local function viewItems(server, ply, keys)
    local connection = lib._ChallengeConnection(server, ply)
    ---@type PW.ChallengeFileItems
    local out = {}
    local plan = server.tracks.weekly.plan
    for id in pairs(keys or plan.entries) do
        local progress = lib._ReadProgress(plan, connection.progress, id)
        if progress ~= nil then out[id] = { p = progress.values, done = progress.done } end
    end
    return out
end

function lib._SendChallengeState(server, ply, seq)
    if not lib._ChallengeHuman(server, ply) then return end
    local connection = lib._ChallengeConnection(server, ply)
    server.deps.sendState(ply, {
        week = server.week, items = viewItems(server, ply), bonus = connection.progress.bonus
    }, seq)
end

function lib._FlushChallengeProgress(server, ply, force)
    local connection = server.players[ply]
    if connection == nil or next(connection.dirty) == nil or not lib._ChallengeHuman(server, ply) then return end
    local now = server.deps.clock()
    if not force and connection.lastSend ~= nil and now - connection.lastSend < lib.ProgressInterval then return end
    local keys = connection.dirty
    connection.dirty, connection.lastSend = {}, now
    local items = viewItems(server, ply, keys)
    if next(items) ~= nil then server.deps.sendProgress(ply, items) end
end

function lib._FlushChallengeDelta(server, ply)
    local connection = server.players[ply]
    if connection == nil or not connection.persist or not lib._ChallengeHuman(server, ply) then return end
    local batch = connection.batch
    if batch == nil then
        batch = { session = math.random(1, 2147483647), seq = 0 }
        connection.batch = batch
    end
    batch.seq = batch.seq + 1
    connection.persist = false
    local saved = lib._SaveProgress(server.tracks.weekly.plan, connection.progress)
    server.deps.sendDelta(ply, { session = batch.session, seq = batch.seq, label = server.week.label,
        index = saved.index, items = saved.items, bonus = saved.bonus == true })
end

function lib._SaveChallengeTracks(server, ply)
    local connection = server.players[ply]
    if connection == nil or not lib._ChallengeHuman(server, ply) then return end
    for key, row in pairs(connection.tracks or {}) do
        local track = server.tracks[key]
        local save = track ~= nil and track.provider.save or nil
        if row.persist and track ~= nil and save ~= nil then
            save(ply, track.week.label, lib._SaveProgress(track.plan, row.progress))
        end
        row.persist = false
    end
end

---@param server PW.ChallengeServer
---@param ply Player
---@param connection PW.ChallengeConnection
local function flushTrackViews(server, ply, connection)
    if not lib._ChallengeHuman(server, ply) then return end
    for key, row in pairs(connection.tracks or {}) do
        if next(row.dirty) == nil then continue end
        row.dirty = {}
        local track = server.tracks[key]
        local changed = track ~= nil and track.provider.viewChanged or nil
        if changed ~= nil then changed(ply) end
    end
end

function lib._FlushChallenges(server, view, file, force)
    for ply, connection in pairs(server.players) do
        if view then
            lib._FlushChallengeProgress(server, ply, force)
            flushTrackViews(server, ply, connection)
        end
        if file then
            lib._FlushChallengeDelta(server, ply)
            lib._SaveChallengeTracks(server, ply)
        end
    end
end

function lib._ScheduleServer(server)
    local schedule = server.deps.schedule
    schedule("PW.Challenges.Week", 60, 0, function() lib._RefreshWeek(server) end)
    schedule("PW.Challenges.Progress", lib.ProgressInterval, 0, function()
        lib._FlushChallenges(server, true, false)
    end)
    schedule("PW.Challenges.Delta", 10, 0, function() lib._FlushChallenges(server, false, true) end)
end

---@param server PW.ChallengeServer
---@param connection PW.ChallengeConnection
---@param rows PW.ChallengeFileWeeks?
local function reproject(server, connection, rows)
    local track = server.tracks.weekly
    local profile = lib._UploadWeek(rows or {}, track.week, track.modes)
    connection.progress = lib._NewProgress(track.plan, profile)
    connection.dirty, connection.persist, connection.lastSend = {}, false, nil
    if server.match ~= nil then
        lib._ResetProgress(track.plan, connection.progress, "match_start")
        if server.roundOpen then lib._ResetProgress(track.plan, connection.progress, "round_start") end
    end
end

function lib._AcceptUpload(server, ply, rows)
    if not lib._ChallengeHuman(server, ply) then return end
    local connection = lib._ChallengeConnection(server, ply)
    if connection.upload ~= nil then return end
    -- Wire decoding has already bounded counts, keys and counters. Retain all validated rows,
    -- but every activation independently projects the matching label/index against current targets.
    ---@type PW.ChallengeFileWeeks
    local validated = {}
    for label, row in pairs(rows) do
        if lib.WeekLabel(row.index) == label then validated[label] = row end
    end
    connection.upload = validated
    reproject(server, connection, validated)
    lib._SendChallengeState(server, ply)
end

---Week payloads are acyclic plain data. Compare without depending on the order
---of map keys or on the wire's omission of server-only rewards metadata.
---@param a table<any, any>
---@param b table<any, any>
---@return boolean
local function same(a, b)
    for key, value in pairs(a) do
        local other = b[key]
        if type(value) == "table" then
            if type(other) ~= "table" or not same(value, other) then return false end
        elseif value ~= other then
            return false
        end
    end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end

function lib._OrderedChallengeKeys(server)
    local order = server.trackOrder
    if order ~= nil then return order end
    order = table.GetKeys(server.tracks) --[[@as string[] ]]
    table.sort(order, lib._TrackBefore)
    server.trackOrder = order
    return order
end

---@param server PW.ChallengeServer
---@param key string
---@param track PW.ChallengeTrack?
local function replaceTrack(server, key, track)
    local previous = server.tracks[key]
    if (previous == nil) ~= (track == nil) then server.trackOrder = nil end
    server.tracks[key] = track
    for _, connection in pairs(server.players) do
        local rows = connection.tracks
        if rows == nil then continue end
        local row = rows[key]
        if row ~= nil and previous ~= nil and track ~= nil and previous.week.index == track.week.index then
            local saved = lib._SaveProgress(previous.plan, row.progress)
            row.progress = lib._NewProgress(track.plan, saved)
            row.dirty = {}
        else
            rows[key] = nil
        end
    end
end

---@param server PW.ChallengeServer
---@param index integer
local function refreshOtherTracks(server, index)
    for key in pairs(server.tracks) do
        if key ~= "weekly" and server.providers[key] == nil then replaceTrack(server, key, nil) end
    end
    for key, provider in pairs(server.providers) do
        replaceTrack(server, key, selectTrack(key, provider, index))
    end
end

function lib._RegisterChallengeTrack(server, key, provider)
    if key == "weekly" then return end
    server.providers[key] = provider
    if server.match ~= nil then return end
    for ply in pairs(server.players) do lib._SaveChallengeTracks(server, ply) end
    replaceTrack(server, key, provider ~= nil and selectTrack(key, provider, server.week.index) or nil)
end

function lib._RefreshWeek(server, refreshCatalogue)
    if server.match ~= nil or server.deps.phase() == "LIVE" then return end
    local index = lib.WeekIndex(server.deps.utc())
    if index < server.week.index then
        if not server.backwardsLogged then
            server.backwardsLogged = true
            server.deps.log("challenges: UTC moved backwards; keeping the session week")
        end
        return
    end
    local changed = index ~= server.week.index
    if not changed and not refreshCatalogue then return end
    local weekly = selectTrack("weekly", weeklyProvider(server.deps), index)
    local week = weekly.week
    if not changed and same(week, server.week) then
        local current = server.tracks.weekly
        current.templates, current.modes = weekly.templates, weekly.modes
        for ply in pairs(server.players) do lib._SaveChallengeTracks(server, ply) end
        refreshOtherTracks(server, index)
        return
    end
    lib._FlushChallenges(server, true, true, true)
    local previous = server.tracks.weekly.plan
    server.week, server.tracks.weekly = week, weekly
    refreshOtherTracks(server, index)
    for _, connection in pairs(server.players) do
        local rows = connection.upload
        if not changed then rows = { [week.label] = lib._SaveProgress(previous, connection.progress) } end
        reproject(server, connection, rows)
    end
    if changed then PW.Notify("PW_ChallengeWeek", week.label, week) end
    for _, ply in ipairs(server.deps.players()) do lib._SendChallengeState(server, ply) end
end

---@param track PW.ChallengeTrack
---@param row PW.ChallengeTrackProgress
local function markMatchView(track, row)
    if track.key == "weekly" or track.provider.viewChanged == nil then return end
    for id in pairs(track.plan.entries) do row.dirty[id] = true end
end

function lib._OpenMatch(server)
    local context = server.deps.matchContext()
    server.match, server.serial = context, server.serial + 1
    local rounds = table.HasValue(context.modeBase, "round_base") or context.mode == "round_base"
    server.roundOpen = rounds and server.roundOpen
    for key, track in pairs(server.tracks) do
        local previous = track.plan
        local plan = lib._ProgressPlan(track.week, track.templates, rounds)
        track.plan = plan
        for _, connection in pairs(server.players) do
            local row = key == "weekly" and connection or (connection.tracks or {})[key]
            if row == nil then continue end
            row.progress = lib._NewProgress(plan, lib._SaveProgress(previous, row.progress))
            lib._ResetProgress(plan, row.progress, "match_start")
            if server.roundOpen then lib._ResetProgress(plan, row.progress, "round_start") end
            markMatchView(track, row)
        end
    end
    local now = server.deps.clock()
    for _, ply in ipairs(server.deps.players()) do
        if lib._ChallengeParticipant(server, ply) then lib._ChallengeConnection(server, ply).presentAt = now end
        lib._SendChallengeState(server, ply)
    end
end
