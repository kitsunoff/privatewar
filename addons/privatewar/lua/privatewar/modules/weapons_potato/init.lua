local lib = PW.Potato
local owner = MODULE

-- The client can veto a replacement by not having its assets. It cannot supply a profile, change the
-- bot's loadout or obtain a weapon. The listener list itself comes solely from the server.
PW.Net.Receive("pw_potato_ready", { who = "any", rate = 2, maxLen = 128, owner = owner }, function(peer, bits)
    if peer:IsBot() or bits < 32 or bits > 1024 or bits % 32 ~= 0 then return end
    ---@type table<string, boolean>
    local received = {}
    for _ = 1, bits / 32 do received[tostring(net.ReadUInt(32))] = true end
    lib.peers[peer] = received
end)

PW.HookFor(owner, "PlayerDisconnected", function(_, peer) lib.peers[peer] = nil end)

function lib._Resolve(ply, source, build)
    local row = lib.active[source]
    if row == nil or not owner:IsValid() or not IsValid(ply) or not ply:IsBot() then return nil end
    local restricted = PW.Playlist ~= nil and PW.Playlist._WeaponScope() ~= nil
    if not lib._StockAllowed(PW.Setting("weapons_potato.enabled") == true, true, restricted, build) then return nil end
    local entry, adapter = PW.Weapons.Get(source), PW.Adapters.For(source)
    if entry == nil or not entry:IsValid() or adapter == nil or adapter.ClassName ~= row.adapter then return nil end
    if not rawequal(weapons.GetStored(row.class), row.stored) or weapons.GetStored(source) == nil then return nil end
    if not lib._Ready(lib.peers, player.GetHumans(), row.token) then return nil end
    return row.class
end
