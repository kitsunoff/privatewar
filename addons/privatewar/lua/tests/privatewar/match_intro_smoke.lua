-- Exercise real readiness and a late bot's single playable life across the intro boundary.
local timerId = "PW.MatchIntroSmoke"
local actorView = Angle(6, 137, 0)
local attacks = bit.bor(IN_ATTACK, IN_ATTACK2)

---@param state table<string, any>
---@param countdown string
---@param stub fun(tbl: table, key: string): GLuaTest_Stub
local function configure(state, countdown, stub)
    ---@type table<string, string>
    local saved = {}
    state.saved = saved
    for name, value in pairs({ pw_prematch_timeout = "0", pw_countdown = countdown }) do
        local cvar = assert(GetConVar(name))
        saved[name] = cvar:GetString()
        cvar:SetString(value)
    end
    local setting = PW.Setting
    stub(PW, "Setting").with(function(id)
        if id == "match.introfreeze" then return 5 end
        if id == "bots.fill" then return 0 end
        return setting(id)
    end)
end

---@param stub fun(tbl: table, key: string): GLuaTest_Stub
local function borrowedPistol(stub)
    local playlist, loadout = assert(PW.Playlist), PW.Loadout
    local unlocks = assert(PW.Unlocks)
    local class = "weapon_pistol"
    local lookup, requirement, unlocked = loadout._RegistryLookup, unlocks.Requirement, unlocks.IsUnlocked
    ---@type PW.LoadoutLookup
    local function fixtureWeapon(kind, id)
        local def = lookup(kind, id)
        if def == nil or kind ~= "weapons" or id ~= class then return def end
        local copy = table.Copy(def) --[[@as table<string, any>]]
        copy.Unlock = 99
        return copy
    end
    stub(loadout, "_RegistryLookup").with(fixtureWeapon)
    stub(unlocks, "Requirement").with(function(ply, kind, id)
        if kind == "weapons" and id == class then return { unlocked = false, reason = "level", level = 99 } end
        return requirement(ply, kind, id)
    end)
    stub(unlocks, "IsUnlocked").with(function(ply, kind, id)
        if kind == "weapons" and id == class then return false, "level" end
        return unlocked(ply, kind, id)
    end)
    ---@type PW.PlaylistWeaponScope
    local scope = { reason = "Native test fixture", members = { [class] = true }, presetLevels = true,
        current = function(id) return id == class end,
        presets = { { ClassName = "playlist_1", Name = "Pistol", Loadout = { secondary = class } } } }
    -- Substitute preflight facts only. AcceptStart, phase publication, PlayerLoadout and engine pickup are real.
    stub(playlist, "_CheckWeaponStart").with(function() return true, nil, scope end)
    local accept = playlist._AcceptStart
    stub(playlist, "_AcceptStart").with(function(mode, map, prepared)
        local store = PW._Playlist
        local old = store.attempt
        store.attempt = { id = "pwt_intro_preset", mode = mode, map = map }
        accept(mode, map, prepared)
        store.attempt = old
    end)
    return class
end

---@class PW.IntroNativeSamples
---@field frozen integer
---@field leaked boolean
---@field looked boolean
---@field moving boolean
---@field drift number

---@param state table<string, any>
---@return PW.IntroNativeSamples
local function observeCommands(state)
    local match = assert(PW.Match)
    local samples = { frozen = 0, leaked = false, looked = false, moving = false, drift = 0 }
    ---@type Vector?
    local initialPos
    hook.Add("SetupMove", timerId, function(ply, _, cmd)
        if ply ~= state.bot then return end
        if match.GetPhase() == "LIVE" then
            samples.moving = samples.moving or math.abs(cmd:GetForwardMove()) > 1
        elseif state.drivingActor and match.GetPhase() == "PREMATCH" then
            samples.frozen = samples.frozen + 1
            local angles = cmd:GetViewAngles()
            samples.looked = samples.looked or math.abs(math.AngleDifference(angles.y, actorView.y)) < 3
            -- Commands reaching this engine callback have already passed through both StartCommand writers.
            local blocked = bit.band(cmd:GetButtons(), attacks) == 0 and cmd:GetForwardMove() == 0
                and cmd:GetSideMove() == 0 and cmd:GetUpMove() == 0
            samples.leaked = samples.leaked or not blocked
            -- Observe successive engine ticks without modifying the command, movement data or player position.
            local pos = ply:GetPos()
            initialPos = initialPos or pos
            samples.drift = math.max(samples.drift, pos:Distance2D(initialPos))
        end
    end)
    return samples
end

---@param id string
---@param invalidateWorld? boolean
local function roundCommit(id, invalidateWorld)
    return function(state)
        local match, intro = assert(PW.Match), assert(PW.MatchIntro)
        expect(match.GetPhase()).to.equal("LOBBY")
        configure(state, "3", stub)
        local actor = assert(player.CreateNextBot("PW intro round commit"))
        assert(IsValid(actor), "round commit fixture requires a bot slot")
        state.bot = actor
        if id == "pw_infection" and player.GetCount() < 2 then
            state.late = assert(player.CreateNextBot("PW intro second contender"))
            assert(IsValid(state.late), "Infection commit fixture requires a second participant")
        end
        local mode = assert(PW.Modes.Get(id)) --[[@as PW.RoundBase]]
        local prepared, spawned, released, roundPhase, liveSpawned, matchStarts = 0, 0, 0, "", 0, 0
        ---@type string[]
        local worldPhases = {}
        ---@type PW.SNDMapData?
        local pinnedMap
        local samePinnedMap, roleBeforeSpawn = true, false
        local lookupClosed, freshReads = false, 0
        if id == "snd" then
            local map = assert(PW.Map)
            local read = map.GetModeData
            stub(map, "GetModeData").with(function(modeId)
                if lookupClosed and modeId == "snd" then freshReads = freshReads + 1 end
                return read(modeId)
            end)
            local snd = assert(PW.SND)
            local activate = snd.Activate
            stub(snd, "Activate").with(function(data)
                local phase = match.GetPhase()
                if phase == "LOBBY" then return activate(data) end -- Readiness precedes the match's map pin.
                worldPhases[#worldPhases + 1] = phase
                if phase == "PREMATCH" then pinnedMap = data end
                samePinnedMap = samePinnedMap and pinnedMap == data
                    and pinnedMap == (mode --[[@as PW.SNDMode]])._SNDMap
                if invalidateWorld and phase == "LIVE" then error("pinned world became blocked") end
                activate(data)
            end)
        end
        hook.Add("PW_MatchStart", timerId, function() matchStarts = matchStarts + 1 end)
        hook.Add("PW_RoundPrepared", timerId, function() prepared = prepared + 1 end)
        hook.Add("PlayerSpawn", timerId, function(ply)
            if ply ~= actor or ply:Team() < 1 or ply:Team() > 2 then return end
            spawned = spawned + 1
            if match.GetPhase() ~= "PREMATCH" then return end
            if id == "pw_infection" then
                roleBeforeSpawn = assert(PW.Infection).Role(actor) ~= nil
            else
                local snd = (mode --[[@as PW.SNDMode]])._SND
                local row = snd ~= nil and snd.roster[assert(PW.SND).Identity(actor)] or nil
                roleBeforeSpawn = row ~= nil and row.team == actor:Team()
            end
        end)
        hook.Add("PW_PlayerSpawned", timerId, function(ply)
            if ply == actor and match.GetPhase() == "LIVE" then liveSpawned = liveSpawned + 1 end
        end)
        hook.Add("PW_IntroFreezeEnd", timerId, function()
            released = released + 1
            -- Finish is invalid in PREMATCH; a reentrant request must not delay LIVE or finish it immediately.
            match.Finish({})
        end)
        hook.Add("PW_RoundStart", timerId, function() roundPhase = match.GetPhase() end)
        state.ownsMatch = match.Start(mode)
        assert(state.ownsMatch, "round mode did not start")
        local limit, entered = CurTime() + 6, false
        timer.Create(timerId, 0.03, 0, function()
            if CurTime() >= limit then fail("round commit did not complete") return end
            if not entered and intro.Freezes(actor) and actor:Alive() and actor:GetObserverMode() == OBS_MODE_NONE then
                expect(match.GetPhase()).to.equal("PREMATCH")
                expect(assert(mode._Rounds).round).to.equal(0)
                expect({ prepared, spawned, liveSpawned }).to.deepEqual({ 1, 1, 0 })
                entered, lookupClosed = true, true
                local stagedSeq = PW._Match.seq
                expect(match._SetPhase("LIVE")).to.beTrue()
                if id == "snd" then
                    expect(worldPhases).to.deepEqual({ "PREMATCH", "LIVE" })
                    expect(samePinnedMap and freshReads == 0).to.beTrue()
                end
                if invalidateWorld then
                    expect(match.GetPhase()).to.equal("LOBBY")
                    expect(PW._Match.seq).to.equal(stagedSeq + 2)
                    expect(intro.Window()).to.beNil()
                    expect((mode --[[@as PW.SNDMode]])._SND).to.beNil()
                    expect(mode._Rounds).to.beNil()
                    expect(actor:GetObserverMode() ~= OBS_MODE_NONE).to.beTrue()
                    expect({ prepared, spawned, released, liveSpawned, matchStarts }).to.deepEqual({ 1, 1, 1, 0, 0 })
                    expect(roundPhase).to.equal("")
                    timer.Remove(timerId)
                    done()
                    return
                end
                expect(match.GetPhase()).to.equal("LIVE")
            end
            if roundPhase == "" then return end
            expect(entered and roleBeforeSpawn).to.beTrue()
            expect(roundPhase).to.equal("LIVE")
            expect(assert(mode._Rounds).round).to.equal(1)
            expect({ prepared, spawned, released, liveSpawned }).to.deepEqual({ 1, 1, 1, 1 })
            expect(actor:Alive() and actor:GetObserverMode() == OBS_MODE_NONE).to.beTrue()
            timer.Remove(timerId)
            done()
        end)
    end
end

---@param latePlacement boolean
local function infectionAbort(latePlacement)
    return function(state)
        local match = assert(PW.Match)
        configure(state, "3", stub)
        state.bot = assert(player.CreateNextBot("PW Infection prepare abort"))
        assert(IsValid(state.bot), "Infection abort fixture requires a bot slot")
        if player.GetCount() < 2 then
            state.late = assert(player.CreateNextBot("PW Infection second contender"))
            assert(IsValid(state.late), "Infection abort fixture requires a second participant")
        end
        local mode = assert(PW.Modes.Get("pw_infection"))
        local reason = "cancel Infection while preparing roles"
        local from = latePlacement and TEAM_UNASSIGNED or 1
        local target, observedTeam = nil --[[@as Player?]], 0
        local changes, starts = 0, 0
        hook.Add("PW_RoundPreparing", timerId, function()
            -- Ensure the infected seed needs the team path exercised by this case.
            for _, ply in ipairs(player.GetAll()) do ply:SetTeam(from) end
        end)
        ---@param ply Player
        local function abortFor(ply)
            target = ply
            match.Abort(reason)
        end
        local teams = assert(PW.Teams)
        if latePlacement then
            hook.Add("PW_SelectLateTeam", timerId, function(ply) abortFor(ply) return 2 end)
            local place = assert(teams.PlaceLate)
            stub(teams, "PlaceLate").with(function(ply)
                local result = place(ply)
                if ply == target then observedTeam = (ply --[[@as Player]]):Team() end
                return result
            end)
        else
            hook.Add("PW_CanChangeTeam", timerId, function(ply, _, to, why)
                if to ~= 2 or why ~= "round_prepare" then return end
                abortFor(ply)
                return true
            end)
            local transition = assert(teams.Transition)
            stub(teams, "Transition").with(function(ply, to, why)
                local ok, note = transition(ply, to, why)
                if ply == target then observedTeam = (ply --[[@as Player]]):Team() end
                return ok, note
            end)
        end
        hook.Add("PW_PlayerTeamChanging", timerId, function() changes = changes + 1 end)
        hook.Add("PW_PlayerTeamChanged", timerId, function() changes = changes + 1 end)
        hook.Add("PW_MatchStart", timerId, function() starts = starts + 1 end)
        state.ownsMatch = match.Start(mode)
        assert(state.ownsMatch, "Infection did not start")
        local limit = CurTime() + 6
        timer.Create(timerId, 0.03, 0, function()
            if CurTime() >= limit then fail("Infection did not roll back the refused team placement") return end
            if match.GetPhase() ~= "LOBBY" or target == nil then return end
            expect(match.GetAbortReason()).to.equal(reason)
            expect({ observedTeam, changes, starts }).to.deepEqual({ from, 0, 0 })
            expect(assert(PW.Infection).State).to.beNil()
            timer.Remove(timerId)
            done()
        end)
    end
end

return {
    groupName = "PW match intro native input",
    afterEach = function(state)
        timer.Remove(timerId)
        local events = { "PlayerSpawn", "PW_PlayerSpawned", "PW_MatchStart", "PW_IntroFreezeEnd", "SetupMove",
            "PW_RoundStart", "PW_RoundEnd", "PW_RoundPreparing", "PW_RoundPrepared", "PW_LoadoutGiven",
            "PW_MatchStartRefused", "PW_CanChangeTeam", "PW_SelectLateTeam", "PW_PlayerTeamChanging",
            "PW_PlayerTeamChanged" }
        for _, event in ipairs(events) do
            hook.Remove(event, timerId)
        end
        if state.ownsMatch then assert(PW.Match).Abort("intro smoke complete") end
        local late = state.late --[[@as Player?]]
        if late ~= nil and IsValid(late) then late:Kick("intro smoke complete") end
        local bot = state.bot --[[@as Player?]]
        if bot ~= nil and IsValid(bot) then
            PW.BotInput.SetScripted(bot, nil)
            bot:Kick("intro smoke complete")
        end
        local saved = state.saved --[[@as table<string, string>?]]
        for name, value in pairs(saved or {}) do assert(GetConVar(name)):SetString(value) end
    end,
    cases = {
        {
            name = "A late TDM bot takes one native first-person life under the PREMATCH lock and keeps it in LIVE",
            async = true,
            timeout = 20,
            func = function(state)
                local lib, match = assert(PW.MatchIntro), assert(PW.Match)
                assert(match.GetPhase() == "LOBBY", "intro smoke needs the lobby")
                configure(state, "5", stub)
                local mode = assert(PW.Modes.Get("tdm")) --[[@as PW.Mode]]
                local spawns, matchStarts, introEnds = 0, 0, 0
                ---@type string[]
                local nativeSpawns = {}
                ---@type string[]
                local loadoutPhases = {}
                hook.Add("PW_LoadoutGiven", timerId, function(ply)
                    if ply == state.bot then loadoutPhases[#loadoutPhases + 1] = match.GetPhase() end
                end)
                local endBeforeGameplay, oldStart = false, mode._StartedAt
                hook.Add("PlayerSpawn", timerId, function(ply)
                    if ply == state.bot and ply:Team() >= 1 and ply:Team() <= 2 then
                        nativeSpawns[#nativeSpawns + 1] = match.GetPhase()
                    end
                end)
                hook.Add("PW_PlayerSpawned", timerId, function(ply)
                    if ply == state.bot then spawns = spawns + 1 end
                end)
                hook.Add("PW_MatchStart", timerId, function() matchStarts = matchStarts + 1 end)
                hook.Add("PW_IntroFreezeEnd", timerId, function()
                    introEnds = introEnds + 1
                    endBeforeGameplay = match.GetPhase() == "PREMATCH" and lib.Window() == nil
                        and #nativeSpawns == 1 and matchStarts == 0 and #loadoutPhases == 0
                        and mode._StartedAt == oldStart
                    local bot = state.bot --[[@as Player?]]
                    -- Stop the scripted intent before it can shoot with the spawn loadout.
                    if bot ~= nil and IsValid(bot) then PW.BotInput.SetScripted(bot, nil) end
                end)
                local samples = observeCommands(state)
                state.ownsMatch = match.Start(mode)
                assert(state.ownsMatch, "TDM did not start")
                local limit, deadline = CurTime() + 12, -1
                local pistol, start, clip = nil --[[@as Weapon?]], vector_origin, 0
                timer.Create(timerId, 0.05, 0, function()
                    local now = CurTime()
                    local bot = state.bot --[[@as Player?]]
                    if now >= limit then
                        if bot ~= nil and IsValid(bot) and pistol ~= nil and IsValid(pistol) then
                            local fmt = "LIVE input did not resume: forward=%s distance=%.1f clip=%d/%d active=%s"
                            fail(string.format(fmt, tostring(samples.moving), bot:GetPos():Distance2D(start),
                                pistol:Clip1(), clip, tostring(bot:GetActiveWeapon())))
                        else
                            fail("TDM did not reach the playable intro smoke sample")
                        end
                        return
                    end
                    if bot == nil then
                        if lib.Window() == nil then return end
                        expect(match.GetPhase()).to.equal("PREMATCH")
                        deadline = match.GetPhaseEnd()
                        expect(deadline > now + 3).to.beTrue()
                        bot = player.CreateNextBot("PW intro late actor")
                        assert(IsValid(bot), "intro smoke requires one free slot")
                        state.bot = bot
                        return -- Let the native PlayerInitialSpawn / PlayerSpawn settle before sampling.
                    end
                    if match.GetPhase() == "PREMATCH" then
                        expect(lib.Freezes(bot)).to.beTrue()
                        expect(match.GetPhaseEnd()).to.equal(deadline)
                        expect(matchStarts + introEnds).to.equal(0)
                        if deadline - now > 2.5 and #nativeSpawns == 0 then return end
                        expect(nativeSpawns).to.deepEqual({ "PREMATCH" })
                        expect(bot:Team() == 1 or bot:Team() == 2).to.beTrue()
                        expect(bot:Alive() and bot:GetObserverMode() == OBS_MODE_NONE).to.beTrue()
                        expect(#bot:GetWeapons()).to.equal(0)
                        if not state.drivingActor then
                            expect(assert(PW.Score).Award(bot, "kill")).to.beFalse()
                            state.drivingActor = true
                            PW.BotInput.SetScripted(bot, { move = Vector(200, 0, 0), buttons = attacks,
                                view = actorView })
                        end
                        return
                    end
                    expect(match.GetPhase()).to.equal("LIVE")
                    expect(lib.Freezes(bot)).to.beFalse()
                    expect(bot:Alive() and bot:GetObserverMode() == OBS_MODE_NONE).to.beTrue()
                    expect(nativeSpawns).to.deepEqual({ "PREMATCH" })
                    expect(loadoutPhases).to.deepEqual({ "LIVE" })
                    expect({ spawns, matchStarts, introEnds }).to.deepEqual({ 1, 1, 1 })
                    if pistol == nil then
                        expect(endBeforeGameplay).to.beTrue()
                        expect(samples.frozen > 0 and samples.looked and not samples.leaked).to.beTrue()
                        expect(samples.drift < 4).to.beTrue()
                        local started = mode._StartedAt or 0
                        expect(started >= deadline and started <= now).to.beTrue()
                        local weapon = bot:GetWeapon("weapon_pistol")
                        if not IsValid(weapon) then
                            fail("LIVE spawn loadout did not give the actor its stock weapon_pistol")
                            return
                        end
                        pistol = weapon
                        start, clip = bot:GetPos(), weapon:Clip1()
                        if clip <= 0 then
                            fail("LIVE actor's native pistol has an empty clip before scripted input")
                            return
                        end
                        bot:SelectWeapon("weapon_pistol")
                        PW.BotInput.SetScripted(bot, { move = Vector(200, 0, 0), buttons = IN_ATTACK,
                            view = Angle(45, bot:EyeAngles().y, 0) })
                        return
                    end
                    if not IsValid(pistol) then
                        fail("LIVE actor lost its native pistol after scripted input began")
                        return
                    end
                    if samples.moving and pistol:Clip1() < clip and bot:GetPos():Distance2D(start) > 4 then
                        timer.Remove(timerId)
                        done()
                    end
                end)
            end
        },
        {
            name = "A borrowed preset arms the real staged TDM actor once in LIVE but blocks ordinary pickup",
            async = true,
            timeout = 10,
            func = function(state)
                local match, intro, loadout = assert(PW.Match), assert(PW.MatchIntro), PW.Loadout
                configure(state, "3", stub)
                local class = borrowedPistol(stub)
                local bot = assert(player.CreateNextBot("PW intro preset actor"))
                assert(IsValid(bot), "preset release needs one free player slot")
                state.bot = bot
                local spawns, unarmed, given = 0, false, 0
                hook.Add("PlayerSpawn", timerId, function(ply)
                    if ply == bot and ply:Team() >= 1 and ply:Team() <= 2 then spawns = spawns + 1 end
                end)
                hook.Add("PW_LoadoutGiven", timerId, function(ply)
                    if ply == bot and match.GetPhase() == "LIVE" and bot:HasWeapon(class) then
                        given = given + 1
                    end
                end)
                local mode = assert(PW.Modes.Get("tdm"))
                state.ownsMatch = match.Start(mode)
                assert(state.ownsMatch, "fixture TDM did not start")
                local limit = CurTime() + 7
                timer.Create(timerId, 0.03, 0, function()
                    if CurTime() >= limit then fail("borrowed-preset actor did not reach LIVE") return end
                    local prepared = spawns == 1 and bot:Alive() and bot:GetObserverMode() == OBS_MODE_NONE
                    if not unarmed and prepared and intro.Freezes(bot) then
                        local resolved = loadout.Resolve(bot)
                        expect(resolved.secondary).to.equal(class)
                        expect(loadout.Give(bot, resolved)).to.deepEqual({})
                        expect(#bot:GetWeapons()).to.equal(0)
                        unarmed = true
                    end
                    if match.GetPhase() ~= "LIVE" then return end
                    expect(unarmed).to.beTrue()
                    expect({ spawns, given }).to.deepEqual({ 1, 1 })
                    expect(bot:HasWeapon(class)).to.beTrue()
                    local playlist = assert(PW.Playlist)
                    local active = assert(playlist._WeaponScope(), "native fixture lost its accepted scope")
                    expect(active.presetLevels == true and active.members[class] == true).to.beTrue()
                    local unlocked = assert(PW.Unlocks).IsUnlocked(bot, "weapons", class)
                    expect(unlocked).to.beFalse()
                    expect(loadout._GivingScopedWeapon(bot, class)).to.beNil()
                    local owner = assert(PW.Modules.Get("playlists"))
                    local handlers = hook.GetTable() --[[@as table<string, table<any, function>>]]
                    expect(handlers.PlayerCanPickupWeapon[owner] ~= nil).to.beTrue()
                    local decide = playlist._CanPickupWeapon
                    expect(decide(class, bot)).to.beFalse()
                    bot:StripWeapon(class)
                    expect(bot:HasWeapon(class)).to.beFalse()
                    local calls, decision = 0, nil --[[@as false?]]
                    rawset(playlist, "_CanPickupWeapon", function(...)
                        calls, decision = calls + 1, decide(...)
                        return decision
                    end)
                    local ok, result = pcall(PW.WeaponAmmo.Give, bot, class)
                    rawset(playlist, "_CanPickupWeapon", decide)
                    assert(ok, tostring(result))
                    local held = bot:HasWeapon(class)
                    assert(result == nil and not held, string.format("Give returned %s; held=%s; calls=%d result=%s",
                        tostring(result), tostring(held), calls, tostring(decision)))
                    timer.Remove(timerId)
                    done()
                end)
            end
        },
        {
            name = "S&D commits its prepared native life and round exactly once on LIVE",
            async = true,
            timeout = 10,
            func = roundCommit("snd")
        },
        {
            name = "S&D invalidated pinned geometry cancels prepared actors before gameplay at LIVE",
            async = true,
            timeout = 10,
            func = roundCommit("snd", true)
        },
        {
            name = "Infection commits its prepared native life and round exactly once on LIVE",
            async = true,
            timeout = 10,
            skip = function() return not file.Exists("privatewar/types/pw_infection.lua", "LUA") end,
            func = roundCommit("pw_infection")
        },
        {
            name = "Infection CanChangeTeam abort prevents the prepared role's team write and notifications",
            async = true,
            timeout = 10,
            skip = function() return not file.Exists("privatewar/types/pw_infection.lua", "LUA") end,
            func = infectionAbort(false)
        },
        {
            name = "Infection SelectLateTeam abort prevents the prepared role's initial team placement",
            async = true,
            timeout = 10,
            skip = function() return not file.Exists("privatewar/types/pw_infection.lua", "LUA") end,
            func = infectionAbort(true)
        },
        {
            name = "A prepared S&D roster holds late actors and cancels cleanly on a participant disconnect",
            async = true,
            timeout = 10,
            func = function(state)
                local match, intro = assert(PW.Match), assert(PW.MatchIntro)
                configure(state, "5", stub)
                local actor = assert(player.CreateNextBot("PW intro S&D actor"))
                assert(IsValid(actor), "S&D intro fixture requires an initial bot slot")
                state.bot = actor
                local mode = assert(PW.Modes.Get("snd")) --[[@as PW.SNDMode]]
                local starts, rounds = 0, 0
                hook.Add("PW_MatchStart", timerId, function() starts = starts + 1 end)
                hook.Add("PW_RoundStart", timerId, function() rounds = rounds + 1 end)
                hook.Add("PW_RoundEnd", timerId, function() rounds = rounds + 1 end)
                state.ownsMatch = match.Start(mode)
                assert(state.ownsMatch, "S&D did not start")
                local limit, leaving = CurTime() + 7, false
                timer.Create(timerId, 0.03, 0, function()
                    if CurTime() >= limit then fail("S&D intro departure did not complete") return end
                    if leaving then
                        if match.GetPhase() ~= "LOBBY" then return end
                        expect(mode._SND).to.beNil()
                        expect(mode._Rounds).to.beNil()
                        expect(intro.Window()).to.beNil()
                        expect({ starts, rounds }).to.deepEqual({ 0, 0 })
                        timer.Remove(timerId)
                        done()
                        return
                    end
                    if not intro.Freezes(actor) or actor:GetObserverMode() ~= OBS_MODE_NONE then return end
                    expect(match.GetPhase()).to.equal("PREMATCH")
                    expect(assert(mode._Rounds).round).to.equal(0)
                    local prepared = assert(mode._SND)
                    local snd = assert(PW.SND)
                    expect(assert(prepared.roster[snd.Identity(actor)]).team).to.equal(actor:Team())
                    local late = state.late --[[@as Player?]]
                    if late == nil then
                        late = assert(player.CreateNextBot("PW intro S&D late"))
                        assert(IsValid(late), "S&D intro fixture requires a late bot slot")
                        state.late = late
                        return
                    end
                    if not late:GetNW2Bool("pw_spectating", false) then return end
                    expect(late:GetObserverMode() ~= OBS_MODE_NONE).to.beTrue()
                    expect(prepared.roster[snd.Identity(late)]).to.beNil()
                    leaving = true
                    actor:Kick("prepared actor disconnect test")
                end)
            end
        },
        {
            name = "Reentrant abort retires the FFA intro life even when the refusal listener throws",
            async = true,
            timeout = 10,
            func = function(state)
                local match, intro = assert(PW.Match), assert(PW.MatchIntro)
                assert(match.GetPhase() == "LOBBY", "intro abort fixture needs the lobby")
                configure(state, "3", stub)
                local actor = assert(player.CreateNextBot("PW intro cancelled actor"))
                assert(IsValid(actor), "intro abort fixture requires one free slot")
                state.bot = actor
                local mode = assert(PW.Modes.Get("ffa")) --[[@as PW.Mode]]
                local starts, ends, spawns = 0, 0, 0
                hook.Add("PW_MatchStart", timerId, function() starts = starts + 1 end)
                hook.Add("PW_MatchStartRefused", timerId, function(reason)
                    if reason == "cancel prepared FFA" then error("deliberately broken refusal listener") end
                end)
                hook.Add("PW_IntroFreezeEnd", timerId, function()
                    ends = ends + 1
                    match.Abort("cancel prepared FFA")
                end)
                hook.Add("PlayerSpawn", timerId, function(ply) if ply == actor then spawns = spawns + 1 end end)
                state.ownsMatch = match.Start(mode)
                assert(state.ownsMatch, "FFA did not start")
                local limit = CurTime() + 2
                timer.Create(timerId, 0.03, 0, function()
                    if not (actor:Alive() and actor:GetObserverMode() == OBS_MODE_NONE and intro.Freezes(actor)) then
                        if CurTime() >= limit then fail("No real FFA actor spawned during the short PREMATCH") end
                        return
                    end
                    expect(match.GetPhase()).to.equal("PREMATCH")
                    expect(actor:Team()).to.equal(assert(PW.MatchRules).FreeTeam)
                    expect(spawns).to.equal(1)
                    timer.Remove(timerId)
                    expect(match._SetPhase("LIVE")).to.beTrue()
                    timer.Create(timerId, 0.05, 1, function()
                        expect(match.GetPhase()).to.equal("LOBBY")
                        expect(intro.Window()).to.beNil()
                        expect(actor:GetObserverMode() ~= OBS_MODE_NONE).to.beTrue()
                        expect(actor:Team()).to.equal(TEAM_UNASSIGNED)
                        expect(#actor:GetWeapons()).to.equal(0)
                        expect({ starts, ends, spawns }).to.deepEqual({ 0, 1, 1 })
                        done()
                    end)
                end)
            end
        }
    }
}
