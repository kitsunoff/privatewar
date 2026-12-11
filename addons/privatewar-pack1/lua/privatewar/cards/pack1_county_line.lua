local material = "privatewar_pack1/cards/county_line.png"
if not file.Exists("materials/" .. material, "GAME") then error("missing calling card material: " .. material) end

CARD.Name = "County Line"
CARD.Material = material
CARD.Rarity = "epic"
CARD.Unlock = { level = false, reward = "pass", hint = "Earned at Crossfire Pass tier 20" }
