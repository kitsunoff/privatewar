-- MW Base integration module, client glue (T-3.8; changes/planned/mwbase-integration.md section 6.1; 09-hud.md d.1).
-- Private War draws its own HUD, so MW Base's firemode HUD and control tips are off while the module runs and MW Base
-- exists (ClientHudConVars); the crosshair stays MW Base's. MW Base archives its client ConVars, so the replaced
-- values are restored on ShutDown and the player's own settings outside the gamemode stay as they were. The client
-- part of the performance profile (sh_perf.lua) is applied and restored the same way.
if not PW or PW.API ~= 1 then return end

local lib = PW.MwBase

---@type PW.ConVarIO
local io = {
    get = function(name)
        local convar = GetConVar(name)
        return convar ~= nil and convar:GetString() or nil
    end,
    set = function(name, value) RunConsoleCommand(name, value) end
}

function lib.SetHudHidden(hidden)
    if rawget(_G, "MW_ATTS") == nil then return end
    PW.WeaponConVars.Swap(PW._MwBase.hud, lib.ClientHudConVars, hidden == true, io)
end

-- 04-weapons.md d.7: the client part of the performance profile; the helper owns the module's Think.
lib.Perf = lib.InstallRealm(MODULE, "client", io)

PW.HookFor(MODULE, "InitPostEntity", function()
    lib.SetHudHidden(true)
    lib.Perf.Apply()
end)

-- A reload (pw_reload, auto-refresh) runs this file after InitPostEntity.
if IsValid(LocalPlayer()) then lib.SetHudHidden(true) end

PW.HookFor(MODULE, "ShutDown", function()
    lib.SetHudHidden(false)
    lib.Perf.Restore()
end)
