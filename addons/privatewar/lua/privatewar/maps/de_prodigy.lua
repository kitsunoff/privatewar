-- Authored objective data for de_prodigy, measured in game on 2026-11-29 (notes/39-css-map-objectives.md
-- section 12). Ordinary spawns stay auto-detected (03-mapdata.md d.3), so the first spawn of a match stays in
-- the team base. Per point: nav place, team-axis ratio r (0 = T spawn, 1 = CT spawn), cover = share of 16
-- directions blocked within 400 units (full: at standing eye height, low: only at crouch height) and exits =
-- independent routes out of the 350-unit neighbourhood (1 would be a dead end).
MAP.Name = "de_prodigy"

MAP.Modes = {
    dom = {
        -- Paths AB 4090, BC 3685, AC 2299; mirror asymmetry 37 / 9 units (D 3888).
        flags = {
            -- A: Outside, r 0.21, cover 0.94 (full 0.94, low 0.00), exits 2
            A = Vector(3137.5, 500, -386.56),
            -- B: SecurityDoors, r 0.53, cover 0.94 (full 0.94, low 0.00), exits 2
            B = Vector(275, 62.5, -255.97),
            -- C: LongHall, r 0.80, cover 0.88 (full 0.81, low 0.06), exits 4
            C = Vector(2137.5, -587.5, -473.36)
        }
    },
    hardpoint = {
        -- Rotation order as listed; bias 0.000, rotation legs 5152, 4077, 3419, 2312.
        zones = {
            -- 1: Outside, r 0.51, cover 0.69 (full 0.69, low 0.00), exits 2
            { id = "Outside", pos = Vector(3287.5, -637.5, -479.97), radius = 160, above = 96, below = 16 },
            -- 2: SecurityDoors, r 0.52, cover 1.00 (full 0.94, low 0.06), exits 3
            { id = "SecurityDoors", pos = Vector(350, 75, -255.97), radius = 160, above = 96, below = 16 },
            -- 3: Outside, r 0.25, cover 1.00 (full 0.94, low 0.06), exits 2
            { id = "Outside 3", pos = Vector(3187.5, 362.5, -427.18), radius = 160, above = 96, below = 16 },
            -- 4: Upstairs, r 0.72, cover 1.00 (full 1.00, low 0.00), exits 4
            { id = "Upstairs", pos = Vector(1312.5, -950, -288.72), radius = 160, above = 96, below = 16 }
        }
    },
    snd = {
        -- Real func_bomb_target sites, A/B labels from the nav places; spawns are the
        -- floor-snapped T (side 1, attackers) and CT (side 2) spawn entities.
        sites = {
            -- A: BombsiteA, r 0.63, cover 1.00 (full 1.00, low 0.00), exits 3
            { id = "A", pos = Vector(2012.5, -62.5, -415.97), radius = 273, above = 88.97, below = 16,
                approach = Vector(2012.5, -62.5, -415.97) },
            -- B: BombsiteB, r 0.97, cover 1.00 (full 1.00, low 0.00), exits 2
            { id = "B", pos = Vector(1637.5, -1312.5, -479.97), radius = 85, above = 96.97, below = 16,
                approach = Vector(1637.5, -1312.5, -479.97) }
        },
        bomb = Vector(1812, 616, -383.97),
        spawns = {
            [1] = {
                { pos = Vector(1812, 616, -383.97), yaw = 109 },
                { pos = Vector(1836, 876, -383.97), yaw = 178 },
                { pos = Vector(1982, 875, -383.97), yaw = 180 },
                { pos = Vector(2036, 511, -393.97), yaw = 0 },
                { pos = Vector(2067, 951, -383.97), yaw = 191 },
                { pos = Vector(2144, 816, -383.97), yaw = 180 },
                { pos = Vector(2152, 616, -383.97), yaw = 180 },
                { pos = Vector(2183, 513, -393.97), yaw = 0 },
                { pos = Vector(2216, 965, -383.97), yaw = 180 },
                { pos = Vector(2280, 856, -383.97), yaw = 180 },
                { pos = Vector(2328, 500, -383.97), yaw = 95 },
                { pos = Vector(2344, 728, -383.97), yaw = 326 },
                { pos = Vector(2378, 983, -383.97), yaw = 327 },
                { pos = Vector(2426, 867, -383.97), yaw = 327 },
                { pos = Vector(2454, 602, -383.97), yaw = 150 },
                { pos = Vector(2460, 744, -383.97), yaw = 180 },
                { pos = Vector(2488, 505, -383.97), yaw = 150 },
                { pos = Vector(2529, 803, -383.97), yaw = 329 },
                { pos = Vector(2546, 427, -383.97), yaw = 150 },
                { pos = Vector(2558, 680, -383.97), yaw = 351 }
            },
            [2] = {
                { pos = Vector(864, -1548, -399.97), yaw = 80 },
                { pos = Vector(868, -1376, -399.97), yaw = 80 },
                { pos = Vector(1044, -1484, -399.97), yaw = 184 },
                { pos = Vector(1228, -1548, -399.97), yaw = 165 },
                { pos = Vector(1464, -1544, -479.97), yaw = 45 },
                { pos = Vector(1508, -1228, -479.97), yaw = 305 },
                { pos = Vector(1572, -1533, -479.97), yaw = 148 },
                { pos = Vector(1592, -1412, -479.97), yaw = 297 },
                { pos = Vector(1696, -1496, -479.97), yaw = 148 },
                { pos = Vector(1708, -1324, -479.97), yaw = 176 },
                { pos = Vector(1782, -1432, -479.97), yaw = 148 },
                { pos = Vector(1816, -1232, -479.97), yaw = 225 },
                { pos = Vector(1828, -1540, -479.97), yaw = 148 },
                { pos = Vector(1904, -1408, -479.97), yaw = 234 },
                { pos = Vector(1912, -1496, -479.97), yaw = 148 },
                { pos = Vector(2016, -1358, -479.97), yaw = 270 },
                { pos = Vector(2016, -1232, -479.97), yaw = 270 },
                { pos = Vector(2030, -1490, -479.97), yaw = 148 },
                { pos = Vector(2096, -1536, -479.97), yaw = 148 },
                { pos = Vector(2108, -1424, -479.97), yaw = 225 }
            }
        }
    }
}
