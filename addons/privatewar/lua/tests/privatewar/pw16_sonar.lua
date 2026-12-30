-- The installed ARC9/GSR pair is required for native sonar coverage. No Workshop implementation is stubbed.
local sonarWeapon = "arc9_go_nade_sonar"
local nativeSonar = "arc9_gsr_thrownsonar"
local guardedSonar = "pw_arc9_sonar"
local nativeMessage = "ARC9_GSR_SONAR_EXPLODE"
local createdHook = "PW16_Test_SonarCreated"

---@class PW16SonarWeapon : Weapon
---@field GetProcessedValue fun(self: PW16SonarWeapon, name: string, static?: boolean): any
---@field RunHook fun(self: PW16SonarWeapon, name: string): any
---@field SetGrenadePrimed fun(self: PW16SonarWeapon, value: boolean)
---@field SetGrenadePrimedTime fun(self: PW16SonarWeapon, time: number)
---@field ThrowGrenade fun(self: PW16SonarWeapon, kind: number, delay: number)
---@field ProcessTimers fun(self: PW16SonarWeapon)

---@class PW16SonarPayload : Entity
---@field Detonate fun(self: PW16SonarPayload)

---@class PW16SonarTestState
---@field equipment PW.EquipmentStore?
---@field reveal PW.RevealStore?
---@field mode PW.Mode?
---@field abortReason string?
---@field owner Player?
---@field target Player?
---@field payloads PW16SonarPayload[]
---@field sent any[][]
---@field stimuli any[][]
---@field attempts integer

---@type Player[]
local bots = {}

---@return boolean
local function mounted()
    return weapons.GetStored(sonarWeapon) ~= nil and scripted_ents.GetStored(nativeSonar) ~= nil
end

---@param index integer
---@return Player
local function participant(index)
    local bot = bots[index]
    if not IsValid(bot) then
        bot = player.CreateNextBot("PW16 sonar " .. index)
        assert(IsValid(bot) and bot:IsBot(), "sonar smoke requires a native bot slot")
        bots[index] = bot
    end
    assert(assert(assert(PW.MatchRules).Spawn)(bot), "sonar fixture needs a playable combatant")
    assert(bot:Alive() and bot:GetObserverMode() == OBS_MODE_NONE)
    assert(PW.Equipment).Revoke(bot)
    return bot
end

---@param state PW16SonarTestState
---@param stubFn fun(tbl: table, key: string): GLuaTest_Stub
---@return Player, Player
local function scene(state, stubFn)
    stubFn(assert(PW.Match), "GetPhase").returns("LIVE")
    PW.ActiveMode = assert(PW.Modes.Get("ffa"))
    PW._Match.abortReason = nil
    local equipment = assert(PW.Equipment)
    PW._Equipment = assert(equipment._NewStore)({ resolve = function() return { tactical = sonarWeapon } end })
    local owner, target = participant(1), participant(2)
    state.owner, state.target = owner, target
    local start = _G.net.Start
    stubFn(_G.net, "Start").with(function(name, unreliable)
        if name == nativeMessage then
            state.attempts = state.attempts + 1
            error("native sonar disclosure must never reach the wire")
        end
        return start(name, unreliable)
    end)
    PW._Reveal = assert(assert(PW.Streaks)._NewRevealStore)({
        members = function(viewer) return isnumber(viewer) and { owner, target } or { viewer } end,
        isEnemy = function(a, b) return (a == owner and b == target) or (a == target and b == owner) end,
        send = function(to, blips, duration) state.sent[#state.sent + 1] = { to, blips, duration } end,
        stimulus = function(viewer, candidate) state.stimuli[#state.stimuli + 1] = { viewer, candidate } end,
        reset = function() end,
        jamSend = function() end
    })
    return owner, target
end

---@param owner Player
---@param expect fun(subject: any): GLuaTest_Expect
---@return PW16SonarWeapon
local function giveSonar(owner, expect)
    local equipment = assert(PW.Equipment)
    local item = assert(assert(PW.Registries.equipment).Get(sonarWeapon), "native sonar must be admitted when mounted")
    expect(item:IsValid()).to.beTrue()
    expect(rawget(item, "Weapon")).to.equal(sonarWeapon)
    assert(equipment._Equip)(owner)
    assert(equipment._GiveWeapons)(owner)
    local wep = owner:GetWeapon(sonarWeapon) --[[@as PW16SonarWeapon]]
    assert(IsValid(wep), "the tactical grant must give the genuine ARC9 SWEP")
    return wep
end

---@param state PW16SonarTestState
---@param owner Player
---@param expect fun(subject: any): GLuaTest_Expect
---@return PW16SonarPayload
local function throwSonar(state, owner, expect)
    local wep = giveSonar(owner, expect)
    owner:SelectWeapon(sonarWeapon)
    expect(owner:GetActiveWeapon()).to.equal(wep)
    expect(weapons.IsBasedOn(wep:GetClass(), "arc9_base_nade")).to.beTrue()
    local processed = wep:GetProcessedValue("ShootEnt")
    expect(processed).to.equal(guardedSonar)
    expect(scripted_ents.IsBasedOn(processed, nativeSonar)).to.beTrue()
    ---@param armedBy Weapon
    ---@param nades PW16SonarPayload[]
    local function observe(armedBy, nades)
        if armedBy ~= wep then return end
        for _, nade in ipairs(nades) do state.payloads[#state.payloads + 1] = nade end
    end
    hook.Add("ARC9_Hook_GrenadeCreated", createdHook, observe)
    expect(wep:RunHook("HookP_BlockFire") and true or false).to.beFalse()
    wep:SetGrenadePrimed(true)
    wep:SetGrenadePrimedTime(CurTime())
    local base = assert(rawget(_G, "ARC9")) --[[@as table<string, any>]]
    wep:ThrowGrenade(assert(base.NADETHROWTYPE_NORMAL), 0)
    wep:ProcessTimers()
    expect(#state.payloads).to.equal(1)
    local payload = assert(state.payloads[1], "ARC9 must create exactly one guarded payload")
    assert(IsValid(payload))
    expect(payload:GetClass()).to.equal(processed)
    expect(payload:GetOwner()).to.equal(owner)
    expect(IsValid(payload:GetPhysicsObject())).to.beTrue()
    expect(assert(PW.Equipment).Count(owner, "tactical")).to.equal(0)
    assert(state.target):SetPos(payload:GetPos() + Vector(64, 0, 0))
    return payload
end

return {
    groupName = "PW16 native ARC9 sonar disclosure",
    beforeEach = function(state)
        ---@cast state PW16SonarTestState
        state.equipment, state.reveal, state.mode = PW._Equipment, PW._Reveal, PW.ActiveMode
        state.abortReason = PW._Match.abortReason
        state.owner, state.target, state.attempts = nil, nil, 0
        state.payloads, state.sent, state.stimuli = {}, {}, {}
    end,
    afterEach = function(state)
        ---@cast state PW16SonarTestState
        hook.Remove("ARC9_Hook_GrenadeCreated", createdHook)
        for _, payload in ipairs(state.payloads) do if IsValid(payload) then payload:Remove() end end
        for _, bot in ipairs({ state.owner, state.target }) do
            if IsValid(bot) then
                assert(assert(PW.Perks)._Clear)(bot)
                assert(PW.Equipment).Revoke(bot)
                bot:StripWeapon(sonarWeapon)
            end
        end
        PW._Equipment, PW._Reveal, PW.ActiveMode = state.equipment, state.reveal, state.mode
        PW._Match.abortReason = state.abortReason
    end,
    afterAll = function()
        for _, bot in ipairs(bots) do if IsValid(bot) then bot:Kick("PW16 sonar smoke complete") end end
    end,
    skip = function()
        if mounted() and PW.Arc9 ~= nil then return false end
        print("[PW] Native sonar cases SKIPPED: ARC9 integration, GSR SWEP or GSR SENT not mounted")
        return true
    end,
    cases = {
        {
            name = "Sonar preflight rejects raw processed fallback, incompatible fuse and stat errors",
            func = function(state)
                ---@cast state PW16SonarTestState
                local preflight = rawget(assert(PW.Arc9), "_SonarPreflight") --[[@as fun(wep: Weapon): boolean]]
                assert(isfunction(preflight), "guarded sonar preflight is missing")
                local owner = scene(state, stub)
                local wep = giveSonar(owner, expect)
                expect(preflight(wep)).to.beTrue()
                local get = wep.GetProcessedValue
                local bad, result = "ShootEnt", nativeSonar --[[@as string|number|boolean]]
                -- Faults are local to this test's live SWEP, never written to an ARC9 definition or engine API.
                stub(wep:GetTable(), "GetProcessedValue").with(function(self, stat, isstatic)
                    if stat == bad then return result end
                    if bad == "error" then error("failed ARC9 stat resolution") end
                    return get(self, stat, isstatic)
                end)
                for stat, value in pairs({ ShootEnt = nativeSonar, FuseTimer = 0, Num = 2, Detonator = true }) do
                    bad, result = stat, value
                    expect(preflight(wep)).to.beFalse()
                end
                bad = "error"
                expect(preflight(wep)).to.beFalse()
            end
        },
        {
            name = "Native sonar spends one charge and exposes a normal enemy once through an owner-only PW pulse",
            func = function(state)
                ---@cast state PW16SonarTestState
                local owner, target = scene(state, stub)
                local payload = throwSonar(state, owner, expect)
                payload:Detonate()
                if IsValid(payload) then payload:Detonate() end
                expect(state.attempts).to.equal(0)
                expect(#state.sent).to.equal(1)
                local sent = state.sent[1]
                expect(sent[1]).to.deepEqual({ owner })
                expect(#sent[2]).to.equal(1)
                expect(sent[2][1].index).to.equal(target:EntIndex())
                expect(sent[3]).to.equal(3)
                expect(state.stimuli).to.deepEqual({ { owner, target } })
            end
        },
        {
            name = "Native sonar never discloses a Ghost opponent",
            func = function(state)
                ---@cast state PW16SonarTestState
                local owner, target = scene(state, stub)
                local payload = throwSonar(state, owner, expect)
                assert(assert(PW.Perks).Refresh)(target, { perk3 = "ghost" })
                expect(PW.Ask("PW_CanReveal", owner, target, owner)).to.beFalse()
                payload:Detonate()
                expect({ #state.sent, #state.stimuli, state.attempts }).to.deepEqual({ 0, 0, 0 })
            end
        },
        {
            name = "Native sonar respects a hostile Counter-UAV independently of Ghost",
            func = function(state)
                ---@cast state PW16SonarTestState
                local owner, target = scene(state, stub)
                local payload = throwSonar(state, owner, expect)
                assert(assert(PW.Streaks).Jam)(target, 5)
                payload:Detonate()
                expect({ #state.sent, #state.stimuli, state.attempts }).to.deepEqual({ 0, 0, 0 })
            end
        },
        {
            name = "Sonar whose entry was revoked before detonation cannot disclose",
            func = function(state)
                ---@cast state PW16SonarTestState
                local owner = scene(state, stub)
                local payload = throwSonar(state, owner, expect)
                assert(PW.Equipment).Revoke(owner)
                if IsValid(payload) then payload:Detonate() end
                expect({ #state.sent, #state.stimuli, state.attempts }).to.deepEqual({ 0, 0, 0 })
            end
        },
        {
            name = "An unauthenticated guarded sonar cannot emit even on immediate detonation",
            func = function(state)
                ---@cast state PW16SonarTestState
                local owner, target = scene(state, stub)
                local payload = ents.Create(guardedSonar) --[[@as PW16SonarPayload]]
                assert(IsValid(payload), "guarded sonar entity must register with the mounted pack")
                state.payloads[#state.payloads + 1] = payload
                payload:SetOwner(owner)
                target:SetPos(owner:GetPos() + Vector(64, 0, 0))
                payload:SetPos(owner:GetPos() + Vector(0, 0, 32))
                payload:Spawn()
                if IsValid(payload) then payload:Detonate() end
                expect({ #state.sent, #state.stimuli, state.attempts }).to.deepEqual({ 0, 0, 0 })
            end
        }
    }
}
