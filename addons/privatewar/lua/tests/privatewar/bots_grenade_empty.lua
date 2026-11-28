-- A bot never stays on an unusable weapon (changes/planned/snd-bot-behaviour.md step 1; maintainer decisions
-- 2026-11-28: keep the grenade switch for the throw, fix the return and add the guard). Pure cases: the weapon
-- picker PW.BotTactics.UsableWeapon, the guard PW.BotTactics.WeaponGuard over a fake intent and facts, the melee
-- behaviour's previous weapon, and the bot throw switch-back decision PW.Equipment._BotReturnDue driven through a
-- simulated deferred weapon switch (a weapon base that completes the switch only after its holster time).

local rifle, pistol, knife = "arc9_rifle", "weapon_pistol", "weapon_crowbar"
local frag, flash = "weapon_pw_frag", "weapon_pw_flash"
local fakeBot = {} --[[@as Player]]

---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.BotTacticsLib
local function tactics() return must(PW.BotTactics) end

---@return PW.EquipmentLib
local function equipment() return must(PW.Equipment) end

---@param class string
---@param clip integer
---@param reserve integer
---@return PW.BotWeaponEntry
local function gun(class, clip, reserve)
    return { class = class, kind = "gun", grenade = false, clip = clip, capacity = 30, reserve = reserve }
end

---@param class string
---@param ammo integer
---@return PW.BotWeaponEntry
local function grenade(class, ammo)
    return { class = class, grenade = true, clip = -1, capacity = 0, reserve = ammo }
end

---@return PW.BotWeaponEntry
local function melee()
    return { class = knife, kind = "melee", grenade = false, clip = -1, capacity = 0, reserve = 0 }
end

---@param over table<string, any>
---@return PW.BotWeaponFacts
local function picker(over)
    ---@type table<string, any>
    local f = { active = frag, weapons = { gun(rifle, 30, 90), gun(pistol, 12, 24), melee(), grenade(frag, 0),
        grenade(flash, 1) }, previous = rifle }
    for k, v in pairs(over) do f[k] = v end
    return f --[[@as PW.BotWeaponFacts]]
end

---Facts with the weapon list; the active weapon defaults to an empty frag.
---@param over table<string, any>?
---@return PW.BotCombatFacts
local function facts(over)
    ---@type table<string, any>
    local f = { at = 1000, pos = Vector(0, 0, 0), health = 100, maxHealth = 100, clip = -1, capacity = 0,
        reserve = 0, reloading = false, lethal = 0, profile = tactics().ProfileFor(nil, nil, "regular"),
        active = frag, activeGrenade = true, melee = knife, lastUsable = rifle,
        weapons = { gun(rifle, 30, 90), melee(), grenade(frag, 0) } }
    for k, v in pairs(over or {}) do f[k] = v end
    return f --[[@as PW.BotCombatFacts]]
end

---A fake brain ctx over a board with the facts.
---@param f PW.BotCombatFacts
---@return PW.BotBrainCtx, PW.BotBoard
local function fakeCtx(f)
    ---@type PW.BotBoard
    local board = { bot = fakeBot, tactics = f, contacts = {}, memory = {}, intent = { buttons = 0 } }
    ---@type table<string, any>
    local ctx = { bot = "bot", board = board, now = 1000, state = {}, contacts = {}, memory = {} }
    function ctx.Intent() return must(board.intent) end
    function ctx.ClearGoal() end
    function ctx.SetTarget(_, ent) board.target = ent end
    return ctx --[[@as PW.BotBrainCtx]], board
end

---@return PW.BotBehavior
local function meleeBehavior()
    return must(must(PW.BotBehaviors).Get("melee")) --[[@as PW.BotBehavior]]
end

---Simulates the bot path after a throw: the weapon base completes the switch to the grenade only after `holster`
---seconds; the checks run every BotPoll seconds. Returns the class held at the end and the number of checks.
---@param holster number
---@param thrown boolean
---@return string, integer, string
local function simulate(holster, thrown)
    local lib = equipment()
    local active, checks, last = rifle, 0, "wait"
    local hold = thrown and lib.BotHold or 0
    local t = 0
    while true do
        t = t + lib.BotPoll
        checks = checks + 1
        if t >= holster and active == rifle and last ~= "return" then active = frag end
        last = lib._BotReturnDue(t, active == frag, hold, lib.BotPollMax)
        if last == "return" then
            active = rifle
            return active, checks, last
        end
        if last == "stop" then return active, checks, last end
        if checks > 100 then error("the poll never stopped") end
    end
end

return {
    groupName = "PW bots empty grenade guard",
    cases = {
        {
            name = "UsableWeapon: an empty or loaded active grenade returns the previous gun (bots never fire it)",
            func = function()
                local lib = tactics()
                expect(lib.UsableWeapon(picker({}))).to.equal(rifle)
                expect(lib.UsableWeapon(picker({ active = flash }))).to.equal(rifle)
                local thrown = { class = "weapon_frag", kind = "throwable", grenade = false, clip = -1, capacity = 0,
                    reserve = 2 }
                local weapons = picker({}).weapons
                weapons[#weapons + 1] = thrown
                expect(lib.UsableWeapon(picker({ active = "weapon_frag", weapons = weapons }))).to.equal(rifle)
            end
        },
        {
            name = "UsableWeapon: nil during the throw window and for a usable active weapon",
            func = function()
                local lib = tactics()
                expect(lib.UsableWeapon(picker({ throwing = true }))).to.beNil()
                expect(lib.UsableWeapon(picker({ active = rifle }))).to.beNil()
                expect(lib.UsableWeapon(picker({ active = knife }))).to.beNil()
                expect(lib.UsableWeapon(picker({ active = pistol, previous = rifle }))).to.beNil()
            end
        },
        {
            name = "UsableWeapon: a grenade previous is skipped; a dry gun gives the other gun; then melee; then nil",
            func = function()
                local lib = tactics()
                expect(lib.UsableWeapon(picker({ previous = frag }))).to.equal(rifle)
                expect(lib.UsableWeapon(picker({ previous = flash }))).to.equal(rifle)
                local dry = { gun(rifle, 0, 0), gun(pistol, 3, 0), melee(), grenade(frag, 2) }
                expect(lib.UsableWeapon(picker({ active = rifle, previous = rifle, weapons = dry }))).to.equal(pistol)
                local meleeOnly = { gun(rifle, 0, 0), melee(), grenade(frag, 2) }
                expect(lib.UsableWeapon(picker({ active = frag, weapons = meleeOnly }))).to.equal(knife)
                expect(lib.UsableWeapon(picker({ active = frag, weapons = { gun(rifle, 0, 0), grenade(frag, 3) } })))
                    .to.beNil()
                expect(lib.UsableWeapon(picker({ active = rifle, weapons = { gun(rifle, 0, 5) } }))).to.beNil()
            end
        },
        {
            name = "UsableWeapon: a grenade is never selected, whatever its ammo",
            func = function()
                local lib = tactics()
                for _, active in ipairs({ frag, flash, rifle, knife }) do
                    for _, previous in ipairs({ frag, flash, rifle }) do
                        for ammo = 0, 2 do
                            local weapons = { gun(rifle, 0, 0), grenade(frag, ammo), grenade(flash, ammo) }
                            local pick = lib.UsableWeapon(picker({ active = active, previous = previous,
                                weapons = weapons }))
                            expect(pick ~= frag and pick ~= flash).to.beTrue()
                        end
                    end
                end
            end
        },
        {
            name = "Guard: an empty active grenade writes the gun; the write is cleared once the gun is active",
            func = function()
                local lib = tactics()
                local f = facts()
                local intent = { buttons = 0 } --[[@as PW.BotIntent]]
                expect(lib.WeaponGuard(intent, f, false, false)).to.equal(rifle)
                expect(intent.weapon).to.equal(rifle)
                expect(f.guardWeapon).to.equal(rifle)
                lib.WeaponGuard(intent, f, false, false)
                expect(intent.weapon).to.equal(rifle)
                f.active, f.activeGrenade = rifle, false
                expect(lib.WeaponGuard(intent, f, false, false)).to.beNil()
                expect(intent.weapon).to.beNil()
                expect(f.guardWeapon).to.beNil()
                expect(f.lastUsable).to.equal(rifle)
            end
        },
        {
            name = "Guard: a melee-owned intent.weapon is never overwritten or cleared",
            func = function()
                local lib = tactics()
                local f = facts({ guardWeapon = rifle })
                local intent = { buttons = 0, weapon = knife } --[[@as PW.BotIntent]]
                expect(lib.WeaponGuard(intent, f, true, false)).to.beNil()
                expect(intent.weapon).to.equal(knife)
                f.active, f.activeGrenade = knife, false
                lib.WeaponGuard(intent, f, true, false)
                expect(intent.weapon).to.equal(knife)
            end
        },
        {
            name = "Guard: the throw window is left alone and a pending guard write does not fight the throw",
            func = function()
                local lib = tactics()
                local f = facts({ guardWeapon = rifle })
                local intent = { buttons = 0, weapon = rifle } --[[@as PW.BotIntent]]
                expect(lib.WeaponGuard(intent, f, false, true)).to.beNil()
                expect(intent.weapon).to.beNil()
                expect(f.guardWeapon).to.beNil()
                local foreign = { buttons = 0, weapon = pistol } --[[@as PW.BotIntent]]
                local other = facts({ weapons = { gun(rifle, 30, 90), gun(pistol, 5, 0), grenade(frag, 0) } })
                expect(lib.WeaponGuard(foreign, other, false, false)).to.beNil()
                expect(foreign.weapon).to.equal(pistol)
                local stale = { buttons = 0, weapon = frag } --[[@as PW.BotIntent]]
                expect(lib.WeaponGuard(stale, facts(), false, false)).to.equal(rifle)
                expect(stale.weapon).to.equal(rifle)
            end
        },
        {
            name = "Melee: OnStart with an active grenade does not store it; OnEnd leaves no sticky intent.weapon",
            func = function()
                local def, lib = meleeBehavior(), tactics()
                local f = facts()
                local ctx, board = fakeCtx(f)
                must(def.OnStart)(def, fakeBot, ctx)
                expect(must(ctx.state).previous).to.beNil()
                expect(must(board.intent).weapon).to.equal(knife)
                f.active, f.activeGrenade = knife, false
                must(def.OnEnd)(def, fakeBot, ctx)
                local intent = must(board.intent)
                expect(intent.weapon).to.equal(rifle)
                f.active = rifle
                lib.WeaponGuard(intent, f, false, false)
                expect(intent.weapon).to.beNil()
                local gunFirst = facts({ active = pistol, activeGrenade = false,
                    weapons = { gun(rifle, 30, 90), gun(pistol, 5, 5), melee() } })
                local ctx2, board2 = fakeCtx(gunFirst)
                must(def.OnStart)(def, fakeBot, ctx2)
                expect(must(ctx2.state).previous).to.equal(pistol)
                must(def.OnEnd)(def, fakeBot, ctx2)
                expect(must(board2.intent).weapon).to.equal(pistol)
            end
        },
        {
            name = "Melee: a bot holding a grenade counts as dry and rushes a close enemy",
            func = function()
                local lib = tactics()
                local f = facts()
                expect(lib.MeleeWanted(lib.Config.meleeRush - 1, f)).to.beTrue()
                f.activeGrenade = false
                f.active, f.clip, f.capacity, f.reserve = rifle, 30, 30, 90
                expect(lib.MeleeWanted(lib.Config.meleeRush - 1, f)).to.equal(lib.MeleeWanted(lib.Config.meleeRange
                    + 1, f))
            end
        },
        {
            name = "Bot throw: a deferred switch to the grenade still ends on the previous weapon; the poll is bounded",
            func = function()
                local lib = equipment()
                expect(lib.BotPoll > 0 and lib.BotPollMax >= 2).to.beTrue()
                local instant, checks = simulate(0, true)
                expect(instant).to.equal(rifle)
                expect(checks * lib.BotPoll >= lib.BotHold).to.beTrue()
                local deferred, deferredChecks, outcome = simulate(1.2, true)
                expect(deferred).to.equal(rifle)
                expect(outcome).to.equal("return")
                expect(deferredChecks * lib.BotPoll >= 1.2).to.beTrue()
                local never, neverChecks, ended = simulate(math.huge, true)
                expect(never).to.equal(rifle)
                expect(ended).to.equal("stop")
                expect(neverChecks * lib.BotPoll <= lib.BotPollMax + lib.BotPoll).to.beTrue()
                expect(lib._BotReturnDue(0.1, true, lib.BotHold, lib.BotPollMax)).to.equal("wait")
                expect(lib._BotReturnDue(0.1, true, 0, lib.BotPollMax)).to.equal("return")
                expect(lib._BotReturnDue(lib.BotPollMax, true, lib.BotHold, lib.BotPollMax)).to.equal("return")
            end
        },
        {
            name = "Bot throw: the throw window lasts while the poll runs and ends with it",
            func = function()
                local lib = equipment()
                local saved = PW._Equipment
                local clock = 10
                PW._Equipment = must(lib._NewStore)({ clock = function() return clock end })
                local ok, err = pcall(function()
                    local ply = {} --[[@as Player]]
                    local s = must(PW._Equipment)
                    expect(must(lib.BotThrowing)(ply)).to.beFalse()
                    s.throwing[ply] = 10 + lib.BotPollMax
                    expect(must(lib.BotThrowing)(ply)).to.beTrue()
                    expect(must(lib.BotThrowing)(ply, 10 + lib.BotPollMax)).to.beFalse()
                    clock = 20
                    expect(must(lib.BotThrowing)(ply)).to.beFalse()
                end)
                PW._Equipment = saved
                if not ok then error(err) end
            end
        }
    }
}
