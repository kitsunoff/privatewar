local function prog() return assert(PW.Progression) end

---@return PW.ProgressionWriter, PW.ProgressionReader, fun(): integer
local function buffer()
    ---@type { value: any, width: integer }[]
    local fields = {}
    local size, at = 0, 0
    ---@param value any
    ---@param width integer
    local function write(value, width)
        size = size + width
        fields[#fields + 1] = { value = value, width = width }
    end
    ---@param width? integer
    ---@return any
    local function read(width)
        at = at + 1
        local field = assert(fields[at], "read beyond the payload")
        assert(width == nil or field.width == width, "wrong field width")
        return field.value
    end
    return {
        uint = write, string = function(value) write(value, (#value + 1) * 8) end,
        bool = function(value) write(value, 1) end
    }, { uint = read, string = read, bool = function() return read(1) end }, function() return size end
end

---@return PW.ProgressionSummary
local function base()
    return { xp = 55, levelBefore = 1, levelAfter = 1, weapons = {}, medals = {} }
end

---@param warm boolean
---@return PW.ProgressionSummary
local function receiveUnlockSummary(warm)
    local summary = base()
    summary.xp = warm and 20 or 0
    summary.levelAfter = warm and 2 or 1
    summary.postmatch = { seq = 3, weapons = {} }
    local earned = false
    ---@type table<string, any>
    local lib = { _Local = {}, _PacingNew = function() return {} end,
        _PacingPhase = function() end, GetLevel = function() return 1 end,
        _PacingDiff = prog()._PacingDiff, _NetReader = function() end,
        _DecodePostmatchSummary = function() return summary end,
        _DecodeLevels = function() return { level = 2, weapons = {} } end }
    if warm then lib._Local.levels = { level = 1, weapons = {} } end
    ---@type table<string, function>, table<string, function>
    local module, receivers = {}, {}
    local pw = { Progression = lib, HookFor = function() end, Notify = function() end,
        Phase = { _GetSeq = function() return 3 end }, Registries = { perks = { GetEnabledList = function()
            return { { ClassName = "already_open" }, { ClassName = "new_perk" } }
        end } }, Unlocks = {
            ListUnlocked = function(_, kind)
                if kind ~= "perks" or lib._Local.levels == nil then return {} end
                return earned and { "already_open", "new_perk" } or { "already_open" }
            end,
            _Requirement = function(_, _, id) return { unlocked = id == "already_open", level = 2 } end,
            ParseKey = assert(PW.Unlocks).ParseKey,
            IsUnlocked = function() return true, "level" end
        } }
    local env = setmetatable({ PW = pw, MODULE = module, IsValid = function() return true end,
        LocalPlayer = function() return {} end, include = function() end, print = function() end,
        net = { Receive = function(name, handler) receivers[name] = handler end } }, { __index = _G })
    for _, name in ipairs({ "cl_pacing", "cl_postmatch_unlocks", "cl_init" }) do
        local body = assert(CompileFile("privatewar/modules/progression/" .. name .. ".lua"))
        setfenv(body, env)()
    end
    lib._LocalView = function() return {} end
    module:PW_PhaseChanged("PREMATCH")
    receivers.pw_progression_levels()
    module:PW_PhaseChanged("LIVE")
    earned = warm
    receivers.pw_progression_summary(0)
    return summary
end

return {
    groupName = "PW postmatch progression extension",
    cases = {
        {
            name = "Old decoder reads unchanged prefix and new decoder accepts either payload",
            func = function()
                local lib = prog()
                for _, append in ipairs({ false, true }) do
                    local writer, reader, bits = buffer()
                    lib._EncodeSummary(base(), writer)
                    if append then lib._EncodePostmatchTail(writer, { seq = 8, weapons = {} }) end
                    local summary = lib._DecodePostmatchSummary(reader, bits())
                    expect(summary.xp).to.equal(55)
                    expect(summary.postmatch ~= nil).to.equal(append)
                end
                local writer, reader = buffer()
                local summary = base()
                summary.sources = { { id = "kill", count = 2, xp = 55 } }
                lib._EncodeSummary(summary, writer)
                lib._EncodePostmatchTail(writer, { seq = 8, weapons = {} })
                expect(assert(lib._DecodeSummary(reader).sources)[1].id).to.equal("kill")
            end
        },
        {
            name = "Summary tail rejects truncated, extra, invalid version and oversized count without reads past end",
            func = function()
                local lib = prog()
                for _, delta in ipairs({ -1, 8 }) do
                    local writer, reader, bits = buffer()
                    lib._EncodeSummary(base(), writer)
                    lib._EncodePostmatchTail(writer, { seq = 8, weapons = {} })
                    local summary = lib._DecodePostmatchSummary(reader, bits() + delta)
                    expect(summary.postmatch == nil).to.beTrue()
                end
                for _, invalid in ipairs({ { 2, 0 }, { 1, 255 } }) do
                    local writer, reader, bits = buffer()
                    lib._EncodeSummary(base(), writer)
                    writer.uint(invalid[1], 8)
                    writer.uint(8, 32)
                    writer.uint(0, 8)
                    writer.uint(invalid[2], 8)
                    expect(lib._DecodePostmatchSummary(reader, bits()).postmatch == nil).to.beTrue()
                end
            end
        },
        {
            name = "Nonempty tail round trips exact account and weapon endpoints and rejects inconsistent levels",
            func = function()
                local lib = prog()
                local start = { level = 1, into = 10, need = 100 }
                local finish = { level = 1, into = 65, need = 100 }
                for _, valid in ipairs({ true, false }) do
                    local writer, reader, bits = buffer()
                    lib._EncodeSummary(base(), writer)
                    local track = { start = start, finish = finish }
                    if not valid then track.finish = { level = 2, into = 10, need = 150 } end
                    local tail = { seq = 42, account = track, weapons = {
                        { class = "pistol", xpBefore = 10, xpAfter = 65, start = start, finish = finish }
                    } }
                    lib._EncodePostmatchTail(writer, tail)
                    local decoded = lib._DecodePostmatchSummary(reader, bits()).postmatch
                    if valid then expect(decoded).to.deepEqual(tail) else expect(decoded).to.beNil() end
                end
            end
        },
        {
            name = "PREMATCH keeps the existing pacing callback as well as the sequence unlock baseline",
            func = function()
                local phases = 0
                ---@type table<string, any>
                local lib = { _Local = { levels = {} }, _LocalView = function() return {} end,
                    _PacingNew = function() return {} end, GetLevel = function() return 1 end,
                    _PacingPhase = function() phases = phases + 1 end }
                ---@type table<string, function>, table<string, function>
                local module, engine = {}, {}
                local pw = { Progression = lib, Registries = {}, Unlocks = { ListUnlocked = function() return {} end },
                    HookFor = function(_, name, fn) engine[name] = fn end }
                local env = setmetatable({ PW = pw, MODULE = module, IsValid = function() return true end,
                    LocalPlayer = function() return {} end }, { __index = _G })
                for _, file in ipairs({ "cl_pacing", "cl_postmatch_unlocks" }) do
                    local body = assert(CompileFile("privatewar/modules/progression/" .. file .. ".lua"))
                    setfenv(body, env)()
                end
                -- sh_registry.hooksOf gives an engine hook precedence over the same PW_* method.
                local callback = engine.PW_PhaseChanged or module.PW_PhaseChanged
                callback(module, "PREMATCH")
                expect(phases).to.equal(1)
                expect(rawget(lib, "_PostmatchUnlockBaseline")).to.exist()
                expect(rawget(lib._Local, "unlocksBefore")).to.exist()
            end
        },
        {
            name = "Cold join PREMATCH before levels never celebrates a previously open camo at zero XP",
            func = function()
                for _, warm in ipairs({ false, true }) do
                    local ready = warm
                    ---@type table<string, any>
                    local lib = { _Local = {}, _LocalView = function() return {} end,
                        _PacingNew = function() return {} end, GetLevel = function() return 1 end,
                        _PacingPhase = function() end }
                    if ready then lib._Local.levels = {} end
                    ---@type table<string, function>
                    local module = {}
                    local pw = { Progression = lib, HookFor = function() end,
                        Registries = { weapons = { GetEnabledList = function()
                            return { { ClassName = "rifle", Camos = { gold = {} } } }
                        end } }, Unlocks = {
                            _Requirement = function() return { unlocked = ready, weaponLevel = 2 } end,
                            ListUnlocked = function(_, kind)
                                return kind == "camos" and ready and { "rifle:gold" } or {}
                            end,
                            ParseKey = function() return "camos", "rifle:gold", "rifle" end,
                            IsUnlocked = function() return true, "weapon_level" end
                        } }
                    local env = setmetatable({ PW = pw, MODULE = module, IsValid = function() return true end,
                        LocalPlayer = function() return {} end }, { __index = _G })
                    for _, file in ipairs({ "cl_pacing", "cl_postmatch_unlocks" }) do
                        local body = assert(CompileFile("privatewar/modules/progression/" .. file .. ".lua"))
                        setfenv(body, env)()
                    end
                    module:PW_PhaseChanged("PREMATCH")
                    ready = true -- The initial authoritative levels packet arrives before LIVE.
                    lib._Local.levels = { level = 1, weapons = { rifle = 2 } }
                    module:PW_PhaseChanged("LIVE")
                    local summary = { xp = 0, levelBefore = 1, levelAfter = 1, weapons = {}, medals = {}, unlocks = {} }
                    lib._PostmatchUnlockFacts(summary)
                    expect(summary.sequenceUnlocks).to.beNil()
                    expect(#summary.unlocks).to.equal(0)
                end
            end
        },
        {
            name = "Real legacy receiver preserves overview rows without promoting cold-join perks into the sequence",
            func = function()
                local cold = receiveUnlockSummary(false)
                expect(cold.xp).to.equal(0)
                expect(cold.unlocks).to.deepEqual({ "perks:already_open" })
                expect(cold.sequenceUnlocks).to.beNil()
                local warm = receiveUnlockSummary(true)
                expect(warm.unlocks).to.deepEqual({ "perks:new_perk" })
                expect(warm.sequenceUnlocks).to.deepEqual({ { key = "perks:new_perk", level = 2 } })
            end
        },
        {
            name = "Weapon gains include exact XP without a level, sorted and bounded, not a replaced upload",
            func = function()
                local lib = prog()
                local ply = {} --[[@as Player]]
                local store = lib._NewStore({ publish = function() end, medalsOf = function() end,
                    read = function() return nil end })
                lib._SetState(store, ply, { xp = 100, weapons = { pistol = 30 } })
                lib._Track(store, ply, 25, "pistol")
                local state = lib._StateOf(store, ply)
                state.xp = 125
                state.weapons.pistol = 55
                for i = 1, 40 do
                    local class = string.format("w%02d", i)
                    lib._Track(store, ply, i, class)
                    state.weapons[class] = i
                    state.xp = state.xp + i
                end
                lib._Track(store, ply, 90, "replaced")
                state.weapons.replaced = 1000
                local summary = lib._Summary(store, ply)
                local tail = assert(summary.postmatch)
                expect(#summary.weapons).to.equal(0)
                expect(#tail.weapons).to.equal(32)
                expect(tail.weapons[1].class).to.equal("w40")
                expect(tail.weapons[16].class).to.equal("pistol")
                expect(tail.weapons[16].xpBefore).to.equal(30)
                expect(tail.weapons[16].xpAfter).to.equal(55)
                expect(tail.weapons[16].finish.level).to.equal(tail.weapons[16].start.level)
                expect(tail.account == nil).to.beTrue()
            end
        }
    }
}
