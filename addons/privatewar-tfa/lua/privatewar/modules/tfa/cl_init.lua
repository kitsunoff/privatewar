-- TFA integration module, client glue (T-3.7; changes/planned/tfa-integration.md sections 5.5 and 6.4; 04-weapons.md
-- d.2). While the module runs and TFA exists: TFA's customization screen never opens (TFA_InspectVGUI_Start), and
-- the client keeps no saved attachment choices (ClientLockConVars), so no restored choice sends a request the server
-- refuses. 09-hud.md d.1: Private War draws its own hitmarker, hints and ammo readout, so TFA's hitmarker and key
-- hints are off (ClientHudConVars) and its ammo HUD is hidden through HUDShouldDraw without touching the player's
-- ConVars; the crosshair stays TFA's. TFA archives its client ConVars, so the replaced values are restored on
-- ShutDown.
if not PW or PW.API ~= 1 then return end

local lib = PW.Tfa

---@type PW.ConVarIO
local io = {
    get = function(name)
        local convar = GetConVar(name)
        return convar ~= nil and convar:GetString() or nil
    end,
    set = function(name, value) RunConsoleCommand(name, value) end
}

function lib.SetClientSets(on)
    if rawget(_G, "TFA") == nil then return end
    PW.WeaponConVars.Swap(PW._Tfa.clientLock, lib.ClientLockConVars, on == true, io)
    PW.WeaponConVars.Swap(PW._Tfa.hud, lib.ClientHudConVars, on == true, io)
end

PW.HookFor(MODULE, "HUDShouldDraw", function(_, name)
    if lib.HiddenHud[name] then return false end
end)

PW.HookFor(MODULE, "TFA_InspectVGUI_Start", function()
    return false
end)

-- 04-weapons.md d.7: the client part of the performance profile; the helper owns the module's Think.
lib.Perf = PW.WeaponConVars.InstallPerf(MODULE, lib.PerfOptions("client", io))

PW.HookFor(MODULE, "InitPostEntity", function()
    lib.SetClientSets(true)
    lib.Perf.Apply()
end)

-- A reload (pw_reload, auto-refresh) runs this file after InitPostEntity.
if IsValid(LocalPlayer()) then lib.SetClientSets(true) end

PW.HookFor(MODULE, "ShutDown", function()
    lib.SetClientSets(false)
    lib.Perf.Restore()
end)
