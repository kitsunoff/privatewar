-- Shared ConVar swap and crash-safe perf profile helper of the weapon-base integrations (04-weapons.md d.7;
-- changes/planned/mwbase-integration.md sections 6.5 and 8.3). Pure cases over fake ConVars and an in-memory
-- backup; the FileBackup case uses a scratch file under data/privatewar/ and removes it.

---Fails the case when a value is nil; returns it narrowed for the type checker.
---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.WeaponConVarsLib
local function lib()
    return must(rawget(PW, "WeaponConVars") --[[@as PW.WeaponConVarsLib?]])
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

---A backup in memory; box.data is what the file would hold, nil when there is none.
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

local scratch = "privatewar/test_weapons_convars.json"

return {
    groupName = "PW weapon ConVar helper",
    cases = {
        {
            name = "ConVars: Swap saves and sets, then restores, and skips missing ConVars",
            func = function()
                local values = { a = "1", b = "0", missing = "1" }
                local current = { a = "0", b = "1" }
                local sets = 0
                local io = fakeIO(current, function() sets = sets + 1 end)
                local swap = newSwap()
                lib().Swap(swap, values, true, io)
                expect(current.a).to.equal("1")
                expect(current.b).to.equal("0")
                expect(current.missing).to.beNil()
                expect(sets).to.equal(2)
                expect(swap.saved).to.deepEqual({ a = "0", b = "1" })
                -- A second swap on changes nothing and keeps the originals.
                lib().Swap(swap, values, true, io)
                expect(sets).to.equal(2)
                expect(swap.saved).to.deepEqual({ a = "0", b = "1" })
                lib().Swap(swap, values, false, io)
                expect(current.a).to.equal("0")
                expect(current.b).to.equal("1")
                expect(current.missing).to.beNil()
                expect(swap.on).to.beFalse()
                expect(next(swap.saved)).to.beNil()
                lib().Swap(swap, values, false, io)
                expect(sets).to.equal(4)
            end
        },
        {
            name = "ConVars: PerfAction maps deck to apply, off to restore and anything else to none",
            func = function()
                expect(lib().PerfAction("deck")).to.equal("apply")
                expect(lib().PerfAction("off")).to.equal("restore")
                expect(lib().PerfAction("default")).to.equal("none")
                expect(lib().PerfAction("")).to.equal("none")
                local values = { a = "1" }
                local copy = lib().PerfValues("deck", values)
                expect(copy).to.deepEqual(values)
                copy.a = "2"
                expect(values.a).to.equal("1")
                expect(lib().PerfValues("off", values)).to.deepEqual({})
                expect(lib().PerfValues("bogus", values)).to.deepEqual({})
            end
        },
        {
            name = "ConVars: ApplyPerf writes the backup once; a second apply keeps the originals",
            func = function()
                local values = { a = "0", b = "0" }
                local current = { a = "5", b = "6" }
                local backup, box = fakeBackup()
                local swap = newSwap()
                lib().ApplyPerf(swap, "deck", values, fakeIO(current), backup)
                expect(current).to.deepEqual(values)
                expect(box.data).to.deepEqual({ a = "5", b = "6" })
                expect(box.writes).to.equal(1)
                lib().ApplyPerf(swap, "deck", values, fakeIO(current), backup)
                expect(box.writes).to.equal(1)
                expect(swap.saved).to.deepEqual({ a = "5", b = "6" })
                expect(box.data).to.deepEqual({ a = "5", b = "6" })
                -- off before any deck does nothing.
                local fresh, freshBox = fakeBackup()
                local sets = 0
                local untouched = { a = "5" }
                lib().ApplyPerf(newSwap(), "off", values, fakeIO(untouched, function() sets = sets + 1 end), fresh)
                expect(sets).to.equal(0)
                expect(freshBox.writes).to.equal(0)
            end
        },
        {
            name = "ConVars: RestorePerf restores and removes the backup",
            func = function()
                local values = { a = "0", b = "0" }
                local current = { a = "5", b = "6" }
                local backup, box = fakeBackup()
                local swap = newSwap()
                lib().ApplyPerf(swap, "deck", values, fakeIO(current), backup)
                lib().RestorePerf(swap, values, fakeIO(current), backup)
                expect(current).to.deepEqual({ a = "5", b = "6" })
                expect(swap.on).to.beFalse()
                expect(box.data).to.beNil()
                -- off through ApplyPerf restores the same way; a later player change stays.
                lib().ApplyPerf(swap, "deck", values, fakeIO(current), backup)
                lib().ApplyPerf(swap, "off", values, fakeIO(current), backup)
                expect(current).to.deepEqual({ a = "5", b = "6" })
                expect(box.data).to.beNil()
                current.a = "9"
                lib().ApplyPerf(swap, "off", values, fakeIO(current), backup)
                expect(current.a).to.equal("9")
            end
        },
        {
            name = "ConVars: RecoverPerf restores only known ConVars from the backup and removes it",
            func = function()
                local values = { a = "0", b = "0", gone = "0" }
                local current = { a = "0", b = "0" }
                local backup, box = fakeBackup()
                box.data = { a = "5", b = "6", gone = "7", other = "8" }
                local swap = newSwap()
                expect(lib().RecoverPerf(swap, values, fakeIO(current), backup)).to.equal(2)
                expect(current).to.deepEqual({ a = "5", b = "6" })
                expect(box.data).to.beNil()
                -- Then deck saves the real originals, not the values the crash left behind.
                lib().ApplyPerf(swap, "deck", values, fakeIO(current), backup)
                expect(box.data).to.deepEqual({ a = "5", b = "6" })
                -- While the profile is on (a reload) nothing is recovered.
                expect(lib().RecoverPerf(swap, values, fakeIO(current), backup)).to.equal(0)
                expect(current).to.deepEqual({ a = "0", b = "0" })
                -- No backup: nothing to recover.
                local empty = fakeBackup()
                expect(lib().RecoverPerf(newSwap(), values, fakeIO(current), empty)).to.equal(0)
            end
        },
        {
            name = "ConVars: FileBackup reads nothing when the file is missing and an empty table for broken JSON",
            cleanup = function()
                if file.Exists(scratch, "DATA") then file.Delete(scratch) end
            end,
            func = function()
                if file.Exists(scratch, "DATA") then file.Delete(scratch) end
                local backup = lib().FileBackup(scratch)
                expect(backup.read()).to.beNil()
                backup.write({ a = "5" })
                expect(file.Exists(scratch, "DATA")).to.beTrue()
                expect(backup.read()).to.deepEqual({ a = "5" })
                file.Write(scratch, "{ not json")
                expect(backup.read()).to.deepEqual({})
                backup.remove()
                expect(file.Exists(scratch, "DATA")).to.beFalse()
                backup.remove()
            end
        }
    }
}
