-- T-3.7 TFA performance profile, the T-11.8 analogue (changes/planned/tfa-integration.md sections 6 and 8.4;
-- 04-weapons.md d.7). Pure cases run the shared helper PW.WeaponConVars over fake ConVars and an in-memory backup
-- with the TFA profile tables; they need only the addon privatewar-tfa. The live case needs TFA Base and is skipped
-- with one log line without it.

---Fails the case when a value is nil; returns it narrowed for the type checker.
---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.TfaLib
local function lib()
    return must(rawget(PW, "Tfa") --[[@as PW.TfaLib?]])
end

---@return PW.WeaponConVarsLib
local function helper()
    return must(rawget(PW, "WeaponConVars") --[[@as PW.WeaponConVarsLib?]])
end

---@type table<string, boolean>
local logged = {}

---@return boolean
local function noAddon()
    if rawget(PW, "Tfa") ~= nil and rawget(PW, "WeaponConVars") ~= nil then return false end
    if not logged.addon then
        logged.addon = true
        print("[PW] TFA perf cases SKIPPED: PW.Tfa is missing, the addon privatewar-tfa is not mounted")
    end
    return true
end

---@return boolean
local function noTfa()
    if noAddon() then return true end
    if rawget(_G, "TFA") ~= nil then return false end
    if not logged.tfa then
        logged.tfa = true
        print("[PW] TFA perf live case SKIPPED: TFA Base is not installed (the global TFA is missing)")
    end
    return true
end

---Fake ConVars for one realm of the profile: every ConVar of the realm at value; returns the table and a copy.
---@param realm "server"|"client"
---@param value string
---@return table<string, string> current
---@return table<string, string> original
local function fakeConVars(realm, value)
    ---@type table<string, string>
    local current = {}
    ---@type table<string, string>
    local original = {}
    for name in pairs(lib().PerfConVars[realm]) do current[name], original[name] = value, value end
    return current, original
end

---@param current table<string, string>
---@param onSet? fun()
---@return PW.ConVarIO
local function fakeIO(current, onSet)
    return {
        get = function(name) return current[name] end,
        set = function(name, value)
            if onSet ~= nil then onSet() end
            current[name] = value
        end
    }
end

---@return PW.ConVarBackup backup
---@return { data: table<string, string>?, writes: integer } box
local function fakeBackup()
    ---@type { data: table<string, string>?, writes: integer }
    local box = { data = nil, writes = 0 }
    ---@type PW.ConVarBackup
    local backup = {
        read = function() return box.data ~= nil and table.Copy(box.data) or nil end,
        write = function(values)
            box.writes = box.writes + 1
            box.data = table.Copy(values)
        end,
        remove = function() box.data = nil end
    }
    return backup, box
end

---@return PW.ConVarSwap
local function newSwap()
    return { on = false, saved = {} }
end

local realms = { "server", "client" }

return {
    groupName = "PW TFA performance profile",
    cases = {
        {
            name = "Perf: the deck profile maps exactly the client and server values; off is empty",
            skip = noAddon,
            func = function()
                expect(lib().PerfConVars.client).to.deepEqual({
                    cl_tfa_fx_rtscopeblur_mode = "0", cl_tfa_3dscope_quality = "1", cl_tfa_fx_ejectionlife = "2",
                    cl_tfa_fx_ejectionsmoke = "0", cl_tfa_fx_muzzlesmoke = "0", cl_tfa_fx_muzzleflashsmoke = "0",
                    cl_tfa_fx_impact_ricochet_enabled = "0", cl_tfa_laser_trails = "0", cl_tfa_fx_gasblur = "0",
                    cl_tfa_fx_ads_dof = "0", cl_tfa_fx_ads_dof_hd = "0", cl_tfa_inspection_bokeh = "0",
                    cl_tfa_3dscope_overlay = "0"
                })
                expect(lib().PerfConVars.server).to.deepEqual({
                    sv_tfa_ballistics_enabled = "0", sv_tfa_bullet_ricochet = "0", sv_tfa_fx_penetration_decal = "0"
                })
                for _, realm in ipairs(realms) do
                    expect(helper().PerfValues("deck", lib().PerfConVars[realm])).to.deepEqual(lib().PerfConVars[realm])
                    expect(helper().PerfValues("off", lib().PerfConVars[realm])).to.deepEqual({})
                end
                expect(table.concat(lib().PerfProfiles, " ")).to.equal("deck off")
                -- The realm split: no ConVar is set by both realms; each realm has its own backup file.
                for name in pairs(lib().PerfConVars.client) do expect(lib().PerfConVars.server[name]).to.beNil() end
                expect(lib().PerfBackupPath("server")).to.equal("privatewar/tfa_perf_server.json")
                expect(lib().PerfBackupPath("client")).to.equal("privatewar/tfa_perf_client.json")
                local opts = lib().PerfOptions("server", fakeIO({}))
                expect(opts.setting).to.equal("tfa.perf")
                expect(opts.prefix).to.equal("tfa")
                expect(opts.label).to.equal("TFA")
                expect(opts.values).to.equal(lib().PerfConVars.server)
                expect(opts.store).to.equal(PW._Tfa.perf)
            end
        },
        {
            name = "Perf: tfa.perf is a host setting in the schema, deck by default, with a description",
            skip = noAddon,
            func = function()
                ---@type PW.SettingDef?
                local found = nil
                for _, group in ipairs(PW.Settings.GetGroups("server")) do
                    for _, field in ipairs(group.fields) do
                        if field.def.id == "tfa.perf" then found = field.def end
                    end
                end
                local def = must(found)
                expect(def.scope).to.equal("server")
                expect(def.type).to.equal("enum")
                expect(def.default).to.equal("deck")
                expect(table.concat(must(def.options), " ")).to.equal("deck off")
                expect(def.label).to.equal("TFA performance profile")
                expect(string.find(must(def.description), "Steam Deck", 1, true)).toNot.beNil()
            end
        },
        {
            name = "Perf: deck sets the values of its realm and backs up the originals; off restores, drops the backup",
            skip = noAddon,
            func = function()
                for _, realm in ipairs(realms) do
                    local values = lib().PerfConVars[realm]
                    local current, original = fakeConVars(realm, "5")
                    local backup, box = fakeBackup()
                    local swap = newSwap()
                    helper().ApplyPerf(swap, "deck", values, fakeIO(current), backup)
                    for name, value in pairs(values) do expect(current[name]).to.equal(value) end
                    expect(box.data).to.deepEqual(original)
                    expect(box.writes).to.equal(1)
                    helper().ApplyPerf(swap, "off", values, fakeIO(current), backup)
                    expect(current).to.deepEqual(original)
                    expect(next(swap.saved)).to.beNil()
                    expect(box.data).to.beNil()
                end
            end
        },
        {
            name = "Perf: applying twice does not overwrite the saved originals",
            skip = noAddon,
            func = function()
                for _, realm in ipairs(realms) do
                    local values = lib().PerfConVars[realm]
                    local current, original = fakeConVars(realm, "5")
                    local backup, box = fakeBackup()
                    local swap = newSwap()
                    helper().ApplyPerf(swap, "deck", values, fakeIO(current), backup)
                    helper().ApplyPerf(swap, "deck", values, fakeIO(current), backup)
                    expect(box.writes).to.equal(1)
                    expect(swap.saved).to.deepEqual(original)
                    expect(box.data).to.deepEqual(original)
                end
            end
        },
        {
            name = "Perf: a missing ConVar (TFA not installed or an older TFA) is skipped without error",
            skip = noAddon,
            func = function()
                for _, realm in ipairs(realms) do
                    local values = lib().PerfConVars[realm]
                    local current, original = fakeConVars(realm, "5")
                    local missing = next(values) --[[@as string]]
                    current[missing], original[missing] = nil, nil
                    local backup, box = fakeBackup()
                    local swap = newSwap()
                    helper().ApplyPerf(swap, "deck", values, fakeIO(current), backup)
                    expect(current[missing]).to.beNil()
                    expect(box.data).to.deepEqual(original)
                    helper().RestorePerf(swap, values, fakeIO(current), backup)
                    expect(current).to.deepEqual(original)
                    ---@type table<string, string>
                    local none = {}
                    helper().ApplyPerf(newSwap(), "deck", values, fakeIO(none), backup)
                    expect(next(none)).to.beNil()
                    expect(box.data).to.deepEqual({})
                end
            end
        },
        {
            name = "Perf: off leaves TFA alone after the restore; the player's later changes stay",
            skip = noAddon,
            func = function()
                for _, realm in ipairs(realms) do
                    local values = lib().PerfConVars[realm]
                    local current = fakeConVars(realm, "5")
                    local backup, box = fakeBackup()
                    local sets = 0
                    local io = fakeIO(current, function() sets = sets + 1 end)
                    local swap = newSwap()
                    helper().ApplyPerf(swap, "off", values, io, backup)
                    expect(sets).to.equal(0)
                    expect(box.writes).to.equal(0)
                    helper().ApplyPerf(swap, "deck", values, io, backup)
                    helper().ApplyPerf(swap, "off", values, io, backup)
                    for name in pairs(current) do current[name] = "9" end
                    local afterRestore = sets
                    helper().ApplyPerf(swap, "off", values, io, backup)
                    expect(sets).to.equal(afterRestore)
                    for _, value in pairs(current) do expect(value).to.equal("9") end
                end
            end
        },
        {
            name = "Perf: ShutDown restores the originals and deletes the backup",
            skip = noAddon,
            func = function()
                for _, realm in ipairs(realms) do
                    local values = lib().PerfConVars[realm]
                    local current, original = fakeConVars(realm, "7")
                    local backup, box = fakeBackup()
                    local swap = newSwap()
                    helper().ApplyPerf(swap, "deck", values, fakeIO(current), backup)
                    helper().RestorePerf(swap, values, fakeIO(current), backup)
                    expect(current).to.deepEqual(original)
                    expect(swap.on).to.beFalse()
                    expect(box.data).to.beNil()
                    local sets = 0
                    helper().RestorePerf(swap, values, fakeIO(current, function() sets = sets + 1 end), backup)
                    expect(sets).to.equal(0)
                end
                -- The module's ShutDown hook restores the profile of its realm.
                local module = must(PW.Modules.Get("tfa")) --[[@as table<string, any>]]
                local hooks = must(rawget(module, "_EngineHooks")) --[[@as table<string, function>]]
                expect(isfunction(hooks.ShutDown)).to.beTrue()
                expect(isfunction(hooks.Think)).to.beTrue()
            end
        },
        {
            name = "Perf: a backup left without ShutDown restores the originals first, then deck applies again",
            skip = noAddon,
            func = function()
                for _, realm in ipairs(realms) do
                    local values = lib().PerfConVars[realm]
                    ---@type table<string, string>
                    local current = {}
                    for name, value in pairs(values) do current[name] = value end
                    local _, original = fakeConVars(realm, "3")
                    local backup, box = fakeBackup()
                    local left = table.Copy(original) --[[@as table<string, string>]]
                    left.cl_tfa_not_in_profile = "1"
                    box.data = left
                    local swap = newSwap()
                    expect(helper().RecoverPerf(swap, values, fakeIO(current), backup)).to.equal(table.Count(original))
                    expect(current).to.deepEqual(original)
                    expect(box.data).to.beNil()
                    helper().ApplyPerf(swap, "deck", values, fakeIO(current), backup)
                    expect(box.data).to.deepEqual(original)
                    expect(helper().RecoverPerf(swap, values, fakeIO(current), backup)).to.equal(0)
                end
            end
        },
        {
            name = "Perf: lock and HUD sets are not part of the profile and stay set under off",
            skip = noAddon,
            func = function()
                ---@type table<string, string>[]
                local sessionSets = { lib().LockConVars, lib().ClientLockConVars, lib().ClientHudConVars }
                for _, set in ipairs(sessionSets) do
                    for name in pairs(set) do
                        expect(lib().PerfConVars.server[name]).to.beNil()
                        expect(lib().PerfConVars.client[name]).to.beNil()
                    end
                end
                -- A session set and the profile on the same ConVars store: off restores the profile only.
                local current = { sv_tfa_cmenu = "1", sv_tfa_attachments_enabled = "1", sv_tfa_ballistics_enabled = "1",
                    sv_tfa_bullet_ricochet = "1", sv_tfa_fx_penetration_decal = "1" }
                local lock, perf = newSwap(), newSwap()
                local backup = fakeBackup()
                helper().Swap(lock, lib().LockConVars, true, fakeIO(current))
                helper().ApplyPerf(perf, "deck", lib().PerfConVars.server, fakeIO(current), backup)
                helper().ApplyPerf(perf, "off", lib().PerfConVars.server, fakeIO(current), backup)
                expect(current.sv_tfa_cmenu).to.equal("0")
                expect(current.sv_tfa_ballistics_enabled).to.equal("1")
                expect(lock.on).to.beTrue()
                if rawget(_G, "TFA") ~= nil and SERVER then
                    local active = tostring(PW.Setting("tfa.perf"))
                    must(lib().Perf).Apply("off")
                    expect(PW._Tfa.lock.on).to.beTrue()
                    expect(GetConVar("sv_tfa_cmenu"):GetString()).to.equal("0")
                    must(lib().Perf).Apply(active)
                end
            end
        },
        {
            name = "Perf: the live server ConVars follow the profile, the backup file exists while deck is on",
            skip = noTfa,
            func = function()
                local control = must(lib().Perf)
                local active = tostring(PW.Setting("tfa.perf"))
                local server = lib().PerfConVars.server
                local path = lib().PerfBackupPath("server")
                for name in pairs(server) do
                    expect(must(GetConVar(name)):IsFlagSet(FCVAR_REPLICATED)).to.beTrue()
                end
                if active == "deck" then
                    expect(PW._Tfa.perf.on).to.beTrue()
                    expect(file.Exists(path, "DATA")).to.beTrue()
                    for name, value in pairs(server) do expect(GetConVar(name):GetString()).to.equal(value) end
                end
                control.Apply("off")
                expect(PW._Tfa.perf.on).to.beFalse()
                expect(file.Exists(path, "DATA")).to.beFalse()
                ---@type table<string, string>
                local original = {}
                for name in pairs(server) do original[name] = GetConVar(name):GetString() end
                control.Apply("deck")
                expect(file.Exists(path, "DATA")).to.beTrue()
                for name, value in pairs(server) do expect(GetConVar(name):GetString()).to.equal(value) end
                control.Restore()
                expect(file.Exists(path, "DATA")).to.beFalse()
                for name, value in pairs(original) do expect(GetConVar(name):GetString()).to.equal(value) end
                control.Apply(active)
            end
        }
    }
}
