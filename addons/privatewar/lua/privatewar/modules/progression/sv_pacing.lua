-- Progression, the pacing simulation dev command (record changes/planned/progression-rebalance.md step 1). Server.
--   pw_progression_simulate [xp per match] [weapon xp per match] [weapon class]
-- prints "after N matches: level, unlocks" for N = 10, 40, 120 and 300 in the current and the rebalance model over
-- the installed content: the placement input of the last autounlock run (weapons ranked by power score, option counts
-- per slot, the extras) when there is one, else the enabled weapons (category, current unlock level, non-cosmetic
-- options per slot from the adapter, current option levels), perks, streaks and equipment. Privilege
-- pw_progression_debug (default superadmin; the listen host); the server console and the Deck bridge always may.
-- Included by init.lua.

local lib = PW.Progression --[[@as PW.ProgressionLib]]

local privilege = "pw_progression_debug"
PW.Privilege(privilege, "superadmin")

local points = { 10, 40, 120, 300 }
local extraKinds = { "perks", "streaks", "equipment" }

---@param line string
local function printLine(line)
    print("[PW] " .. line)
end

---@param unlock any
---@return integer|false
local function levelOf(unlock)
    return PW.Unlocks._Spec(unlock).level
end

---Current weapon levels of the non-cosmetic, non-hidden options of one slot.
---@param options PW.Option[]
---@param curated table<string, any>
---@return integer[]
local function optionLevels(options, curated)
    ---@type integer[]
    local levels = {}
    for _, option in ipairs(options) do
        local entry = istable(curated[option.id]) and curated[option.id] or {}
        local level = levelOf(entry.Unlock)
        if not option.cosmetic and entry.Hidden ~= true and level ~= false then levels[#levels + 1] = level end
    end
    return levels
end

---Current option levels per non-cosmetic slot.
---@param entity PW.Entity
---@return integer[][]
local function slotLevels(entity)
    local class = entity.ClassName
    local adapter = PW.Adapters.For(class)
    ---@type integer[][]
    local out = {}
    if adapter == nil then return out end
    local curated = istable(entity.Attachments) and entity.Attachments --[[@as table<string, any>]] or {}
    local slots = PW.Adapters.Call(adapter, "GetSlots", class, nil) --[[@as PW.Slot[]? ]]
    for _, slot in ipairs(slots or {}) do
        if not slot.cosmetic then
            local options = PW.Adapters.Call(adapter, "GetOptions", class, slot.id) --[[@as PW.Option[]? ]]
            out[#out + 1] = optionLevels(options or {}, curated)
        end
    end
    return out
end

---The placement input of the last autounlock run (the categories ranked by power score, the extras): since step 3
---of the record the registry holds the rebalance levels, so the current model gets the ranking, not those levels.
---@return PW.SimContent?
local function placedContent()
    local store = rawget(PW, "_AutoUnlock") --[[@as PW.AutoUnlockStore?]]
    local last = store ~= nil and store.last or nil
    local result = last ~= nil and last.result or nil
    return result ~= nil and result.content or nil
end

---@return PW.SimContent
local function installedContent()
    local placed = placedContent()
    if placed ~= nil then return placed end
    local registry = PW.Registries.weapons
    local list = registry ~= nil and registry.GetEnabledList() or {}
    ---@type table<string, PW.Entity>
    local byClass = {}
    for _, entity in ipairs(list) do byClass[entity.ClassName] = entity end
    ---@type table<string, integer[]>
    local extras = {}
    for _, kind in ipairs(extraKinds) do
        local reg = PW.Registries[kind]
        ---@type integer[]
        local levels = {}
        for _, entity in ipairs(reg ~= nil and reg.GetEnabledList() or {}) do
            local level = levelOf(entity.Unlock)
            if level ~= false then levels[#levels + 1] = level end
        end
        extras[kind] = levels
    end
    local auto = rawget(PW, "AutoUnlock") --[[@as PW.AutoUnlockLib?]]
    local starters = auto ~= nil and auto._PresetWeapons(rawget(PW, "Classes") --[[@as PW.Registry?]]) or {}
    return lib._SimContentOf(list, extras, function(class) return slotLevels(byClass[class]) end, starters)
end

---The weapon with the most options (ties by class): the one where the attachment spread shows most.
---@param content PW.SimContent
---@return string?
local function busiestWeapon(content)
    ---@type string?, integer
    local best, most = nil, -1
    for _, weapons in pairs(content.categories) do
        for _, weapon in ipairs(weapons) do
            local options = lib._SimOptionCount(weapon)
            if options > most or (options == most and best ~= nil and weapon.id < best) then
                best, most = weapon.id, options
            end
        end
    end
    return best
end

function lib._SimCommand(caller, args, out, content)
    out = out or printLine
    if caller ~= nil and IsValid(caller) and not PW.Can(caller, privilege) then
        out("pw_progression_simulate denied: needs " .. privilege)
        return false
    end
    local defaults = lib.SimDefaults
    local xp = tonumber(args[1] or "") or defaults.xpPerMatch
    local weaponXp = tonumber(args[2] or "") or defaults.weaponXpPerMatch
    if xp <= 0 or weaponXp <= 0 then
        out("Usage: pw_progression_simulate [xp per match > 0] [weapon xp per match > 0] [weapon class]")
        return false
    end
    local installed = content or installedContent()
    local lines = lib._SimTable(installed, { xpPerMatch = xp, weaponXpPerMatch = weaponXp,
        weapon = args[3] or busiestWeapon(installed), points = points })
    for _, line in ipairs(lines) do out(line) end
    return true
end

concommand.Add("pw_progression_simulate", function(caller, _, args)
    lib._SimCommand(IsValid(caller) and caller or nil, args)
end, nil, "Private War: pacing simulation of the installed content, current vs rebalance model "
    .. "([xp per match] [weapon xp per match] [weapon class]; needs " .. privilege .. ")")
