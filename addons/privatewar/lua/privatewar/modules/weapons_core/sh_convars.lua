-- Shared ConVar swap and crash-safe perf profile helper of the weapon-base integrations (04-weapons.md d.7;
-- changes/planned/mwbase-integration.md section 6.5). Shared and pure over injected objects: io reads and writes
-- ConVars (GetConVar in the glue, a plain table in tests), backup keeps the originals a profile replaced (a JSON file
-- in data/ in the glue). Same semantics as the ARC9 module's own functions (modules/arc9/sh_perf.lua), which are not
-- migrated here.
--
-- Profiles: "deck" sets the values, saving the originals in the swap and in the backup when first applied; "off"
-- restores them, deletes the backup and then leaves the base alone. A backup that is still there when the session
-- starts again means the last session ended without ShutDown: its originals are restored first (RecoverPerf).

local lib = (rawget(PW, "WeaponConVars") or {}) --[[@as PW.WeaponConVarsLib]]
PW.WeaponConVars = lib

---@type table<string, PW.PerfAction>
local actions = { deck = "apply", off = "restore" }

function lib.Swap(swap, values, on, io)
    if on == swap.on then return end
    for name, value in pairs(values) do
        local current = io.get(name)
        if current ~= nil then
            if on then
                swap.saved[name] = current
                io.set(name, value)
            elseif swap.saved[name] ~= nil then
                io.set(name, swap.saved[name])
            end
        end
    end
    if not on then swap.saved = {} end
    swap.on = on
end

function lib.PerfAction(profile)
    return actions[profile] or "none"
end

function lib.PerfValues(profile, values)
    ---@type table<string, string>
    local copy = {}
    if lib.PerfAction(profile) ~= "apply" then return copy end
    for name, value in pairs(values) do copy[name] = value end
    return copy
end

function lib.RestorePerf(swap, values, io, backup)
    lib.Swap(swap, values, false, io)
    backup.remove()
end

function lib.ApplyPerf(swap, profile, values, io, backup)
    local action = lib.PerfAction(profile)
    if action == "apply" and not swap.on then
        lib.Swap(swap, lib.PerfValues(profile, values), true, io)
        backup.write(swap.saved)
    elseif action == "restore" and swap.on then
        lib.RestorePerf(swap, values, io, backup)
    end
end

function lib.RecoverPerf(swap, values, io, backup)
    if swap.on then return 0 end
    local saved = backup.read()
    if saved == nil then return 0 end
    local restored = 0
    for name in pairs(values) do
        local value = saved[name]
        if isstring(value) and io.get(name) ~= nil then
            io.set(name, value)
            restored = restored + 1
        end
    end
    backup.remove()
    return restored
end

-- Thin glue (both realms): a backup as a JSON file at path in this realm's data/.
function lib.FileBackup(path)
    return {
        read = function()
            if not file.Exists(path, "DATA") then return nil end
            local values = util.JSONToTable(file.Read(path, "DATA") or "")
            return istable(values) and values --[[@as table<string, string>]] or {}
        end,
        write = function(values)
            file.CreateDir("privatewar")
            file.Write(path, util.TableToJSON(values))
        end,
        remove = function()
            if file.Exists(path, "DATA") then file.Delete(path) end
        end
    }
end

-- Thin glue (both realms): Apply and Restore of one realm's profile, and a check every second (the module's Think)
-- so that a host change in SETTINGS applies at once. The first apply of a session with the base present recovers a
-- backup left by a session without ShutDown.
function lib.InstallPerf(module, opts)
    local backup = lib.FileBackup(opts.backupPath)
    local recovered = false
    ---@param profile string?
    local function apply(profile)
        if not opts.available() then return end
        if not recovered then
            recovered = true
            local count = lib.RecoverPerf(opts.store, opts.values, opts.io, backup)
            if count > 0 then
                print(string.format("[PW] %s: restored %d %s %s settings left by a session without ShutDown",
                    opts.prefix, count, opts.label, opts.realm))
            end
        end
        lib.ApplyPerf(opts.store, profile or tostring(PW.Setting(opts.setting)), opts.values, opts.io, backup)
    end
    ---@type PW.PerfControl
    local control = {
        Apply = apply,
        Restore = function() lib.RestorePerf(opts.store, opts.values, opts.io, backup) end
    }
    local nextCheck = 0
    PW.HookFor(module, "Think", function()
        local now = RealTime()
        if now < nextCheck then return end
        nextCheck = now + 1
        apply()
    end)
    return control
end
