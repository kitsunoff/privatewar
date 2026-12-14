local lib = assert(PW.Passes)
local module = MODULE
---@type table<string, PW.PassState>
local views = {}
---@type PW.PassFile?
local stored
local loaded = false
local writeBlocked = false

---@return PW.PassFile?
local function load()
    if loaded then return stored end
    loaded = true
    if not file.Exists(lib.FilePath, "DATA") then
        stored = lib._ReadFile(nil)
    elseif file.Size(lib.FilePath, "DATA") <= 1572864 then
        local text = file.Read(lib.FilePath, "DATA")
        if text ~= nil then
            local raw = util.JSONToTable(text, true, true)
            if raw ~= nil then stored = lib._ReadFile(raw) end
        end
    end
    if stored == nil then print("[PW] passes: unsupported or invalid player file; leaving it unchanged") end
    return stored
end

---@param nextState PW.PassState
local function save(nextState)
    local current = load()
    if current == nil or writeBlocked then return end
    local nextFile = table.Copy(current) --[[@as PW.PassFile]]
    local row = { xp = nextState.xp, active = nextState.active, weeks = nextState.saved or {} }
    if not lib._StorePassRow(nextFile, nextState.id, row) then return end
    if row.active then
        for id, sibling in pairs(nextFile.passes) do
            if id ~= nextState.id then sibling.active = false end
        end
    end
    file.CreateDir("privatewar")
    if not file.Write(lib.FilePath, util.TableToJSON(nextFile)) then
        writeBlocked = true
        print("[PW] passes: could not save local progress")
        return
    end
    stored = nextFile
end

function lib.GetState(id)
    if not module:IsValid() or lib.GetDefinition(id) == nil then return nil end
    return views[id]
end

function lib.Choose(id)
    local pass, view = lib.GetDefinition(id), lib.GetState(id)
    if pass == nil or view == nil or not view.owned or view.xp >= pass.total then return false end
    net.Start(lib.ChoiceName)
    lib._WriteChoice(id, net.WriteUInt)
    net.SendToServer()
    return true
end

local function upload()
    if not module:IsValid() or util.NetworkStringToID(lib.UploadName) == 0 then return end
    local current = load()
    if current == nil then return end
    local all = lib.Definitions()
    local count = math.min(#all, lib.MaxInstalledPasses)
    local total = math.max(1, math.ceil(count / lib.MaxUploadPart))
    local part = 0
    local function sendPart()
        if not module:IsValid() then return end
        part = part + 1
        ---@type table<string, PW.PassFileRow>
        local rows = {}
        for i = (part - 1) * lib.MaxUploadPart + 1, math.min(count, part * lib.MaxUploadPart) do
            local id = all[i].id
            rows[id] = lib._CleanPassRow(current.passes[id])
        end
        net.Start(lib.UploadName)
        net.WriteUInt(part, 8)
        net.WriteUInt(total, 8)
        if lib._WriteUpload(rows, net.WriteUInt) then net.SendToServer() end
        if part < total then timer.Simple(0.5, sendPart) end
    end
    sendPart()
end

net.Receive(lib.StateName, function(bits)
    if not module:IsValid() then return end
    local nextState = lib._ReadState(bits, net.ReadUInt)
    if nextState == nil or lib.GetDefinition(nextState.id) == nil then return end
    local previous = views[nextState.id]
    views[nextState.id] = nextState
    if nextState.save then save(nextState) end
    PW.Notify("PW_PassChanged", nextState.id, nextState, previous)
end)

-- Do not append the largest pass upload to the other modules' initial reliable uploads.
PW.HookFor(module, "InitPostEntity", function() timer.Simple(0.5, upload) end)
