-- Cooperative generation over injected discovery APIs (a mirror of the TFA generator). No entities, Give, network
-- messages or match settings.
local lib = PW.MwBaseBotLoadouts --[[@as PW.MwBaseBotLoadoutsLib]]

---@generic T
---@param list T[]
---@param api PW.MwBaseBotGenerationApi
---@return T?
local function choose(list, api)
    return #list > 0 and list[api.random(#list)] or nil
end

---The camos and the accessories of one slot; accessories only in a functional top slot (an MW slot default is the
---stock part at index 1 and never excludes the slot, decision 1 of shared.lua).
---@param class string
---@param slot PW.Slot
---@param api PW.MwBaseBotGenerationApi
---@return string[] accessories, string[] camos
local function candidatesOf(class, slot, api)
    ---@type string[]
    local accessories = {}
    ---@type string[]
    local camos = {}
    for _, option in ipairs(api.options(class, slot.id)) do
        coroutine.yield()
        local role = api.role(option.id)
        if role == "camo" then
            camos[#camos + 1] = option.id
        elseif role ~= nil and not slot.cosmetic and slot.parent == nil then
            accessories[#accessories + 1] = option.id
        end
    end
    return accessories, camos
end

---@param class string
---@param api PW.MwBaseBotGenerationApi
---@return PW.Build
local function buildFor(class, api)
    coroutine.yield()
    ---@type PW.Build
    local build = {}
    local functional, camo = 0, false
    for _, slot in ipairs(api.slots(class)) do
        coroutine.yield()
        local accessories, camos = candidatesOf(class, slot, api)
        if not camo and #camos > 0 then
            build[slot.id], camo = choose(camos, api), true
        elseif functional < 2 and #accessories > 0 then
            build[slot.id], functional = choose(accessories, api), functional + 1
        end
    end
    coroutine.yield()
    local clean = api.validate(class, build)
    return clean
end

---@param category string
---@param class string
---@param pistol string?
---@param knife string?
---@param api PW.MwBaseBotGenerationApi
---@return PW.Loadout
local function loadoutFor(category, class, pistol, knife, api)
    local perks = lib.Perks[category]
    local slot = category == "pistol" and "secondary" or "primary"
    ---@type PW.Loadout
    local loadout = { lethal = "frag", tactical = "flash", perk1 = perks[1], perk2 = perks[2],
        perk3 = perks[3], streak1 = "uav", streak2 = "counter_uav", streak3 = "airstrike" }
    loadout[slot] = class
    if knife ~= nil then loadout.melee = knife end
    if category ~= "pistol" and pistol ~= nil then loadout.secondary = pistol end
    loadout.builds = { [slot] = buildFor(class, api) }
    return loadout
end

---@param api PW.MwBaseBotGenerationApi
---@return table<string, string[]> groups, string[] knives
local function groupWeapons(api)
    ---@type table<string, string[]>
    local groups = {}
    ---@type string[]
    local knives = {}
    for _, weapon in ipairs(api.weapons()) do
        coroutine.yield()
        if weapon.knife then knives[#knives + 1] = weapon.class end
        if weapon.category ~= nil then
            local category = weapon.category --[[@as string]]
            ---@type string[]
            local group = groups[category] or {}
            group[#group + 1] = weapon.class
            groups[category] = group
        end
    end
    return groups, knives
end

---@param state PW.MwBaseBotGenerationState
---@param api PW.MwBaseBotGenerationApi
local function generate(state, api)
    coroutine.yield()
    local groups, knives = groupWeapons(api)
    -- The knife is mandatory (2026-11-28): a base without one borrows the core fallback, never drops pistol builds.
    if #knives == 0 and api.fallbackKnives ~= nil then knives = api.fallbackKnives() end
    ---@type PW.BotClassEntry[]
    local entries = {}
    for _, category in ipairs(lib.Archetypes) do
        local group = groups[category] or {}
        for variant = 1, 3 do
            coroutine.yield()
            local class, knife = choose(group, api), choose(knives, api)
            if class ~= nil and (category ~= "pistol" or knife ~= nil) then
                entries[#entries + 1] = {
                    ref = "generated:mwbase:" .. category .. ":" .. variant, source = "generated",
                    category = category, name = "MW " .. category .. " " .. variant,
                    loadout = loadoutFor(category, class, choose(groups.pistol or {}, api), knife, api)
                }
            end
        end
    end
    state.entries, state.status = entries, "ready" -- atomic publication; never an unfinished partial pool
end

function lib.New(map, api)
    ---@type PW.MwBaseBotGenerationState
    local state = { map = map, version = lib.Version, status = "working", entries = {}, frames = 0,
        totalSeconds = 0, maxFrameSeconds = 0, resumes = 0 }
    state.job = coroutine.create(function() generate(state, api) end)
    return state
end

function lib.Step(state, now, seconds, limit)
    if state.status ~= "working" or state.job == nil then return 0 end
    local started, count = now(), 0
    repeat
        local ok, problem = coroutine.resume(state.job)
        count = count + 1
        if not ok then
            state.status, state.error, state.entries = "failed", tostring(problem), {}
        end
    until state.status ~= "working" or count >= limit or now() - started >= seconds
    local elapsed = now() - started
    state.frames, state.resumes = state.frames + 1, state.resumes + count
    state.totalSeconds = state.totalSeconds + elapsed
    state.maxFrameSeconds = math.max(state.maxFrameSeconds, elapsed)
    if state.status ~= "working" then state.job = nil end
    return count
end
