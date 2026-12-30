-- Specialist extends T-4.4 and T-4.6; the ordinary perk, streak and Continuity suites remain unchanged.
-- Drive the actual module notifications and perk instances with isolated player, score and publication seams.

local streaks, perks = assert(PW.Streaks), assert(PW.Perks)
local probeHook = "PW_TestSpecialistInstance"
local testHook = "PW.TestSpecialistRuntime"
local held = "pwt_specialist_classic"
local first, second, third = "pwt_z_specialist", "pwt_a_specialist", "pwt_m_specialist"
local base = "pwt_specialist_base"

---@class PW.TestSpecialistTier
---@field id? string
---@field cost integer
---@field state string

---@class PW.TestSpecialistView
---@field generation integer
---@field earn string
---@field progress number
---@field tiers PW.TestSpecialistTier[]

---@class PW.TestSpecialistActor
---@field ply Player
---@field alive boolean
---@field frozen boolean
---@field spectating boolean
---@field denied? string
---@field published table<string, any>

---@class PW.TestSpecialistRecord
---@field actor table<Player, PW.TestSpecialistActor>
---@field earn "score"|"kills"
---@field persist boolean
---@field chain boolean
---@field phase string
---@field defs table<string, PW.Perk>
---@field equipped table<Player, table<string, PW.Instance[]>>
---@field unequipped table<PW.Instance, integer>
---@field probes table<PW.Instance, integer>
---@field sources table<PW.Instance, string>
---@field kills table<PW.Instance, integer>
---@field notices { owner: Player, id: string, instance: PW.Instance, admitted: boolean }[]
---@field classicNotices Player[]
---@field classicActivations integer
---@field classicInstance? PW.Instance
local test

---@param id string
---@return PW.Entity
local function module(id)
    return assert(PW.Modules.Get(id))
end

---@param id string
---@param mult number
---@param fails? boolean
---@return PW.Perk
local function definition(id, mult, fails)
    return {
        Name = id, ClassName = id, Group = 1, Stats = { reload_time = mult },
        OnEquip = function(self, owner)
            local playerPerks = test.equipped[owner] or {}
            test.equipped[owner] = playerPerks
            local instances = playerPerks[id] or {}
            playerPerks[id] = instances
            instances[#instances + 1] = self
            test.sources[self] = rawget(self, "PerkSource") or self.PerkSource
            self:Hook(probeHook, function(inst) test.probes[inst] = (test.probes[inst] or 0) + 1 end)
            self:Timer(60, 1, function() end)
            if fails then error("expected Specialist constructor failure") end
        end,
        OnUnequip = function(self) test.unequipped[self] = (test.unequipped[self] or 0) + 1 end,
        OnKill = function(self) test.kills[self] = (test.kills[self] or 0) + 1 end
    }
end

---@return PW.TestSpecialistActor
local function actor()
    local a = { alive = true, frozen = false, spectating = false, published = {} }
    a.ply = {
        IsValid = function() return true end,
        IsPlayer = function() return true end,
        Alive = function() return a.alive end,
        IsBot = function() return false end,
        Team = function() return a.spectating and TEAM_SPECTATOR or 1 end,
        GetObserverMode = function() return a.spectating and OBS_MODE_ROAMING or OBS_MODE_NONE end,
        GetNW2Bool = function(_, key, default)
            if key == "pw_spectating" then return a.spectating end
            return default
        end
    } --[[@as Player]]
    test.actor[a.ply] = a
    return a
end

---@param a PW.TestSpecialistActor
---@return PW.TestSpecialistView?
local function view(a)
    local read = rawget(streaks, "Specialist") --[[@as (fun(ply: Player): PW.TestSpecialistView?)?]]
    if read ~= nil then return read(a.ply) end
end

---@param a PW.TestSpecialistActor
---@param id string
---@param index? integer
---@return PW.Instance
local function instance(a, id, index)
    return assert(assert(assert(test.equipped[a.ply])[id])[index or 1])
end

---@param inst PW.Instance
---@return boolean
local function timerAlive(inst)
    for name in pairs(inst._Timers) do if timer.Exists(name) then return true end end
    return false
end

---@param a PW.TestSpecialistActor
---@param loadout PW.Loadout
---@param perksFirst? boolean
local function apply(a, loadout, perksFirst)
    local p, s = module("perks"), module("streaks")
    PW.Call(perksFirst and p or s, "PW_LoadoutGiven", a.ply, loadout)
    PW.Call(perksFirst and s or p, "PW_LoadoutGiven", a.ply, loadout)
end

---@param a PW.TestSpecialistActor
---@param loadout PW.Loadout
---@param perksFirst? boolean
local function spawn(a, loadout, perksFirst)
    a.alive = true
    -- MatchRules calls this before PlayerLoadout when activating an already staged intro actor.
    streaks._OnSpawn(a.ply)
    apply(a, loadout, perksFirst)
end

---@param a PW.TestSpecialistActor
---@param event string
---@param points number
---@param context? table<string, any>
local function award(a, event, points, context)
    PW.Call(module("streaks"), "PW_ScoreEvent", a.ply, event, points, 0, nil, context)
end

---@param a PW.TestSpecialistActor
---@param n integer
local function kills(a, n)
    for _ = 1, n do award(a, "kill", 100) end
end

---@param a PW.TestSpecialistActor
---@param perksFirst boolean
local function death(a, perksFirst)
    a.alive = false
    if perksFirst then assert(perks._OnDeath)(a.ply) end
    streaks._OnDeath(a.ply)
    if not perksFirst then assert(perks._OnDeath)(a.ply) end
end

---@return PW.Loadout
local function specialist()
    -- Same-group rewards intentionally are not in alphabetical order. The dormant Classic set may still exist.
    return { wildcard = "specialist", specialist = { first, second, third }, perk1 = base, streak1 = held }
end

return {
    groupName = "PW Specialist live track and perk lifetime",
    beforeEach = function(state)
        state.perks, state.streaks, state.mode = PW._Perks, PW._Streaks, PW.ActiveMode
        state.instances, state.reveal = streaks._Instances, PW._Reveal
        test = { actor = {}, earn = "kills", phase = "LIVE", persist = false, chain = false, equipped = {},
            unequipped = {}, probes = {}, sources = {}, kills = {}, notices = {}, classicNotices = {},
            classicActivations = 0, defs = {} }
        test.defs[base], test.defs[first] = definition(base, 0.5), definition(first, 0.5)
        test.defs[second], test.defs[third] = definition(second, 0.5), definition(third, 0.5)
        local stock = assert(PW.Registries.perks).Get("continuity")
        test.defs.continuity = stock --[[@as PW.Perk]]
        PW.ActiveMode = nil
        PW._Perks = assert(perks._NewStore)({ lookup = function(id) return test.defs[id] end,
            send = function() end, isPlayer = function(ply) return test.actor[ply] ~= nil end })
        local classic = { ClassName = held, Name = held, Kills = 3, Duration = 60,
            OnEquip = function(self)
                test.classicActivations = test.classicActivations + 1
                test.classicInstance = self
            end } --[[@as PW.Streak]]
        PW._Streaks = assert(streaks._NewStore)({ lookup = function(id) if id == held then return classic end end,
            resolve = function() return { streak1 = held } end,
            publish = function(ply, key, value) test.actor[ply].published[key] = value end,
            phase = function() return test.phase end, alive = function(ply) return test.actor[ply].alive end,
            setting = function(key) return test[key] end, read = function() return 1 end })
        streaks._Instances = setmetatable({}, { __mode = "k" })
        PW._Reveal = assert(streaks._NewRevealStore)({ players = function() return {} end })
        hook.Add("PW_CanUseLoadoutKind", testHook, function(ply, kind)
            if test.actor[ply] ~= nil and test.actor[ply].denied == kind then return false end
        end)
        hook.Add("PW_SpecialistPerkEarned", testHook, function(owner, id, inst)
            local admitted = rawget(perks, "IsEarned") --[[@as (fun(ply: Player, inst: PW.Instance): boolean)?]]
            test.notices[#test.notices + 1] = {
                owner = owner, id = id, instance = inst, admitted = admitted ~= nil and admitted(owner, inst)
            }
        end)
        hook.Add("PW_StreakEarned", testHook, function(owner)
            test.classicNotices[#test.classicNotices + 1] = owner
        end)
    end,
    afterEach = function(state)
        hook.Remove("PW_CanUseLoadoutKind", testHook)
        hook.Remove("PW_SpecialistPerkEarned", testHook)
        hook.Remove("PW_StreakEarned", testHook)
        for ply in pairs(test.actor) do
            assert(perks.Revoke)(ply)
            assert(streaks.Revoke)(ply)
        end
        PW._Perks, PW._Streaks, PW.ActiveMode = state.perks, state.streaks, state.mode
        streaks._Instances, PW._Reveal = state.instances, state.reveal
    end,
    cases = {
        {
            name = "Specialist kills: ordered 2 to 3, 5 to 6 and 8 to 9; three same-group perks, no fourth",
            func = function()
                local a, peer = actor(), actor()
                spawn(a, specialist())
                spawn(peer, { perk1 = base, streak1 = held })
                expect(perks.Get(a.ply)).to.deepEqual({ base })
                kills(a, 2)
                award(a, "headshot", 900)
                award(a, "dom_capture", 900)
                expect(perks.Get(a.ply)).to.deepEqual({ base })
                kills(a, 1)
                expect(perks.Get(a.ply)).to.deepEqual({ base, first })
                kills(a, 2)
                expect(perks.Get(a.ply)).to.deepEqual({ base, first })
                kills(a, 1)
                expect(perks.Get(a.ply)).to.deepEqual({ base, first, second })
                kills(a, 2)
                expect(perks.Get(a.ply)).to.deepEqual({ base, first, second })
                kills(a, 1)
                expect(perks.Get(a.ply)).to.deepEqual({ base, first, second, third })
                kills(a, 7)
                expect(#test.notices).to.equal(3)
                expect(assert(view(a)).progress).to.equal(9)
                expect(streaks.Inventory(a.ply)).to.deepEqual({})
                kills(peer, 3)
                expect(streaks.Inventory(peer.ply)).to.deepEqual({ held })
                expect(test.classicNotices).to.deepEqual({ peer.ply })
                expect(perks.Get(peer.ply)).to.deepEqual({ base })
            end
        },
        {
            name = "Specialist score: 299 to 300, 599 to 600, 899 to 900; objective, bonus and capped multi-crossing",
            func = function()
                test.earn = "score"
                local a, b = actor(), actor()
                spawn(a, specialist(), true)
                for i, step in ipairs({ { "dom_capture", 299, "kc_confirm" }, { "headshot", 299, "snd_plant" },
                    { "assist", 299, "snd_defuse" } }) do
                    award(a, step[1] --[[@as string]], step[2] --[[@as number]])
                    expect(#perks.Get(a.ply)).to.equal(i)
                    award(a, step[3] --[[@as string]], 1)
                    expect(#perks.Get(a.ply)).to.equal(i + 1)
                end
                expect(assert(view(a)).progress).to.equal(900)
                expect(assert(view(a)).earn).to.equal("score")
                expect(assert(view(a)).tiers[2]).to.deepEqual({ id = second, cost = 600, state = "active" })
                spawn(b, specialist())
                award(b, "kc_confirm", 5000)
                award(b, "headshot", 100)
                expect(perks.Get(b.ply)).to.deepEqual({ base, first, second, third })
                expect(assert(view(b)).progress).to.equal(900)
                local ids = { test.notices[4].id, test.notices[5].id, test.notices[6].id }
                expect(ids).to.deepEqual({ first, second, third })
                expect(#test.notices).to.equal(6)
            end
        },
        {
            name = "Incremental grants keep ordinary timers, compose stats and affect only later owner kills",
            func = function()
                local a, peer = actor(), actor()
                spawn(a, specialist())
                spawn(peer, {})
                local ordinary = instance(a, base)
                local give = 0
                stub(assert(PW.Loadout), "Give").with(function() give = give + 1 return {} end)
                kills(a, 2)
                PW.Call(module("perks"), "PW_PlayerKilled", peer.ply, a.ply)
                kills(a, 1)
                expect(perks.Get(a.ply)).to.deepEqual({ base, first })
                local reward = instance(a, first)
                local isEarned = assert(rawget(perks, "IsEarned"))
                    --[[@as fun(ply: Player, inst: PW.Instance): boolean]]
                expect(isEarned(a.ply, reward)).to.beTrue()
                expect(isEarned(a.ply, ordinary)).to.beFalse()
                expect(isEarned(peer.ply, reward)).to.beFalse()
                expect(test.sources[reward]).to.equal("specialist")
                expect(test.notices[1].instance).to.equal(reward)
                expect(test.notices[1].admitted).to.beTrue()
                expect(test.notices[1].owner).to.equal(a.ply)
                expect(test.kills[reward]).to.beNil()
                PW.Call(module("perks"), "PW_PlayerKilled", a.ply, peer.ply)
                expect(test.kills[reward]).to.beNil()
                PW.Call(module("perks"), "PW_PlayerKilled", peer.ply, a.ply)
                expect(test.kills[reward]).to.equal(1)
                expect(test.kills[ordinary]).to.equal(2)
                expect(assert(PW.Stat)(a.ply, "reload_time", 100)).to.equal(25)
                expect(assert(PW.Stat)(peer.ply, "reload_time", 100)).to.equal(100)
                expect(give).to.equal(0)
                expect(ordinary:IsValid()).to.beTrue()
                expect(timerAlive(ordinary)).to.beTrue()
                hook.Run(probeHook)
                expect(test.probes[ordinary]).to.equal(1)
                expect(test.probes[reward]).to.equal(1)
            end
        },
        {
            name = "Trusted duplicate reward or equipped Greed overlap cannot grant twice or move later positions",
            func = function()
                local a = actor()
                spawn(a, { wildcard = { "perk_greed", "specialist" }, perk1 = { base, first },
                    specialist = { first, second, second } })
                kills(a, 5)
                expect(perks.Get(a.ply)).to.deepEqual({ base, first })
                kills(a, 1)
                expect(perks.Get(a.ply)).to.deepEqual({ base, first, second })
                kills(a, 3)
                expect(perks.Get(a.ply)).to.deepEqual({ base, first, second })
                expect(#test.notices).to.equal(1)
                expect(test.notices[1].id).to.equal(second)
            end
        },
        {
            name = "Missing, failed and stale rewards stay inactive; a failed constructor does not block later tiers",
            func = function()
                local a, b = actor(), actor()
                local bad = "pwt_specialist_bad"
                test.defs[bad] = definition(bad, 0.125, true)
                spawn(a, { wildcard = "specialist", specialist = { bad, "pwt_unavailable", third }, perk1 = base })
                kills(a, 3)
                local failed = instance(a, bad)
                expect(failed:IsValid()).to.beFalse()
                expect(timerAlive(failed)).to.beFalse()
                expect(test.unequipped[failed]).to.equal(1)
                expect(assert(PW.Stat)(a.ply, "reload_time", 100)).to.equal(50)
                kills(a, 12)
                expect(perks.Get(a.ply)).to.deepEqual({ base, third })
                expect(#test.equipped[a.ply][bad]).to.equal(1)
                expect(#test.notices).to.equal(1)
                spawn(b, { wildcard = "specialist", specialist = first })
                kills(b, 9)
                expect(perks.Get(b.ply)).to.deepEqual({ first })
                expect(#test.notices).to.equal(2)
                local c = actor()
                local stale = "pwt_specialist_stale"
                local def = definition(stale, 0.5)
                local equip = assert(def.OnEquip)
                def.OnEquip = function(self, owner)
                    equip(self, owner)
                    death(c, false)
                end
                test.defs[stale] = def
                spawn(c, { wildcard = "specialist", specialist = { stale, second, third }, perk1 = base })
                kills(c, 3)
                expect(perks.Get(c.ply)).to.deepEqual({})
                expect(view(c)).to.beNil()
                expect(instance(c, stale):IsValid()).to.beFalse()
                expect(#test.notices).to.equal(2)
            end
        },
        {
            name = "Copied re-give and queued selection are no-ops; changed applied gameplay payload resets",
            func = function()
                local a = actor()
                local applied = specialist()
                spawn(a, applied)
                kills(a, 3)
                local ordinary, reward = instance(a, base), instance(a, first)
                local generation = assert(view(a)).generation
                local resolves = 0
                assert(PW._Streaks).resolve = function() resolves = resolves + 1 return { streak1 = held } end
                apply(a, table.Copy(applied), true)
                kills(a, 2)
                expect(assert(view(a)).generation).to.equal(generation)
                expect(assert(view(a)).progress).to.equal(5)
                expect(ordinary:IsValid()).to.beTrue()
                expect(reward:IsValid()).to.beTrue()
                expect(#test.notices).to.equal(1)
                expect(resolves).to.equal(0)
                apply(a, { wildcard = "specialist", specialist = { first, second, third }, perk1 = base,
                    primary = "weapon_smg1", streak1 = held })
                expect(assert(view(a)).generation).toNot.equal(generation)
                expect(assert(view(a)).progress).to.equal(0)
                expect(perks.Get(a.ply)).to.deepEqual({ base })
                expect(reward:IsValid()).to.beFalse()
                expect(timerAlive(reward)).to.beFalse()
                expect(test.unequipped[reward]).to.equal(1)
            end
        },
        {
            name = "Classic stock is parked and invisible during Specialist; API and stale use ignore the parked index",
            func = function()
                local a = actor()
                local classic = { specialist = { first, second, third }, streak1 = held }
                spawn(a, classic)
                kills(a, 3)
                expect(streaks.Inventory(a.ply)).to.deepEqual({ held })
                expect(view(a)).to.beNil()
                expect(assert(streaks.Give)(a.ply, held)).to.beTrue()
                expect(assert(streaks.Use)(a.ply, held)).to.beTrue()
                local deployed = assert(test.classicInstance)
                apply(a, specialist())
                expect(streaks.Inventory(a.ply)).to.deepEqual({})
                expect(streaks.Set(a.ply)).to.deepEqual({})
                expect(streaks.Progress(a.ply)).to.equal(0)
                expect(a.published[streaks.InventoryKey]).to.equal("")
                expect(assert(streaks.Ready)(a.ply)).to.beNil()
                expect(assert(streaks.Give)(a.ply, held)).to.beFalse()
                expect(assert(streaks.Use)(a.ply, held)).to.beFalse()
                expect(assert(streaks._Receive)(a.ply)).to.beFalse()
                kills(a, 9)
                expect(test.classicNotices).to.deepEqual({ a.ply })
                expect(test.classicActivations).to.equal(1)
                expect(deployed:IsValid()).to.beTrue()
                apply(a, classic, true)
                expect(view(a)).to.beNil()
                expect(perks.Get(a.ply)).to.deepEqual({})
                expect(streaks.Inventory(a.ply)).to.deepEqual({ held })
                expect(assert(streaks._Receive)(a.ply)).to.beTrue()
                expect(test.classicActivations).to.equal(2)
                expect(streaks.Inventory(a.ply)).to.deepEqual({})
            end
        },
        {
            name = "Both death listener orders ignore streaks.persist and either spawn or earned Continuity",
            func = function()
                for _, perksFirst in ipairs({ true, false }) do
                    for _, source in ipairs({ "spawn", "earned", "neither", "setting" }) do
                        local a = actor()
                        local loadout = specialist()
                        if source == "spawn" then loadout.perk3 = "continuity" end
                        if source == "earned" then loadout.specialist = { "continuity", second, third } end
                        test.persist = source == "setting"
                        spawn(a, loadout, perksFirst)
                        kills(a, 5)
                        local id = source == "earned" and "continuity" or first
                        expect(table.HasValue(perks.Get(a.ply), id)).to.beTrue()
                        death(a, perksFirst)
                        kills(a, 3)
                        expect(perks.Get(a.ply)).to.deepEqual({})
                        expect(view(a)).to.beNil()
                        spawn(a, loadout, not perksFirst)
                        kills(a, 2)
                        expect(assert(view(a)).progress).to.equal(2)
                        expect(table.HasValue(perks.Get(a.ply), id)).to.beFalse()
                        kills(a, 1)
                        expect(table.HasValue(perks.Get(a.ply), id)).to.beTrue()
                        expect(assert(view(a)).progress).to.equal(3)
                    end
                end
            end
        },
        {
            name = "Score refuses invalid gain, freeze, spectators, denied roles, match win and disallowed chaining",
            func = function()
                test.earn = "score"
                local a = actor()
                local intro = assert(PW.MatchIntro)
                local originalFreeze = intro.Freezes
                stub(intro, "Freezes").with(function(ply)
                    if ply == a.ply then return a.frozen end
                    return originalFreeze(ply)
                end)
                spawn(a, specialist())
                for _, amount in ipairs({ 0, -500, math.huge, -math.huge, 0 / 0 }) do award(a, "assist", amount) end
                award(a, "match_win", 900)
                award(a, "kill", 900, { streakKill = true })
                assert(streaks.StreakDamage)(function() award(a, "headshot", 900) end)
                a.frozen = true
                award(a, "snd_plant", 900)
                a.frozen, a.spectating = false, true
                award(a, "dom_capture", 900)
                expect(perks.Get(a.ply)).to.deepEqual({ base })
                a.spectating, a.denied = false, "perks"
                award(a, "assist", 900)
                expect(#test.notices).to.equal(0)
                a.denied = nil
                -- Role revocation may have cleared the old plan. A fresh playable life still follows the chain setting.
                death(a, true)
                spawn(a, specialist())
                test.chain = true
                award(a, "kill", 300, { streakKill = true })
                expect(perks.Get(a.ply)).to.deepEqual({ base, first })
            end
        },
        {
            name = "Round and match teardown retire rewards; staged spawn perks survive the next RoundStart",
            func = function()
                local a = actor()
                spawn(a, specialist())
                kills(a, 3)
                local reward = instance(a, first)
                PW.Call(module("streaks"), "PW_RoundEnd", 1, 1, { 1, 0 })
                kills(a, 9)
                expect(reward:IsValid()).to.beFalse()
                expect(view(a)).to.beNil()
                expect(perks.Get(a.ply)).to.deepEqual({ base })
                PW.Call(module("streaks"), "PW_RoundPreparing", 2, true)
                spawn(a, specialist(), true)
                local ordinary = instance(a, base, 2)
                PW.Call(module("streaks"), "PW_RoundStart", 2, true)
                expect(ordinary:IsValid()).to.beTrue()
                expect(assert(view(a)).progress).to.equal(0)
                kills(a, 3)
                expect(perks.Get(a.ply)).to.deepEqual({ base, first })
                local nextReward = instance(a, first, 2)
                PW.Call(module("streaks"), "PW_MatchEnd")
                kills(a, 9)
                expect(nextReward:IsValid()).to.beFalse()
                expect(view(a)).to.beNil()
                expect(#test.notices).to.equal(2)
            end
        }
    }
}
