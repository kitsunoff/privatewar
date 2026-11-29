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

-- Hands guard (sh_hands.lua): MW Base's c_hands draw hook may have parented the local hands to a bot's mg_viewmodel
-- while the world drew; put them back on the local viewmodel before it draws (the hands draw right after it).
---@type PW.MwHandsApi
local handsApi = {
    valid = function(ent) return IsValid(ent) end,
    isPlayer = function(ent) return (ent --[[@as Entity]]):IsPlayer() end,
    owner = function(ent) return (ent --[[@as Entity]]):GetOwner() end
}

---@type PW.MwHandsFacts
local handsFacts = { alive = false, observing = false, hands = false, viewmodel = false, holder = nil, me = nil }

PW.HookFor(MODULE, "PreDrawViewModel", function(_, _, ply)
    local me = LocalPlayer()
    if ply ~= me or rawget(_G, "MW_ATTS") == nil then return end
    local hands = me:GetHands()
    local vm = me:GetViewModel(0)
    local valid = IsValid(hands)
    handsFacts.alive = me:Alive()
    handsFacts.observing = me:GetObserverMode() ~= OBS_MODE_NONE
    handsFacts.hands = valid
    handsFacts.viewmodel = IsValid(vm)
    handsFacts.holder = valid and lib._HandsHolder(hands:GetParent(), handsApi) or nil
    handsFacts.me = me
    if not lib._HandsMisplaced(handsFacts) then return end
    local attach = (hands --[[@as table<string, any>]]).AttachToViewmodel
    if isfunction(attach) then attach(hands, vm) else hands:SetParent(vm) end
end)
