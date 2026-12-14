local material = "privatewar_pack1/cards/sector_gate.png"
if not file.Exists("materials/" .. material, "GAME") then error("missing calling card material: " .. material) end

CARD.Name = "Sector Gate"
CARD.Material = material
CARD.Rarity = "common"
CARD.Unlock = { level = false, reward = "pass", hint = "Earned at Crossfire Pass tier 1" }
