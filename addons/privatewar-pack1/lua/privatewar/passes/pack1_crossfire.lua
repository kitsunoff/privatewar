PASS.Name = "Crossfire Pass"
PASS.Description = "Recover field dispatches from industrial streets and training yards. Earn eight calling cards, "
    .. "account XP, credits and six operators with the original models mounted. "
    .. "Weekly pass challenges can be completed in any supported match."
PASS.Price = 9000
PASS.Order = 10
PASS.ChallengesPerWeek = 4
PASS.Challenges = {
    "pack1_kills", "pack1_headshots", "pack1_hipfire", "pack1_matches",
    "pack1_wins", "pack1_assists", "pack1_multikills", "pack1_streaks"
}

---@param id string
---@param xp integer
---@return PW.ChallengeReward
local function dispatch(id, xp)
    return { xp = xp, items = { { kind = "cards", id = "pack1_" .. id } }, duplicateCurrency = 50 }
end

-- IDs are permanent receipt keys. Add new tiers under new IDs; never reuse a paid tier ID.
PASS.Tiers = {
    { id = "t01", xp = 3500, reward = dispatch("sector_gate", 250) },
    { id = "t02", xp = 4000, reward = { xp = 250, currency = 75 } },
    { id = "t03", xp = 4500, reward = { xp = 650 } },
    { id = "t04", xp = 5000, reward = dispatch("dry_dock", 350) },
    { id = "t05", xp = 5500, reward = { xp = 300, currency = 100 } },
    { id = "t06", xp = 6000, reward = { xp = 850 } },
    { id = "t07", xp = 6500, reward = dispatch("killhouse_grid", 450) },
    { id = "t08", xp = 7000, reward = { xp = 350, currency = 125 } },
    { id = "t09", xp = 7500, reward = { xp = 1000 } },
    { id = "t10", xp = 8000, reward = dispatch("night_shift", 550) },
    { id = "t11", xp = 8500, reward = { xp = 400, currency = 150 } },
    { id = "t12", xp = 9000, reward = { xp = 1250 } },
    { id = "t13", xp = 9500, reward = dispatch("checkpoint", 650) },
    { id = "t14", xp = 10000, reward = { xp = 450, currency = 150 } },
    { id = "t15", xp = 10500, reward = { xp = 1500 } },
    { id = "t16", xp = 11000, reward = dispatch("dead_channel", 750) },
    { id = "t17", xp = 11500, reward = { xp = 500, currency = 175 } },
    { id = "t18", xp = 12000, reward = { xp = 1700 } },
    { id = "t19", xp = 12500, reward = { xp = 550, currency = 200 } },
    { id = "t20", xp = 13000, reward = dispatch("county_line", 900) },
    { id = "t21", xp = 13500, reward = { xp = 1900 } },
    { id = "t22", xp = 14000, reward = { xp = 600, currency = 225 } },
    { id = "t23", xp = 14500, reward = { xp = 2100 } },
    { id = "t24", xp = 15000, reward = dispatch("crossfire", 1100) }
}

---@param tier integer
---@param suffix string
---@param name string
local function milestone(tier, suffix, name)
    PASS.Tiers[tier].milestoneModel = { id = "pack1_operator_" .. suffix, name = "Crossfire " .. name }
end

milestone(4, "arctic", "Arctic")
milestone(8, "seb", "SEB")
milestone(12, "guerilla", "Guerilla")
milestone(16, "swat", "SWAT")
milestone(20, "leet", "Leet")
milestone(24, "phoenix", "Phoenix")
