local material = "privatewar_pack1/cards/checkpoint.png"
if not file.Exists("materials/" .. material, "GAME") then error("missing calling card material: " .. material) end

CARD.Name = "Checkpoint"
CARD.Material = material
CARD.Rarity = "rare"
CARD.Unlock = { level = false, reward = "pass", hint = "Earned at Crossfire Pass tier 13" }
