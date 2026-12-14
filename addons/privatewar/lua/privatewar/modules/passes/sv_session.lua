local lib = assert(PW.Passes)
local module = MODULE

---@type table<Player, PW.PassServerPlayer>
local players = rawget(lib, "_Players") or setmetatable({}, { __mode = "k" })
rawset(lib, "_Players", players)
---@type PW.Pass[]
local definitions = {}
---@type table<string, PW.Pass>
local installed = {}

---@param ply Player
---@return boolean
local function human(ply)
    return isentity(ply) and IsValid(ply) and ply:IsPlayer() and not ply:IsBot()
end

---@param ply Player
---@param pass PW.Pass
---@return boolean
local function owns(ply, pass)
    return human(ply) and lib.IsOwned(ply, pass)
end

---@param ply Player
---@param profile PW.PassServerPlayer
---@return PW.Pass?, integer?
local function activePass(ply, profile)
    return lib._ActivePass(definitions, profile.xp, profile.active, function(id) return owns(ply, installed[id]) end)
end

---@param profile PW.PassServerPlayer
---@param id string
---@return PW.PassFileRow
local function rowOf(profile, id)
    local row = profile.file.passes[id]
    if row == nil then
        row = { xp = 0, weeks = {} }
        profile.file.passes[id] = row
    end
    return row
end

---@param ply Player
---@param id string
---@return PW.ChallengeWireState?
local function trackView(ply, id)
    local ch, server = PW.Challenges, PW._ChallengeServer
    local track = server ~= nil and server.tracks["pass:" .. id] or nil
    local pass = installed[id]
    if ch == nil or server == nil or track == nil or pass == nil or not owns(ply, pass) then return nil end
    local row = ch._ChallengeTrackProgress(server, ply, track)
    ---@type PW.ChallengeFileItems
    local items = {}
    for inst in pairs(track.plan.entries) do
        local current = ch._ReadProgress(track.plan, row.progress, inst)
        if current ~= nil then items[inst] = { p = current.values, done = current.done } end
    end
    return { week = track.week, items = items, bonus = false }
end

---@param ply Player
---@param pass PW.Pass
---@param profile PW.PassServerPlayer
---@param save boolean
---@param tier? integer
local function send(ply, pass, profile, save, tier)
    if not human(ply) then return end
    local id = pass.id
    local active = activePass(ply, profile)
    local row = rowOf(profile, id)
    if save then profile.dirty[id] = nil end
    if profile.pendingViews ~= nil then profile.pendingViews[id] = nil end
    net.Start(lib.StateName)
    lib._WriteState({ id = id, xp = profile.xp[id] or 0, owned = owns(ply, pass),
        active = active ~= nil and active.id == id, save = save, completed = tier,
        saved = save and row.weeks or nil, track = trackView(ply, id) }, net.WriteUInt)
    net.Send(ply)
end

---@param ply Player
---@param claim string
---@return PW.PassTier?, integer?, PW.Pass?
local function payableTier(ply, claim)
    if not module:IsValid() or not human(ply) then return nil end
    local id, tierId = claim:match("^pass:([%l%d_]+):([%l%d_%-]+)$")
    local profile, pass = players[ply], id ~= nil and lib.GetDefinition(id) or nil
    if profile == nil or pass == nil or not owns(ply, pass) then return nil end
    local xp, threshold = profile.xp[pass.id] or 0, 0
    for i, tier in ipairs(pass.tiers) do
        threshold = threshold + tier.xp
        if tier.id == tierId and xp >= threshold then return tier, i, pass end
    end
    return nil
end

function lib._CanPayTier(ply, claim)
    return payableTier(ply, claim) ~= nil
end

function module:PW_PassTierPaid(ply, claim)
    local _, i, pass = payableTier(ply, claim)
    local profile = players[ply]
    if profile == nil or pass == nil or i == nil then return end
    local paid, id = profile.paidTiers or {}, pass.id
    paid[id], profile.paidTiers = i, paid
    profile.claims[id] = true
    for _, track in ipairs(definitions) do
        if track.hasMilestoneModels then profile.claims[track.id] = true end
    end
end

function lib._QuoteTierReward(unlocks, ply, reward, key)
    ---@type (PW.UnlockItem|string)[]
    local items = {}
    local replacement = reward.duplicateCurrency or 0
    local amount = reward.currency or 0
    for _, item in ipairs(reward.items or {}) do
        local description = unlocks.Describe(item)
        if description.valid and not unlocks.IsUnlocked(ply, description.kind, description.id) then
            items[#items + 1] = description.key
        else
            amount = amount + replacement
        end
    end
    ---@type PW.UnlockGrantOptions
    local opts = { source = "pass", grant = key, xp = reward.xp or 0, currency = amount }
    return { items = items, opts = opts, fallback = amount + #items * replacement }
end

---@param unlocks PW.UnlocksLib
---@param store PW.ProgressionStore
---@param ply Player
---@param reward PW.ChallengeReward
---@param key string
---@return string?
local function grantTier(unlocks, store, ply, reward, key)
    if unlocks.HasClaim(ply, key) then return "claimed" end
    local _, reason = unlocks._GrantPassTier(store, ply, function()
        return lib._QuoteTierReward(unlocks, ply, reward, key)
    end)
    return reason
end

---Reserve the ordinary item keys of this track until their receipts are paid, even at future tiers.
---@param pass PW.Pass
---@param ply Player
---@param unlocks PW.UnlocksLib
---@param state PW.ProgressionState
---@param prefix string
---@return table<string, boolean>
local function outstandingRewards(pass, ply, unlocks, state, prefix)
    ---@type table<string, boolean>
    local reserved = {}
    local grants = state.grants or {}
    for _, tier in ipairs(pass.tiers) do
        local items = tier.reward.items
        if items == nil or unlocks.HasClaim(ply, prefix .. tier.id) then continue end
        for _, item in ipairs(items) do
            local key = unlocks.KeyOf(item)
            if key ~= nil and grants[key] == nil then reserved[key] = true end
        end
    end
    return reserved
end

function lib._SettleMilestoneModels(pass, xp, ply, unlocks, store)
    if xp <= 0 or not pass.hasMilestoneModels then return end
    local progression, owner = PW.Progression, PW.Modules.Get("progression")
    if progression == nil or owner == nil or not owner:IsValid()
        or not unlocks.IsReady(ply) or not lib.IsOwned(ply, pass) then return end
    local prefix = "pass:" .. pass.id .. ":"
    local pending = store.passReceiptOffers[ply]
    if pending ~= nil and SysTime() < pending.deadline and not string.StartsWith(pending.claim, prefix) then return end
    local state = progression._StateOf(store, ply)
    local reserved = outstandingRewards(pass, ply, unlocks, state, prefix)
    for _, track in ipairs(definitions) do
        if track.id == pass.id or not lib.IsOwned(ply, track) then continue end
        local keys = outstandingRewards(track, ply, unlocks, state, "pass:" .. track.id .. ":")
        for key in pairs(keys) do reserved[key] = true end
    end
    local limit, threshold = unlocks.MaxGrants - table.Count(reserved), 0
    for _, entry in ipairs(pass.tiers) do
        threshold = threshold + entry.xp
        if xp < threshold then break end
        local model = entry.milestoneModel
        if model == nil or unlocks.IsEntitled(ply, "models", model.id) then continue end
        local item = unlocks.Describe({ kind = "models", id = model.id })
        -- Do not turn a later ordinary award of this model into a duplicate payout.
        if item.valid and not reserved[item.key] then
            if table.Count(state.grants or {}) >= limit then return end
            unlocks.Grant(ply, { item.key }, { source = "pass" })
        end
    end
end

function lib._ReconcileRewards(ply, pass, profile, unlocks, store)
    if not unlocks.IsReady(ply) or not lib.IsOwned(ply, pass) then return end
    local id, xp, threshold = pass.id, profile.xp[pass.id] or 0, 0
    profile.claims[id] = nil
    lib._SettleMilestoneModels(pass, xp, ply, unlocks, store)
    if profile.badReward ~= nil and profile.badReward[id] then return end
    for _, entry in ipairs(pass.tiers) do
        threshold = threshold + entry.xp
        if xp < threshold then break end
        local claim = "pass:" .. id .. ":" .. entry.id
        local reason = grantTier(unlocks, store, ply, entry.reward, claim)
        if reason == "claimed" then continue end
        if reason == "badreward" or reason == "receipttimeout" or reason == "receiptfull" then
            local blocked = profile.badReward or {}
            blocked[id], profile.badReward = true, blocked
            print("[PW] passes: " .. claim .. " payout blocked (" .. reason .. "); check receipts and reconnect")
        else
            profile.claims[id] = true
        end
        return
    end
end

---@param pass PW.Pass
---@param profile PW.PassServerPlayer
---@param xp integer
local function addXP(pass, profile, xp)
    profile.xp[pass.id], profile.dirty[pass.id], profile.claims[pass.id] = xp, true, true
end

---@param profile PW.PassServerPlayer
---@param choice string?
local function selectActive(profile, choice)
    if choice == profile.active then return end
    profile.active = choice
    if choice ~= nil then profile.dirty[choice] = true end
end

function module:PW_ProgressionXP(ply, amount, _, matchAward)
    local profile = players[ply]
    if not matchAward or profile == nil or not human(ply) or PW.Match.GetPhase() ~= "LIVE" then return end
    local changes, choice = lib._RouteXP(definitions, profile.xp, amount, profile.active,
        function(id) return owns(ply, installed[id]) end)
    for id, xp in pairs(changes) do addXP(installed[id], profile, xp) end
    selectActive(profile, choice)
end

---@param ply Player
---@param pass PW.Pass
---@param profile PW.PassServerPlayer
---@param bonus integer
local function awardChallengeXP(ply, pass, profile, bonus)
    local current = profile.xp[pass.id] or 0
    local xp = lib._ChallengeXP(pass, current, bonus)
    local active, slot = activePass(ply, profile)
    addXP(pass, profile, xp)
    if active ~= pass or slot == nil or xp < pass.total then return end
    local successor = lib._NextActivePass(definitions, profile.xp, slot, nil,
        function(id) return owns(ply, installed[id]) end)
    selectActive(profile, successor ~= nil and successor.id or nil)
end

---@param id string
---@param ply Player
---@param instance string
---@param track PW.ChallengeTrack
local function challengeXP(id, ply, instance, track)
    local profile, pass = players[ply], installed[id]
    if profile == nil or pass == nil or not owns(ply, pass) then return end
    for _, challenge in ipairs(track.week.items) do
        if challenge.id ~= instance then continue end
        local template = track.templates[challenge.template]
        local bonus = template ~= nil and template.definition.PassXP or nil
        if bonus ~= nil then awardChallengeXP(ply, pass, profile, bonus) end
        return
    end
end

---@param id string
---@param ply Player
---@param instance string
---@param track PW.ChallengeTrack
local function settleChallengeXP(id, ply, instance, track)
    local score = PW.Score
    if score == nil then
        challengeXP(id, ply, instance, track)
    elseif not score._AfterScoreEvent(function() challengeXP(id, ply, instance, track) end) then
        print("[PW] passes: score callback limit exceeded for " .. track.claimPrefix .. ":" .. instance)
    end
end

---@param ch PW.ChallengesLib
---@param pass PW.Pass
---@return PW.ChallengeTrackProvider
local function provider(ch, pass)
    local id = pass.id
    return { source = "pass", claimPrefix = "pass:" .. id, options = function()
        return { count = pass.count, bonusNeeded = 0, pool = "none", salt = "pass:" .. id,
            maxId = math.min(ch._MaxInstanceId, 49 - #id), seed = tonumber(PW.Setting("challenges.seed")) }
    end, catalogue = function()
        ---@type PW.ChallengeCandidate[]
        local candidates = {}
        for _, candidate in ipairs(ch._ChallengeCatalogue()) do
            local template = candidate.template
            local xp = template.definition.PassXP
            if not pass.challenges[template.id] or template.pool ~= "none" or type(xp) ~= "number"
                or not (xp > 0 and xp <= lib.MaxXP and xp % 1 == 0) then continue end
            if not lib._ChallengeRewardsFit(ch, template) then
                print(string.format("[PW] passes: %s excludes %s: account XP exceeds the progression delta budget",
                    id, template.id))
                continue
            end
            candidates[#candidates + 1] = candidate
        end
        return candidates
    end, eligible = function(ply)
        return module:IsValid() and players[ply] ~= nil and owns(ply, pass)
            and PW.Unlocks ~= nil and PW.Unlocks.IsReady(ply)
    end, load = function(ply, label)
        local profile = players[ply]
        return profile ~= nil and rowOf(profile, id).weeks[label] or nil
    end, save = function(ply, label, saved)
        local profile = players[ply]
        if profile == nil then return end
        local row = rowOf(profile, id)
        row.weeks[label] = saved
        row.weeks = lib._CleanPassRow(row).weeks
        profile.dirty[id] = true
    end, viewChanged = function(ply)
        local profile = players[ply]
        if profile == nil or not owns(ply, pass) then return end
        local pending = profile.pendingViews or {}
        pending[id], profile.pendingViews = true, pending
    end, rewarded = function(ply, instance, track) settleChallengeXP(id, ply, instance, track) end }
end

local function refresh()
    local all = lib.Definitions()
    local ch, server = PW.Challenges, PW._ChallengeServer
    if ch ~= nil and server ~= nil then
        for id in pairs(installed) do ch._RegisterChallengeTrack(server, "pass:" .. id, nil) end
    end
    definitions, installed = {}, {}
    for i = 1, math.min(#all, lib.MaxInstalledPasses) do
        local pass = all[i]
        definitions[i], installed[pass.id] = pass, pass
        if ch ~= nil and server ~= nil then
            ch._RegisterChallengeTrack(server, "pass:" .. pass.id, provider(ch, pass))
        end
    end
end

---@param ply Player
---@param profile PW.PassServerPlayer
local function publish(ply, profile)
    local current = activePass(ply, profile)
    profile.publishedActive = current ~= nil and current.id or nil
    ---@type table<string, boolean>
    local pending = {}
    for _, pass in ipairs(definitions) do
        pending[pass.id] = true
        if pass.hasMilestoneModels then profile.claims[pass.id] = true end
    end
    profile.pendingViews = pending
end

---@param ply Player
---@param profile PW.PassServerPlayer
local function publishActive(ply, profile)
    local current = activePass(ply, profile)
    local id = current ~= nil and current.id or nil
    local previous = profile.publishedActive
    if id == previous then return end
    profile.publishedActive = id
    if previous ~= nil and installed[previous] ~= nil then send(ply, installed[previous], profile, false) end
    if current ~= nil then send(ply, current, profile, false) end
end

---@param ply Player
---@param profile PW.PassServerPlayer
local function publishNext(ply, profile)
    local unlocks, store = PW.Unlocks, PW._Progression
    for _, pass in ipairs(definitions) do
        local id = pass.id
        if profile.claims[id] and unlocks ~= nil and store ~= nil then
            lib._ReconcileRewards(ply, pass, profile, unlocks, store)
        end
        local paid = profile.paidTiers
        local tier = paid ~= nil and paid[id] or nil
        if tier ~= nil or profile.dirty[id] then
            if paid ~= nil then paid[id] = nil end
            send(ply, pass, profile, true, tier)
            return
        end
        if profile.pendingViews ~= nil and profile.pendingViews[id] then
            send(ply, pass, profile, false)
            return
        end
    end
end

local function tick()
    for ply, profile in pairs(players) do
        if not human(ply) then continue end
        publishActive(ply, profile)
        publishNext(ply, profile)
    end
end

function module:PW_WeaponsLoaded()
    refresh()
    for _, pass in ipairs(definitions) do
        if not pass.hasMilestoneModels then continue end
        for _, profile in pairs(players) do profile.claims[pass.id] = true end
    end
end

function module:PW_ChallengeWeek()
    for ply, profile in pairs(players) do publish(ply, profile) end
end

function module:PW_PhaseChange(phase)
    if phase == "PREMATCH" then
        refresh()
        for ply, profile in pairs(players) do publish(ply, profile) end
    end
    tick()
end

function module:PW_EconomyPurchase(ply)
    local profile = players[ply]
    if profile ~= nil then publish(ply, profile) end
end

---@param ply Player
---@param keys string[]
local function onEntitlement(ply, keys)
    local profile = players[ply]
    if profile == nil then return end
    for _, key in ipairs(keys) do
        local id = key:match("^passes:(.+)$")
        if id ~= nil and installed[id] ~= nil then
            profile.claims[id] = true
            publish(ply, profile)
            return
        end
    end
end

function module:PW_UnlockGranted(ply, keys)
    onEntitlement(ply, keys)
end

function module:PW_UnlockRevoked(ply, keys)
    onEntitlement(ply, keys)
end

---@param ply Player
---@param rows table<string, PW.PassFileRow>
local function join(ply, rows)
    if players[ply] ~= nil then return end
    ---@type PW.PassServerPlayer
    local profile = { file = { v = 1, passes = {} }, xp = {}, dirty = {}, claims = {} }
    players[ply] = profile
    for _, pass in ipairs(definitions) do
        local row = lib._CleanPassRow(rows[pass.id])
        profile.file.passes[pass.id], profile.xp[pass.id], profile.claims[pass.id] = row, row.xp, true
        if row.active and profile.active == nil then profile.active = pass.id end
    end
    publish(ply, profile)
end

util.AddNetworkString(lib.StateName)
---@type table<Player, PW.PassUploadBatch>
local uploads = setmetatable({}, { __mode = "k" })
PW.Net.Receive(lib.UploadName, { who = "any", rate = 3, maxLen = lib.UploadPartMaxBytes, owner = module },
    function(ply, bits)
        if bits < 21 or not human(ply) or players[ply] ~= nil then return end
        local index, total = net.ReadUInt(8), net.ReadUInt(8)
        local rows = lib._ReadUpload(bits - 16, net.ReadUInt)
        local partial, complete = lib._StageUpload(uploads[ply], index, total, rows, SysTime())
        if complete ~= nil then
            uploads[ply] = nil
            join(ply, complete)
        elseif partial ~= nil then
            uploads[ply] = partial
        end
    end)
PW.Net.Receive(lib.ChoiceName, { who = "any", rate = 2, maxLen = 33, owner = module }, function(ply, bits)
    local profile = players[ply]
    if not human(ply) or profile == nil then return end
    local id = lib._ReadChoice(bits, net.ReadUInt)
    local pass = id ~= nil and installed[id] or nil
    if pass == nil or (profile.xp[pass.id] or 0) >= pass.total or not owns(ply, pass) then return end
    profile.active = pass.id
    publishActive(ply, profile)
    send(ply, pass, profile, true)
end)

timer.Create("PW.Passes.Flush", 0.25, 0, function() if module:IsValid() then tick() end end)
PW.HookFor(module, "PlayerDisconnected", function(_, ply) players[ply] = nil end)
