-- Thin native-player smoke; all numeric/eligibility boundaries remain in the focused suites.

---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "perk smoke requires the public owner API")
    return value
end

---@param body fun(bot: Player)
local function withBot(body)
    local bot = player.GetBots()[1]
    local created = false
    if not IsValid(bot) then bot = player.CreateNextBot("PW perk smoke") created = true end
    assert(IsValid(bot), "perk smoke needs a native player slot")
    local match = must(PW.Match)
    local phase, mode = match.GetPhase, PW.ActiveMode
    local previousAbort = PW._Match.abortReason
    PW._Match.abortReason = nil
    rawset(match, "GetPhase", function() return "LIVE" end)
    PW.ActiveMode = must(PW.Modes.Get("ffa"))
    local ok, err = pcall(function()
        assert(must(PW.MatchRules).Spawn(bot), "perk smoke needs a successful live spawn")
        body(bot)
    end)
    PW._Match.abortReason = previousAbort
    must(PW.Perks).Revoke(bot)
    must(PW.Equipment).Revoke(bot)
    must(PW.Throwables).ClearBlind(bot)
    rawset(match, "GetPhase", phase)
    PW.ActiveMode = mode
    if created and IsValid(bot) then bot:Kick("perk smoke finished") end
    if not ok then error(err, 0) end
end

return {
    groupName = "PW native perk effects smoke",
    cases = {
        {
            name = "Native bot: Resolve and Give equip both distinct pairs and both new wildcards",
            func = function()
                withBot(function(bot)
                    local loadout, perks = must(PW.Loadout), must(PW.Perks)
                    local value = { perk2 = { "adrenaline", "scavenger" }, perk3 = { "ghost", "quiet_steps" },
                        wildcard = { "perk2_greed", "perk3_greed" } }
                    expect(loadout.Validate(bot, value)).to.beTrue()
                    local previous, wildcards = loadout.GetClass(bot), PW._Wildcards[bot]
                    loadout.SetClass(bot, value)
                    local ok, err = pcall(function()
                        local resolved, source = loadout.Resolve(bot)
                        expect(source).to.equal("class")
                        loadout.Give(bot, resolved)
                        local equipped = perks.Get(bot)
                        table.sort(equipped)
                        expect(equipped).to.deepEqual({ "adrenaline", "ghost", "quiet_steps", "scavenger" })
                        expect(PW._Wildcards[bot]).to.deepEqual(value.wildcard)
                        expect(perks.FootstepsAudible(bot)).to.beFalse()
                    end)
                    loadout.SetClass(bot, previous)
                    PW._Wildcards[bot] = wildcards
                    if not ok then error(err, 0) end
                end)
            end
        },
        {
            name = "Native trusted Give and direct Refresh keep first distinct-slot picks and preserve legacy stacks",
            func = function()
                withBot(function(bot)
                    local loadout, perks = must(PW.Loadout), must(PW.Perks)
                    local value = { perk1 = { "ready_up", "ready_up" },
                        perk2 = { "scavenger", "adrenaline", "scavenger" },
                        perk3 = { "ghost", "ghost" }, wildcard = { "perk2_greed", "perk3_greed" } }
                    local snapshot, wildcards = table.Copy(value), PW._Wildcards[bot]
                    ---@type PW.Loadout?
                    local published
                    local hookId = "PWTestDistinctPerksOnGive"
                    hook.Add("PW_LoadoutGiven", hookId, function(ply, given)
                        if ply == bot then published = given end
                    end)
                    local ok, err = pcall(function()
                        expect(loadout.Validate(bot, value)).to.beFalse()
                        loadout.Give(bot, value)
                        expect(published).to.deepEqual({ perk1 = value.perk1, perk2 = { "scavenger", "adrenaline" },
                            perk3 = { "ghost" }, wildcard = value.wildcard })
                        expect(value).to.deepEqual(snapshot)
                        expect(PW._Wildcards[bot]).to.deepEqual(value.wildcard)
                        local equipped = perks.Get(bot)
                        table.sort(equipped)
                        expect(equipped).to.deepEqual({ "adrenaline", "ghost", "ready_up", "ready_up", "scavenger" })
                        must(perks.Refresh)(bot, value)
                        local refreshed = perks.Get(bot)
                        table.sort(refreshed)
                        expect(refreshed).to.deepEqual(equipped)
                        expect(value).to.deepEqual(snapshot)
                        local legacy = { perk1 = { "ready_up", "ready_up" }, wildcard = "perk_greed" }
                        loadout.Give(bot, legacy)
                        expect(published == legacy).to.beTrue()
                        expect(perks.Get(bot)).to.deepEqual(legacy.perk1)
                    end)
                    hook.Remove("PW_LoadoutGiven", hookId)
                    PW._Wildcards[bot] = wildcards
                    if not ok then error(err, 0) end
                end)
            end
        },
        {
            name = "Native bot: Stockpile grants both actual grenade ammo types once and Fleet Foot restores baseline",
            func = function()
                withBot(function(bot)
                    local perks, equipment = must(PW.Perks), must(PW.Equipment)
                    must(perks.Refresh)(bot, { perk1 = "stockpile" })
                    equipment._Equip(bot)
                    equipment._GiveWeapons(bot)
                    for _, slot in ipairs({ "lethal", "tactical" }) do
                        expect(equipment.Count(bot, slot)).to.equal(2)
                        local class = must(equipment._ItemWeapon(must(equipment.Item(bot, slot))))
                        local weapon = bot:GetWeapon(class)
                        expect(IsValid(weapon)).to.beTrue()
                        expect(bot:GetAmmoCount(weapon:GetPrimaryAmmoType())).to.equal(2)
                    end
                    local walk, run, health = bot:GetWalkSpeed(), bot:GetRunSpeed(), bot:Health()
                    must(perks.Refresh)(bot, { perk1 = "fleet_foot" })
                    expect(math.abs(bot:GetWalkSpeed() - walk * 1.1) < 0.001).to.beTrue()
                    expect(math.abs(bot:GetRunSpeed() - run * 1.1) < 0.001).to.beTrue()
                    must(perks._Recompute)(bot)
                    expect(math.abs(bot:GetWalkSpeed() - walk * 1.1) < 0.001).to.beTrue()
                    perks.Revoke(bot)
                    expect(bot:GetWalkSpeed()).to.equal(walk)
                    expect(bot:Health()).to.equal(health)
                end)
            end
        },
        {
            name = "Native bot: Quiet Steps replicates and ordinary flash gates sight and fire until owner cleanup",
            func = function()
                withBot(function(bot)
                    local perks, status = must(PW.Perks), must(PW.Throwables)
                    must(perks.Refresh)(bot, { perk3 = "quiet_steps" })
                    expect(bot:GetNW2Bool("pw_silent_steps", false)).to.beTrue()
                    expect(perks.FootstepsAudible(bot)).to.beFalse()
                    expect(status.Blind(bot, 1)).to.beTrue()
                    expect(PW.BotPerception._FlashCanSee(bot, CurTime())).to.beFalse()
                    expect(must(PW.BotAim)._FlashCanFire(bot, CurTime())).to.beFalse()
                    status.ClearBlind(bot)
                    expect(PW.BotPerception._FlashCanSee(bot, CurTime())).to.beTrue()
                    expect(must(PW.BotAim)._FlashCanFire(bot, CurTime())).to.beTrue()
                    perks.Revoke(bot)
                    expect(bot:GetNW2Bool("pw_silent_steps", true)).to.beFalse()
                end)
            end
        }
    }
}
