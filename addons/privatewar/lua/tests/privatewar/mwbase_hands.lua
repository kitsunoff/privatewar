-- MW Base hands guard (changes record stim-hands-arc9). With VManip installed MW Base's c_hands draw hook moves
-- LocalPlayer():GetHands() onto the drawing mg_viewmodel, also when that viewmodel belongs to a bot's MW Base weapon:
-- the local hands then follow the bot and vanish from an ARC9 or other non-MW Base viewmodel. The pure rules decide
-- who holds the hands (owner chain of their parent) and when the client glue reattaches them. They need only the
-- addon privatewar-mwbase; without it the cases are skipped with one log line.

---Fails the case when a value is nil; returns it narrowed for the type checker.
---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.MwBaseLib
local function lib()
    return must(rawget(PW, "MwBase") --[[@as PW.MwBaseLib?]])
end

local logged = false

---@return boolean
local function noAddon()
    if rawget(PW, "MwBase") ~= nil then return false end
    if not logged then
        logged = true
        print("[PW] MW Base hands cases SKIPPED: PW.MwBase is missing, the addon privatewar-mwbase is not mounted")
    end
    return true
end

---Plain stand-ins for entities: { player = true } is a player, owner is the owner entity.
---@class PW.TestHandsEnt
---@field player? boolean
---@field owner? PW.TestHandsEnt

---@type PW.MwHandsApi
local api = {
    valid = function(ent) return ent ~= nil end,
    isPlayer = function(ent) return (ent --[[@as PW.TestHandsEnt]]).player == true end,
    owner = function(ent) return (ent --[[@as PW.TestHandsEnt]]).owner end
}

---@param holder any
---@param me any
---@param over? table<string, any>
---@return PW.MwHandsFacts
local function facts(holder, me, over)
    ---@type PW.MwHandsFacts
    local result = { alive = true, observing = false, hands = true, viewmodel = true, holder = holder, me = me }
    for key, value in pairs(over or {}) do (result --[[@as table<string, any>]])[key] = value end
    return result
end

return {
    groupName = "PW MW Base hands guard",
    cases = {
        {
            name = "Hands: the holder of a viewmodel is its owning player",
            func = function()
                if noAddon() then return end
                local me = { player = true }
                expect(lib()._HandsHolder({ owner = me }, api)).to.equal(me)
            end
        },
        {
            name = "Hands: the holder of a bot's MW Base viewmodel is the bot (viewmodel -> weapon -> bot)",
            func = function()
                if noAddon() then return end
                local bot = { player = true }
                local mgViewmodel = { owner = { owner = bot } }
                expect(lib()._HandsHolder(mgViewmodel, api)).to.equal(bot)
            end
        },
        {
            name = "Hands: no parent, an ownerless parent or a dropped weapon's viewmodel have no holder",
            func = function()
                if noAddon() then return end
                expect(lib()._HandsHolder(nil, api)).to.beNil()
                expect(lib()._HandsHolder({}, api)).to.beNil()
                expect(lib()._HandsHolder({ owner = {} }, api)).to.beNil()
            end
        },
        {
            name = "Hands: the owner chain stops after three links",
            func = function()
                if noAddon() then return end
                local deep = { owner = { owner = { owner = { owner = { player = true } } } } }
                expect(lib()._HandsHolder(deep, api)).to.beNil()
            end
        },
        {
            name = "Hands: hands held by a bot are misplaced and reattached",
            func = function()
                if noAddon() then return end
                local me, bot = { player = true }, { player = true }
                expect(lib()._HandsMisplaced(facts(bot, me))).to.beTrue()
            end
        },
        {
            name = "Hands: hands without a holder are reattached while alive",
            func = function()
                if noAddon() then return end
                expect(lib()._HandsMisplaced(facts(nil, { player = true }))).to.beTrue()
            end
        },
        {
            name = "Hands: hands on the local viewmodel or the local MW Base viewmodel stay where they are",
            func = function()
                if noAddon() then return end
                local me = { player = true }
                local localViewmodel = { owner = me }
                local localMgViewmodel = { owner = { owner = me } }
                expect(lib()._HandsMisplaced(facts(lib()._HandsHolder(localViewmodel, api), me))).to.beFalse()
                expect(lib()._HandsMisplaced(facts(lib()._HandsHolder(localMgViewmodel, api), me))).to.beFalse()
            end
        },
        {
            name = "Hands: dead, observing (spectator in-eye hands) or without hands or viewmodel: never touched",
            func = function()
                if noAddon() then return end
                local me, bot = { player = true }, { player = true }
                expect(lib()._HandsMisplaced(facts(bot, me, { alive = false }))).to.beFalse()
                expect(lib()._HandsMisplaced(facts(bot, me, { observing = true }))).to.beFalse()
                expect(lib()._HandsMisplaced(facts(bot, me, { hands = false }))).to.beFalse()
                expect(lib()._HandsMisplaced(facts(bot, me, { viewmodel = false }))).to.beFalse()
            end
        }
    }
}
