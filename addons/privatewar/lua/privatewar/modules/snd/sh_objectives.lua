-- Public objective facts only: defender orders never reveal the hidden carrier or dropped-bomb coordinates.
-- The attackers' plant site (state.attackSite) is drawn per round and stays server-only; defenders hold every site.
local lib = PW.SND --[[@as PW.SNDLib]]

---@param state PW.SNDState
---@param team integer
---@param carrierOnly boolean
---@return table<integer, boolean>
local function eligible(state, team, carrierOnly)
    ---@type table<integer, boolean>
    local out = {}
    for id, member in pairs(state.roster) do
        if member.connected and member.alive and member.team == team and (not carrierOnly or state.carrier == id) then
            out[member.userId] = true
        end
    end
    return out
end

---@param state PW.SNDState
---@param team integer
---@param site PW.SNDSite
---@param action string
---@param want integer
---@return PW.BotObjective
local function objective(state, team, site, action, want)
    return { id = "snd_" .. site.id .. "_" .. action, pos = site.approach, radius = site.radius,
        action = action, weight = 1, want = want, revision = state.generation,
        eligible = eligible(state, team, action == "plant"),
        zone = { pos = site.pos, radius = site.radius, above = site.above, below = site.below } }
end

-- Defender split (changes/planned/snd-bot-behaviour.md step 2e; maintainer decision 5, 2026-11-28): when the
-- defending team has two or more bots, one bot per site (drawn per round) may hold only that site; every other bot
-- keeps the nearest-site rule of the commander. The pins are server-only and independent of the attack site.

function lib.SplitDefenders(state, random)
    ---@type integer[]
    local bots = {}
    for id, member in pairs(state.roster) do
        local bot = string.sub(id, 1, 4) == "bot:"
        if member.team == 2 and member.connected and bot then bots[#bots + 1] = member.userId end
    end
    ---@type table<integer, string>
    local pins = {}
    local sites = state.map.sites
    if #bots < 2 or #sites < 2 then return pins end
    table.sort(bots)
    for i = #bots, 2, -1 do
        local j = math.Clamp(math.floor(tonumber(random(i)) or i), 1, i)
        bots[i], bots[j] = bots[j], bots[i]
    end
    for i, site in ipairs(sites) do
        if bots[i] ~= nil then pins[bots[i]] = site.id end
    end
    return pins
end

function lib.AssignDefenders(state, random)
    state.defendSites = lib.SplitDefenders(state, random)
    return state.defendSites
end

---The hold objective of a site for defenders: bots pinned to another site are not eligible.
---@param state PW.SNDState
---@param site PW.SNDSite
---@return PW.BotObjective
local function holdFor(state, site)
    local obj = objective(state, 2, site, "hold", 128)
    local pins = state.defendSites
    if pins == nil or obj.eligible == nil then return obj end
    for userId in pairs(table.Copy(obj.eligible)) do
        local pinned = pins[userId]
        if pinned ~= nil and pinned ~= site.id then obj.eligible[userId] = nil end
    end
    return obj
end

---Only real bot teammates receive screening orders. Exclude the interacting player from local fallback too.
---@param state PW.SNDState
---@param team integer
---@param site PW.SNDSite
---@param exclude string?
---@param out PW.BotObjective[]
local function support(state, team, site, exclude, out)
    local guard = objective(state, team, site, "hold", 128)
    local allowed = assert(guard.eligible)
    for id, member in pairs(state.roster) do
        if id == exclude or string.sub(id, 1, 4) ~= "bot:" then allowed[member.userId] = nil end
    end
    if next(allowed) == nil then return end
    guard.urgency = 0.5
    out[#out + 1] = guard
end

---@param state PW.SNDState
---@param team integer
---@param site PW.SNDSite
---@return PW.BotObjective[]
local function planted(state, team, site)
    if team == 1 then
        local guard = objective(state, team, site, "hold", 128)
        guard.pos, guard.urgency = state.pos, 0.5
        return { guard }
    end
    local obj = objective(state, team, site, "defuse", 1)
    obj.pos, obj.radius = state.pos, 72
    obj.zone = { pos = state.pos, radius = 48, above = 48, below = 16 }
    local primary = state.defuser
    if primary == nil then return { obj } end
    local member = state.roster[primary]
    ---@type PW.BotObjective[]
    local out = {}
    if member and member.alive and member.connected and string.sub(primary, 1, 4) == "bot:" then
        obj.eligible = { [member.userId] = true }
        if not state.interaction then obj.urgency = 1 end
        out[1] = obj
    end
    support(state, team, site, primary, out)
    return out
end

function lib.Objectives(state, team)
    if state.phase == "resolved" or (team ~= 1 and team ~= 2) then return {} end
    if state.phase == "planted" then
        local site = state.map.sites[1]
        for _, entry in ipairs(state.map.sites) do if entry.id == state.site then site = entry end end
        return planted(state, team, site)
    end
    if team == 1 and state.phase == "dropped" then
        return { { id = "snd_bomb", pos = state.pos, radius = 32, action = "collect", weight = 1, want = 1,
            revision = state.generation, eligible = eligible(state, 1, false) } }
    end
    if team == 1 then
        local site = state.map.sites[1]
        for _, entry in ipairs(state.map.sites) do if entry.id == state.attackSite then site = entry end end
        local entry = { objective(state, team, site, "plant", 1) }
        support(state, team, site, state.carrier, entry)
        return entry
    end
    ---@type PW.BotObjective[]
    local out = {}
    for i, site in ipairs(state.map.sites) do out[i] = holdFor(state, site) end
    return out
end
