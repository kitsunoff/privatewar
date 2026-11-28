-- MW Base integration module, server glue (T-3.8; changes/planned/mwbase-integration.md sections 5 and 6;
-- 04-weapons.md d.2 and "Security"). Session state, set once every base is mounted (PW_WeaponsLoaded) and restored on
-- ShutDown: the customization lock, through the adapter's SetCustomizationLocked(true) (LockConVars: MW Base's menu
-- task and its mgbase_customize_att receiver refuse; the adapter's own Apply spawns attachment entities directly), and
-- the server part of the performance profile (sh_perf.lua, through PW.WeaponConVars.InstallPerf).
-- MW Base archives its ConVars, so the values the gamemode replaced are restored on ShutDown (map change and quit).
if not PW or PW.API ~= 1 then return end

local lib = PW.MwBase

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
    PW.WeaponConVars.Swap(PW._MwBase.lock, lib.LockConVars, locked == true, io)
end

-- 04-weapons.md d.7: the server part of the performance profile; the helper owns the module's Think.
lib.Perf = lib.InstallRealm(MODULE, "server", io)

function MODULE:PW_WeaponsLoaded()
    local registry = rawget(PW, "WeaponAdapters") --[[@as PW.Registry?]]
    local adapter = registry ~= nil and registry.Get("mwbase") or nil
    if adapter == nil or not adapter:IsValid() or rawget(_G, "MW_ATTS") == nil then return end
    PW.Adapters.Call(adapter --[[@as PW.Adapter]], "SetCustomizationLocked", true)
    lib.Perf.Apply()
end

PW.HookFor(MODULE, "ShutDown", function()
    lib.SetLocked(false)
    lib.Perf.Restore()
end)
