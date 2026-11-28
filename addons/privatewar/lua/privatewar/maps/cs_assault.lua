-- Authored objective data for cs_assault, measured in game on 2026-11-29 (notes/39-css-map-objectives.md
-- section 12). Ordinary spawns stay auto-detected (03-mapdata.md d.3), so the first spawn of a match stays in
-- the team base. Per point: nav place, team-axis ratio r (0 = T spawn, 1 = CT spawn), cover = share of 16
-- directions blocked within 400 units (full: at standing eye height, low: only at crouch height) and exits =
-- independent routes out of the 350-unit neighbourhood (1 would be a dead end).
MAP.Name = "cs_assault"

MAP.Modes = {
    dom = {
        -- Paths AB 2590, BC 2224, AC 1959; mirror asymmetry 21 / 11 units (D 3006).
        flags = {
            -- A: Entrance, r 0.30, cover 0.38 (full 0.38, low 0.00), exits 2
            A = Vector(6737.5, 4500, -862.9),
            -- B: Outside, r 0.51, cover 0.63 (full 0.63, low 0.00), exits 5
            B = Vector(5137.5, 5237.5, -871.97),
            -- C: Outside, r 0.71, cover 0.38 (full 0.25, low 0.13), exits 4
            C = Vector(6537.5, 6237.5, -863.97)
        }
    },
    hardpoint = {
        -- Rotation order as listed; bias 0.030, rotation legs 2663, 2129, 1251, 1294.
        zones = {
            -- 1: Outside, r 0.51, cover 0.63 (full 0.63, low 0.00), exits 5
            { id = "Outside", pos = Vector(5137.5, 5237.5, -871.97), radius = 160, above = 96, below = 16 },
            -- 2: Entrance, r 0.37, cover 0.50 (full 0.50, low 0.00), exits 2
            { id = "Entrance", pos = Vector(7300, 4587.5, -863), radius = 160, above = 96, below = 16 },
            -- 3: Outside, r 0.67, cover 0.25 (full 0.19, low 0.06), exits 3
            { id = "Outside 3", pos = Vector(6887.5, 6525, -869.07), radius = 160, above = 96, below = 16 },
            -- 4: Outside, r 0.57, cover 0.44 (full 0.38, low 0.06), exits 3
            { id = "Outside 4", pos = Vector(6362.5, 5437.5, -863.97), radius = 160, above = 96, below = 16 }
        }
    },
    snd = {
        -- Beta, needs human check: generated sites (generic), attackers are the CT
        -- spawns (side 1), defenders the T spawns (side 2).
        sites = {
            -- A: SideDoor, r 0.32, cover 0.81 (full 0.81, low 0.00), exits 6
            { id = "A", pos = Vector(5062.5, 4537.5, -862.48), radius = 160, above = 96, below = 16,
                approach = Vector(5062.5, 4537.5, -862.48) },
            -- B: Entrance, r 0.39, cover 0.38 (full 0.38, low 0.00), exits 2
            { id = "B", pos = Vector(7325, 4700, -860.11), radius = 160, above = 96, below = 16,
                approach = Vector(7325, 4700, -860.11) }
        },
        bomb = Vector(4864, 6208, -863.97),
        spawns = {
            [1] = {
                { pos = Vector(4864, 6208, -863.97), yaw = 0 },
                { pos = Vector(4864, 6336, -871.97), yaw = 0 },
                { pos = Vector(4864, 6464, -871.97), yaw = 0 },
                { pos = Vector(4912, 6608, -863.97), yaw = 0 },
                { pos = Vector(4992, 6208, -863.97), yaw = 0 },
                { pos = Vector(4992, 6336, -871.97), yaw = 0 },
                { pos = Vector(4992, 6464, -871.97), yaw = 0 },
                { pos = Vector(5040, 6608, -863.97), yaw = 0 },
                { pos = Vector(5120, 6208, -863.97), yaw = 0 },
                { pos = Vector(5120, 6336, -871.97), yaw = 0 },
                { pos = Vector(5120, 6464, -871.97), yaw = 0 },
                { pos = Vector(5168, 6608, -863.97), yaw = 330 },
                { pos = Vector(5248, 6208, -863.97), yaw = 0 },
                { pos = Vector(5248, 6336, -871.97), yaw = 315 },
                { pos = Vector(5248, 6464, -871.97), yaw = 315 },
                { pos = Vector(5312, 6592, -863.97), yaw = 315 },
                { pos = Vector(5376, 6208, -863.97), yaw = 0 },
                { pos = Vector(5376, 6336, -871.97), yaw = 330 },
                { pos = Vector(5376, 6464, -871.97), yaw = 315 },
                { pos = Vector(5440, 6592, -863.97), yaw = 240 }
            },
            [2] = {
                { pos = Vector(5120, 3904, -607.97), yaw = 0 },
                { pos = Vector(5120, 4160, -607.97), yaw = 0 },
                { pos = Vector(5312, 3776, -607.97), yaw = 90 },
                { pos = Vector(5440, 3776, -607.97), yaw = 90 },
                { pos = Vector(5440, 4904, -607.97), yaw = 270 },
                { pos = Vector(5568, 3776, -607.97), yaw = 90 },
                { pos = Vector(5648, 4904, -607.97), yaw = 270 },
                { pos = Vector(5696, 3776, -607.97), yaw = 90 },
                { pos = Vector(5888, 3776, -607.97), yaw = 90 },
                { pos = Vector(6016, 3776, -607.97), yaw = 90 },
                { pos = Vector(6144, 3776, -607.97), yaw = 90 },
                { pos = Vector(6176, 4904, -607.97), yaw = 270 },
                { pos = Vector(6336, 3776, -607.97), yaw = 180 },
                { pos = Vector(6336, 3904, -607.97), yaw = 180 },
                { pos = Vector(6336, 4032, -607.97), yaw = 180 },
                { pos = Vector(6336, 4160, -607.09), yaw = 180 },
                { pos = Vector(6336, 4904, -607.97), yaw = 270 },
                { pos = Vector(6400, 4480, -607.97), yaw = 180 },
                { pos = Vector(6400, 4608, -607.97), yaw = 180 },
                { pos = Vector(6400, 4736, -607.97), yaw = 180 }
            }
        }
    }
}
