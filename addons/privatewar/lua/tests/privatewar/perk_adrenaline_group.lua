local loadout = assert(PW.Loadout)

---@return Player
local function actor()
    return {} --[[@as Player]]
end

---@param value PW.Loadout
---@return PW.LoadoutClassStatus
local function classStatus(value)
    local ctx = loadout._Context(function() return nil end, loadout._RegistryLookup)
    return loadout._ClassStatus(PW._Loadout.slots, value, ctx, function(repaired)
        return loadout.Validate(actor(), repaired)
    end)
end

return {
    groupName = "PW Adrenaline group and existing class refs",
    cases = {
        {
            name = "Ordinary group 2 can pick Adrenaline or Scavenger but not both",
            func = function()
                local ply = actor()
                expect(loadout.Validate(ply, { perk2 = "adrenaline" })).to.beTrue()
                expect(loadout.Validate(ply, { perk2 = "scavenger" })).to.beTrue()
                local ok, reason = loadout.Validate(ply, { perk2 = { "adrenaline", "scavenger" } })
                expect(ok).to.beFalse()
                expect(reason).to.equal("slot perk2 holds at most 1")
                expect(loadout.Cost({ perk2 = "adrenaline" })).to.equal(1)
                expect(loadout.Cost({ perk2 = "scavenger" })).to.equal(1)
            end
        },
        {
            name = "Old custom Adrenaline in group 3 stays unchanged and unavailable, not moved or removed",
            func = function()
                local old = { perk2 = "sleight_of_hand", perk3 = "adrenaline" }
                local status = classStatus(old)
                expect(status.available).to.beFalse()
                expect(status.reason).to.equal("adrenaline is a group 2 perk, slot perk3 takes group 3")
                expect(status.removed).to.deepEqual({})
                expect(status.loadout).to.deepEqual({ perk2 = "sleight_of_hand", perk3 = "adrenaline" })
                expect(old).to.deepEqual(status.loadout)
            end
        },
        {
            name = "Built-in default and existing preset refs keep valid group picks and the same budget",
            func = function()
                local registry = assert(PW.Classes)
                local default = loadout.Default()
                expect(loadout.Validate(actor(), default)).to.beTrue()
                expect(loadout.Cost(default)).to.equal(8)
                expect(default.perk2).to.equal("sleight_of_hand")
                expect(default.perk3).to.equal("continuity")
                for _, id in ipairs({ "assault", "close_quarters", "run_and_gun" }) do
                    local value = assert(registry.Get(id)).Loadout --[[@as PW.Loadout]]
                    local status = classStatus(value)
                    expect(status.available).to.beTrue()
                    expect(status.removed).to.deepEqual({})
                    expect(loadout.Cost(value)).to.equal(8)
                    expect(value.perk2).to.equal("sleight_of_hand")
                    expect(value.perk3).to.equal("continuity")
                end
            end
        },
        {
            name = "Mounted bot providers retain one valid perk per group and ordinary perk costs",
            func = function()
                for _, module in ipairs({ "Arc9BotLoadouts", "TfaBotLoadouts", "MwBaseBotLoadouts" }) do
                    local provider = rawget(PW, module) --[[@as { Perks: table<string, string[]> }?]]
                    if provider == nil then continue end
                    for _, trio in pairs(provider.Perks) do
                        local value = { perk1 = trio[1], perk2 = trio[2], perk3 = trio[3] }
                        expect(loadout.Validate(actor(), value)).to.beTrue()
                        expect(loadout.Cost(value)).to.equal(3)
                    end
                end
            end
        }
    }
}
