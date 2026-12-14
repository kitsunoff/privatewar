local lib = assert(PW.Passes)
lib.FilePath = "privatewar/passes.json"
lib.MaxStoredPasses = 128

function lib._CleanPassRow(raw)
    local ch = assert(PW.Challenges)
    local input = type(raw) == "table" and raw --[[@as table<string, any>]] or {}
    local xp = input.xp
    if type(xp) ~= "number" or xp ~= xp or math.abs(xp) == math.huge then xp = 0 end
    return { xp = math.floor(math.Clamp(xp, 0, lib.MaxXP)), active = input.active == true,
        weeks = ch._Migrate({ v = ch.FileVersion, weeks = input.weeks }).weeks }
end

function lib._ReadFile(raw)
    if raw == nil then return { v = 1, passes = {} } end
    if type(raw) ~= "table" then return nil end
    local input = raw --[[@as table<string, any>]]
    if input.v ~= 1 or type(input.passes) ~= "table" then return nil end
    ---@type table<string, PW.PassFileRow>
    local rows = {}
    local count = 0
    for id, row in pairs(input.passes --[[@as table<string, any>]]) do
        if not lib._ValidId(id) then continue end
        count = count + 1
        if count > lib.MaxStoredPasses then return nil end
        rows[id] = lib._CleanPassRow(row)
    end
    return { v = 1, passes = rows }
end

function lib._StorePassRow(stored, id, row)
    if not lib._ValidId(id) then return false end
    if stored.passes[id] == nil and table.Count(stored.passes) >= lib.MaxStoredPasses then return false end
    stored.passes[id] = lib._CleanPassRow(row)
    return true
end
