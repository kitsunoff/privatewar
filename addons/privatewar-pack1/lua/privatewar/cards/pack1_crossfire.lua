local material = "privatewar_pack1/cards/crossfire.png"
if not file.Exists("materials/" .. material, "GAME") then error("missing calling card material: " .. material) end

CARD.Name = "Crossfire"
CARD.Material = material
CARD.Rarity = "legendary"
CARD.Unlock = { level = false, reward = "pass", hint = "Earned at Crossfire Pass tier 24" }
