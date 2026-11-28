-- Thin glue (a mirror of the TFA provider): public PW catalogue/adapter and MW Base's attachment registry only.
-- Generation never creates a weapon.
local lib = PW.MwBaseBotLoadouts --[[@as PW.MwBaseBotLoadoutsLib]]
local map = game.GetMap()
PW._MwBaseBotLoadouts = lib.Keep(rawget(PW, "_MwBaseBotLoadouts"), map)

---@return PW.Adapter?
local function adapter()
    local registry = rawget(PW, "WeaponAdapters") --[[@as PW.Registry?]]
    local found = registry ~= nil and registry.Get("mwbase") or nil
    return found --[[@as PW.Adapter?]]
end

---@return table<string, MwAttachment>?
local function atts()
    return rawget(_G, "MW_ATTS") --[[@as table<string, MwAttachment>?]]
end

---@param mwAdapter PW.Adapter
---@return PW.MwBaseBotWeapon[]
local function weaponsFor(mwAdapter)
    local registry = rawget(PW, "Weapons") --[[@as PW.Registry?]]
    ---@type PW.MwBaseBotWeapon[]
    local out = {}
    if registry == nil then return out end
    for _, entity in ipairs(registry.GetList()) do
        coroutine.yield()
        local class = entity.ClassName
        if PW.Adapters.For(class) == mwAdapter then
            local stored = PW.MwBase.Stored(class)
            local data = entity --[[@as table<string, any>]]
            local info = stored ~= nil and lib.DescribeWeapon(class, data.Category, data.Kind, stored) or nil
            if info ~= nil then out[#out + 1] = info end
        end
    end
    table.sort(out, function(a, b) return a.class < b.class end)
    return out
end

---@param mwAdapter PW.Adapter
---@return PW.MwBaseBotGenerationApi
local function generationApi(mwAdapter)
    ---@param method string
    ---@param ... any
    ---@return any
    ---@return any
    local function call(method, ...)
        assert(lib.Available(atts(), mwAdapter), "MW Base adapter unavailable")
        local a, b = PW.Adapters.Call(mwAdapter, method, ...) --[[@as any, any]]
        assert(mwAdapter:IsValid(), "MW Base adapter failed")
        return a, b
    end
    return {
        weapons = function() return weaponsFor(mwAdapter) end,
        slots = function(class) return call("GetSlots", class) end,
        options = function(class, slot) return call("GetOptions", class, slot) end,
        validate = function(class, build) return call("Validate", class, build) end,
        role = function(id) return lib.OptionRole(PW.MwBase.Registry()[id]) end,
        fallbackKnives = function()
            local bots = rawget(PW, "BotLoadouts") --[[@as PW.BotLoadoutsLib?]]
            return bots ~= nil and bots.InstalledFallbackKnives(mwAdapter) or {}
        end,
        random = function(n) return math.random(n) end
    }
end

function lib.Start()
    if PW._MwBaseBotLoadouts ~= nil then return end -- includes failed/unavailable: no same-map retries or rerolls
    local found = adapter()
    if not lib.Available(atts(), found) then
        PW._MwBaseBotLoadouts = { map = map, version = lib.Version, status = "failed", entries = {},
            error = "MW Base unavailable", frames = 0, resumes = 0, totalSeconds = 0, maxFrameSeconds = 0 }
        print("[PW] mwbase: bot loadouts unavailable; keeping existing class sources")
        return
    end
    PW._MwBaseBotLoadouts = lib.New(map, generationApi(found --[[@as PW.Adapter]]))
end

function lib.Legal(entry)
    local found = adapter()
    if found == nil or not lib.Available(atts(), found) then return false end
    local builds = (entry.loadout.builds or {}) --[[@as table<string, PW.Build>]]
    for slot, build in pairs(builds) do
        local class = entry.loadout[slot]
        if not isstring(class) or PW.Adapters.For(class) ~= found then return false end
        local clean, rejected = PW.Adapters.Call(found, "Validate", class, table.Copy(build)) --[[@as any, any]]
        if not found:IsValid() or not istable(clean) or not istable(rejected) then return false end
        if next(rejected) ~= nil then return false end
        for id, option in pairs(build) do
            if clean[id] ~= option then return false end
        end
    end
    return true
end

function MODULE:PW_WeaponsLoaded()
    -- The next Think is after every registration listener, regardless of GMod's hook order.
    timer.Simple(0, function() if self:IsValid() then lib.Start() end end)
end

---@param _ Player
---@param candidates PW.BotClassEntry[]
function MODULE:PW_BotLoadoutCandidates(_, candidates)
    if PW.Setting("bots_mwbase_loadouts.generate") ~= true then return end
    for _, entry in ipairs(lib.Candidates(PW._MwBaseBotLoadouts, game.GetMap(), true)) do
        if lib.Legal(entry) then candidates[#candidates + 1] = table.Copy(entry) end
    end
end

PW.HookFor(MODULE, "Think", function()
    local state = PW._MwBaseBotLoadouts
    if state == nil or state.status ~= "working" then return end
    lib.Step(state, SysTime, 0.00075, 32)
    if state.status ~= "working" then
        print(string.format("[PW] mwbase: bot loadouts %s, %d candidates, %d frames, %.2f ms total, " ..
            "%.2f ms max slice%s", state.status, #state.entries, state.frames, state.totalSeconds * 1000,
            state.maxFrameSeconds * 1000, state.error ~= nil and (", " .. state.error) or ""))
    end
end)
