-- Selection, targeting and the activation transaction use the same server library as both definitions.
local function ai()
    return assert(assert(PW.Streaks)._AI)
end

---@param id string
---@return PW.Streak
local function definition(id)
    return assert(PW.Registries.streaks.Get(id)) --[[@as PW.Streak]]
end

---@type PW.StreaksStore?
local previous
---@type table<PW.StreakInstance, true>?
local active
---@type PW.RevealJam[]?
local jams
local owner = { IsValid = function() return true end, IsBot = function() return false end } --[[@as Player]]

return {
    groupName = "PW AI streaks",
    beforeEach = function()
        local lib = assert(PW.Streaks)
        previous, active = PW._Streaks, lib._Instances
        if PW._Reveal ~= nil then jams = PW._Reveal.jams end
        lib._Instances = {}
    end,
    afterEach = function()
        local lib = assert(PW.Streaks)
        for inst in pairs(assert(lib._Instances)) do inst:Remove() end
        lib._Instances = active
        if PW._Reveal ~= nil and jams ~= nil then PW._Reveal.jams = jams end
        PW._Streaks = previous
    end,
    cases = {
        {
            name = "Cold Blooded: slot three, no damage multiplier, no other owner or stale lock",
            func = function()
                local perk = assert(PW.Registries.perks.Get("cold_blooded")) --[[@as PW.Perk]]
                expect(perk.Group).to.equal(3)
                expect(perk.Cost).to.equal(1)
                expect(perk.Stats == nil).to.beTrue()
                local other = {} --[[@as Player]]
                local equipped = true
                stub(assert(PW.Perks), "Get").with(function(ply)
                    return equipped and ply == other and { "ghost", "cold_blooded" } or {}
                end)
                expect(ai().Protected(owner)).to.beFalse()
                expect(ai().Protected(other)).to.beTrue()
                equipped = false
                expect(ai().Protected(other)).to.beFalse()
            end
        },
        {
            name = "AI targeting: reject owner, ally, dead and protected even on a retained target; accept FFA enemy",
            func = function()
                local target = {} --[[@as Player]]
                local eligible = ai().Eligible
                expect(eligible(owner, owner, true, true, false)).to.beFalse()
                expect(eligible(owner, target, true, false, false)).to.beFalse()
                expect(eligible(owner, target, false, true, false)).to.beFalse()
                expect(eligible(owner, target, true, true, false)).to.beTrue()
                expect(eligible(owner, target, true, true, true)).to.beFalse()
            end
        },
        {
            name = "AI targeting: blocked candidates cannot starve a later visible opponent; bounded checks",
            func = function()
                local attempts = 0
                local function visible(index)
                    attempts = attempts + 1
                    return index == 7
                end
                local choose = ai().Choose
                local found, cursor = choose(9, 1, visible)
                expect(found == nil).to.beTrue()
                expect(attempts).to.equal(4)
                found = choose(9, cursor, visible)
                expect(found).to.equal(7)
                expect(choose(0, 1, visible) == nil).to.beTrue()
                expect(attempts).to.equal(7)
            end
        },
        {
            name = "AI catalogue: both costs and score equivalents, mounted models and presentation",
            func = function()
                for id, kills in pairs({ sentry = 5, attack_helicopter = 9 }) do
                    local def = definition(id)
                    expect(def.Kills).to.equal(kills)
                    expect(def.Score).to.equal(kills * assert(PW.Streaks).ScorePerKill)
                    expect(util.IsValidModel(assert(def.AIModel))).to.beTrue()
                    expect(#assert(def.Description) > 0).to.beTrue()
                    expect(assert(def.Duration) > 0).to.beTrue()
                end
            end
        },
        {
            name = "AI deployment: failed ground or flight preflight leaves inventory untouched",
            func = function()
                local lib = assert(PW.Streaks)
                PW._Streaks = assert(lib._NewStore)({ lookup = definition, phase = function() return "LIVE" end,
                    alive = function() return true end, publish = function() end })
                stub(ai(), "Sentry").returns(nil)
                stub(ai(), "Flight").returns(nil)
                for _, id in ipairs({ "sentry", "attack_helicopter" }) do
                    expect(assert(lib.Give)(owner, id)).to.beTrue()
                    expect(assert(lib.Use)(owner, id)).to.beFalse()
                end
                expect(lib.Inventory(owner)).to.deepEqual({ "sentry", "attack_helicopter" })
            end
        },
        {
            name = "AI damage is attributed inside the non-chaining streak context and restored after the hit",
            func = function()
                local lib = assert(PW.Streaks)
                local observed = ""
                local target = { TakeDamage = function(_, amount, attacker, inflictor)
                    if amount == 12 and attacker == owner and inflictor ~= owner and assert(lib.IsDamage)() then
                        observed = assert(lib.DamageStreakId)() or ""
                    end
                end } --[[@as Player]]
                ai().Hit("sentry", 12, owner, {} --[[@as Entity]], target)
                expect(observed).to.equal("sentry")
                expect(assert(lib.IsDamage)()).to.beFalse()
            end
        },
        {
            name = "AI cleanup: end and abort retire the actual deployed props and their instance owners",
            func = function()
                local lib = assert(PW.Streaks)
                local module = assert(PW.Modules.GetStored("streaks"))
                PW._Streaks = assert(lib._NewStore)({ lookup = definition, phase = function() return "LIVE" end,
                    alive = function() return true end, publish = function() end })
                local start = Vector(0, 0, 300)
                local plan = { start = start, station = start, facing = Angle(), team = 1 }
                stub(ai(), "Sentry").returns(plan)
                stub(ai(), "Flight").returns(plan)
                for _, id in ipairs({ "sentry", "attack_helicopter" }) do
                    expect(assert(lib.Give)(owner, id)).to.beTrue()
                    expect(assert(lib.Use)(owner, id)).to.beTrue()
                    local inst = assert(next(assert(lib._Instances)))
                    local prop = assert(inst.AIProp)
                    expect(IsValid(prop)).to.beTrue()
                    if id == "sentry" then PW.Call(module, "PW_MatchEnd", {})
                    else PW.Call(module, "PW_MatchEnd", nil) end
                    expect(inst:IsValid()).to.beFalse()
                    expect(next(assert(lib._Instances)) == nil).to.beTrue()
                    inst:Remove()
                    expect(not IsValid(prop) or prop:IsMarkedForDeletion()).to.beTrue()
                end
            end
        }
    }
}
