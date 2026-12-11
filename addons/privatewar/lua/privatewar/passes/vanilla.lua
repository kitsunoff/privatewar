PASS.Name = "Vanilla Pass"
PASS.Description = "Free match XP track: earn Half-Life 2 calling cards and account XP. "
    .. "CR rewards require the economy. Tier 10 also unlocks Combine Elite if it is still locked."
PASS.Price = 0

-- IDs are permanent receipt keys; do not rename or reuse them when tuning thresholds.
PASS.Tiers = {
    { id = "route_kanal", xp = 3500, reward = { xp = 250,
        items = { { kind = "cards", id = "vanilla_route_kanal" } } } },
    { id = "rations", xp = 5000, reward = { xp = 400, currency = 150 } },
    { id = "city_escape", xp = 6000, reward = { xp = 900 } },
    { id = "ravenholm", xp = 7000, reward = { xp = 500,
        items = { { kind = "cards", id = "vanilla_ravenholm" } } } },
    { id = "resupply", xp = 8000, reward = { xp = 550, currency = 300 } },
    { id = "coast_road", xp = 9000, reward = { xp = 1500 } },
    { id = "nova_prospekt", xp = 10000, reward = { xp = 650,
        items = { { kind = "cards", id = "vanilla_nova_prospekt" } } } },
    { id = "resistance_cache", xp = 11000, reward = { xp = 700, currency = 500 } },
    { id = "city_uprising", xp = 12500, reward = { xp = 2200 } },
    { id = "citadel", xp = 14000, reward = { xp = 1200, items = {
        { kind = "cards", id = "vanilla_citadel" }, { kind = "models", id = "combine_elite" }
    } } }
}
