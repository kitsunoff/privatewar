-- A match-open diff does not prove why an item opened. Use a recorded locked requirement plus the final
-- decision for known level thresholds; keep the rest as neutral unlock cards, without assigning a level.
local lib = PW.Progression --[[@as PW.ProgressionLib]]
local unlocks = PW.Unlocks --[[@as PW.UnlocksLib]]
local kinds = { "weapons", "perks", "equipment", "streaks", "wildcards" }

---@class PW.PostmatchUnlockBaseline
---@field thresholds table<string, integer>
---@field camos table<string, boolean>

---@param view PW.ProgressionView
---@param baseline PW.PostmatchUnlockBaseline
---@param kind string
---@param id string
local function capture(view, baseline, kind, id)
    local req = unlocks._Requirement(view, kind, id)
    local key = kind .. ":" .. id
    baseline.thresholds[key] = req.level or req.weaponLevel
    if kind == "camos" and req.unlocked then baseline.camos[key] = true end
end

---@param name string
---@return PW.Entity[]
local function enabled(name)
    local reg = PW.Registries[name]
    return reg ~= nil and reg.GetEnabledList() or {}
end

---@param view PW.ProgressionView
---@param baseline PW.PostmatchUnlockBaseline
---@param weapon PW.Entity
---@param kind string
local function captureOptions(view, baseline, weapon, kind)
    local fields = weapon --[[@as table<string, any>]]
    ---@type any
    local options = fields[kind == "attachments" and "Attachments" or "Camos"]
    if not istable(options) then return end
    for option in pairs(options --[[@as table<string, any>]]) do
        if type(option) == "string" then capture(view, baseline, kind, weapon.ClassName .. ":" .. option) end
    end
end

---@return PW.PostmatchUnlockBaseline
local function snapshot()
    local view = lib._LocalView()
    view.hint = nil -- The unlock threshold does not require optional hint callbacks.
    local baseline = { thresholds = {}, camos = {} }
    for _, kind in ipairs(kinds) do
        for _, item in ipairs(enabled(kind)) do capture(view, baseline, kind, item.ClassName) end
    end
    for _, weapon in ipairs(enabled("weapons")) do
        captureOptions(view, baseline, weapon, "attachments")
        captureOptions(view, baseline, weapon, "camos")
    end
    return baseline
end

function lib._BeginPostmatchUnlocks()
    local state = rawget(lib, "_Local") --[[@as PW.ProgressionLocal?]]
    -- A cold join's fallback level view cannot distinguish old unlocks from this match's gains.
    local ready = state ~= nil and state.levels ~= nil and IsValid(LocalPlayer())
    rawset(lib, "_PostmatchUnlockBaseline", ready and snapshot() or nil)
end

---@param summary PW.ProgressionSummary
function lib._PostmatchUnlockFacts(summary)
    local baseline = rawget(lib, "_PostmatchUnlockBaseline") --[[@as PW.PostmatchUnlockBaseline?]]
    rawset(lib, "_PostmatchUnlockBaseline", nil)
    local me = LocalPlayer()
    -- The overview keeps its legacy diff; the sequence must never celebrate that diff without a baseline.
    if baseline == nil or not IsValid(me) then return end
    ---@type string[]
    local keys = {}
    for _, key in ipairs(summary.unlocks or {}) do keys[#keys + 1] = key end
    for _, id in ipairs(unlocks.ListUnlocked(me, "camos")) do
        local key = "camos:" .. id
        if not baseline.camos[key] then keys[#keys + 1] = key end
    end
    table.sort(keys)
    if #keys == 0 then return end
    summary.sequenceUnlocks = {}
    for _, key in ipairs(keys) do
        local kind, id, class = unlocks.ParseKey(key)
        if kind ~= nil and id ~= nil then
            local open, reason = unlocks.IsUnlocked(me, kind, id)
            local level = open and (reason == "level" or reason == "weapon_level") and baseline.thresholds[key] or nil
            summary.sequenceUnlocks[#summary.sequenceUnlocks + 1] = { key = key, class = class, level = level }
        end
    end
end
