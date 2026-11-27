-- TFA integration module, server glue (T-3.7; changes/planned/tfa-integration.md sections 5.5 and 6; 04-weapons.md
-- d.2 and "Security"). Session state, set once every base is mounted (PW_WeaponsLoaded) and restored on ShutDown:
--   the customization lock, through the adapter's SetCustomizationLocked(true): the lock ConVars and the flag the
--   TFA_PreCanAttach and TFA_PreCanDetach hooks read (the adapter's own Apply and TFA's one-tick class defaults pass);
--   the server part of the performance profile (sh_perf.lua, through PW.WeaponConVars.InstallPerf).
-- TFA archives its ConVars, so the values the gamemode replaced are restored on ShutDown (map change and quit).
if not PW or PW.API ~= 1 then return end

local lib = PW.Tfa

---@type PW.ConVarIO
local io = {
    get = function(name)
        local convar = GetConVar(name)
        return convar ~= nil and convar:GetString() or nil
    end,
    set = function(name, value)
        RunConsoleCommand(name, value)
        local convar = GetConVar(name)
        if convar ~= nil then convar:SetString(value) end
    end
}

function lib.SetLocked(locked)
    PW.WeaponConVars.Swap(PW._Tfa.lock, lib.LockConVars, locked == true, io)
end

---@param _ table
---@param wep Weapon
---@return false?
local function lockAnswer(_, wep)
    local store = PW._Tfa
    return lib._LockAnswer(store.lock.on, store.applying[wep], store.pending[wep])
end

PW.HookFor(MODULE, "TFA_PreCanAttach", lockAnswer)
PW.HookFor(MODULE, "TFA_PreCanDetach", lockAnswer)

-- Section 5.5: TFA queued the class defaults (timer.Simple(0)) earlier in the same InitAttachments call; they pass
-- the lock until this marker's own timer clears it one tick later. Apply clears the marker first, so a default
-- timer that runs after Apply is refused and the build stays.
PW.HookFor(MODULE, "TFA_FinalInitAttachments", function(_, wep)
    PW._Tfa.pending[wep] = true
    timer.Simple(0, function() PW._Tfa.pending[wep] = nil end)
end)

---Logs the class's categories keyed by model attachment name (not offered, section 5.2); collects its option ids.
---@param class string
---@param seen table<string, boolean>
local function logClass(class, seen)
    local slots, skipped = lib.ClassSlots(class)
    if skipped > 0 then
        print(string.format("[PW] tfa: %s: %d attachment categories keyed by model attachment name are not offered",
            class, skipped))
    end
    for _, slot in ipairs(slots) do
        for _, id in ipairs(slot.options) do seen[id] = true end
    end
end

-- One log line per class with skipped categories and one for option ids that cannot be unlock keys (section 5.6).
local function logCatalogue()
    ---@type table<string, boolean>
    local seen = {}
    for _, listed in ipairs(weapons.GetList() --[[@as table<string, any>[] ]]) do
        local class = listed.ClassName
        if isstring(class) and weapons.IsBasedOn(class, "tfa_gun_base") then logClass(class, seen) end
    end
    local unkeyable = lib._CountUnkeyable(table.GetKeys(seen) --[[@as string[] ]])
    if unkeyable > 0 then
        print(string.format("[PW] tfa: %d attachment ids cannot be used as unlock keys", unkeyable))
    end
end

-- 04-weapons.md d.7: the server part of the performance profile; the helper owns the module's Think.
lib.Perf = PW.WeaponConVars.InstallPerf(MODULE, lib.PerfOptions("server", io))

function MODULE:PW_WeaponsLoaded()
    local registry = rawget(PW, "WeaponAdapters") --[[@as PW.Registry?]]
    local adapter = registry ~= nil and registry.Get("tfa") or nil
    if adapter == nil or not adapter:IsValid() or rawget(_G, "TFA") == nil then return end
    PW.Adapters.Call(adapter --[[@as PW.Adapter]], "SetCustomizationLocked", true)
    logCatalogue()
    lib.Perf.Apply()
end

PW.HookFor(MODULE, "ShutDown", function()
    lib.SetLocked(false)
    lib.Perf.Restore()
end)
