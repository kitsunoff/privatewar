-- Copy into a content pack's lua/privatewar/passes/ directory under a unique id.
PASS.Name = "Field kit"
PASS.Description = "A small example track with XP and credit rewards."
PASS.Price = 0
PASS.Tiers = {
    { id = "welcome", xp = 200, reward = { xp = 100 } },
    { id = "resupply", xp = 500, reward = { currency = 150 } }
}
PASS.Challenges = { "example_pass_kills" }
