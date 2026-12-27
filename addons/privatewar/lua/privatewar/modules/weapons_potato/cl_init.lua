local lib = PW.Potato

function lib._Report()
    local count = table.Count(lib.active)
    if count < 1 or count > 32 then return end
    net.Start("pw_potato_ready")
    for _, row in pairs(lib.active) do net.WriteUInt(assert(tonumber(row.token)), 32) end
    net.SendToServer()
end
