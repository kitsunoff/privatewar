-- Authored objective data for de_inferno, measured in game on 2026-11-29 (notes/39-css-map-objectives.md
-- section 12). Ordinary spawns stay auto-detected (03-mapdata.md d.3), so the first spawn of a match stays in
-- the team base. Per point: nav place, team-axis ratio r (0 = T spawn, 1 = CT spawn), cover = share of 16
-- directions blocked within 400 units (full: at standing eye height, low: only at crouch height) and exits =
-- independent routes out of the 350-unit neighbourhood (1 would be a dead end).
-- Hardpoint is not written: the best rotation leans to the CT side (bias +0.10 of the T-CT axis).
MAP.Name = "de_inferno"

MAP.Modes = {
    dom = {
        -- Paths AB 2303, BC 3028, AC 3970; mirror asymmetry 86 / 57 units (D 5957).
        flags = {
            -- A: Tower, r 0.29, cover 0.81 (full 0.69, low 0.13), exits 5
            A = Vector(-762.5, -87.5, -5.63),
            -- B: Middle, r 0.55, cover 0.75 (full 0.75, low 0.00), exits 3
            B = Vector(737.5, 525, 83.85),
            -- C: BombsiteA, r 0.70, cover 0.75 (full 0.63, low 0.13), exits 5
            C = Vector(637.5, 2650, 138.13)
        }
    },
    snd = {
        -- Real func_bomb_target sites, A/B labels from the nav places; spawns are the
        -- floor-snapped T (side 1, attackers) and CT (side 2) spawn entities.
        sites = {
            -- A: BombsiteA, r 0.68, cover 0.56 (full 0.56, low 0.00), exits 4
            { id = "A", pos = Vector(512.5, 2887.5, 162.03), radius = 185, above = 72, below = 16,
                approach = Vector(512.5, 2887.5, 162.03) },
            -- B: BombsiteB, r 0.74, cover 0.63 (full 0.63, low 0.00), exits 3
            { id = "B", pos = Vector(2125, 412.5, 160.03), radius = 193, above = 72, below = 16,
                approach = Vector(2125, 412.5, 160.03) }
        },
        bomb = Vector(-1744, 308, -63.97),
        spawns = {
            [1] = {
                { pos = Vector(-1744, 308, -63.97), yaw = 271 },
                { pos = Vector(-1744, 412, -63.97), yaw = 271 },
                { pos = Vector(-1740, 508, -63.97), yaw = 271 },
                { pos = Vector(-1720, 216, -63.97), yaw = 316 },
                { pos = Vector(-1720, 708, -59.97), yaw = 271 },
                { pos = Vector(-1708, 600, -59.97), yaw = 271 },
                { pos = Vector(-1692, 788, -59.97), yaw = 271 },
                { pos = Vector(-1632, 312, -63.97), yaw = 271 },
                { pos = Vector(-1632, 396, -63.97), yaw = 271 },
                { pos = Vector(-1628, 228, -63.97), yaw = 271 },
                { pos = Vector(-1628, 492, -63.97), yaw = 271 },
                { pos = Vector(-1604, 576, -59.97), yaw = 271 },
                { pos = Vector(-1600, 784, -59.97), yaw = 271 },
                { pos = Vector(-1528, 232, -63.97), yaw = 271 },
                { pos = Vector(-1520, 320, -63.97), yaw = 271 },
                { pos = Vector(-1520, 404, -63.97), yaw = 271 },
                { pos = Vector(-1520, 604, -59.97), yaw = 271 },
                { pos = Vector(-1516, 500, -63.97), yaw = 271 },
                { pos = Vector(-1516, 796, -59.97), yaw = 271 },
                { pos = Vector(-1500, 700, -59.97), yaw = 271 }
            },
            [2] = {
                { pos = Vector(2292, 2464, 125.38), yaw = 180 },
                { pos = Vector(2320, 2368, 121.65), yaw = 180 },
                { pos = Vector(2332, 2268, 126.59), yaw = 180 },
                { pos = Vector(2336, 1892, 125.28), yaw = 180 },
                { pos = Vector(2336, 2032, 131.4), yaw = 215 },
                { pos = Vector(2336, 2540, 133.08), yaw = 180 },
                { pos = Vector(2340, 2140, 131.65), yaw = 143 },
                { pos = Vector(2416, 2208, 124.04), yaw = 180 },
                { pos = Vector(2416, 2316, 123.7), yaw = 180 },
                { pos = Vector(2416, 2444, 127.62), yaw = 180 },
                { pos = Vector(2424, 2100, 123.76), yaw = 180 },
                { pos = Vector(2428, 1964, 123.34), yaw = 180 },
                { pos = Vector(2432, 1840, 127.05), yaw = 180 },
                { pos = Vector(2448, 2544, 137.96), yaw = 180 },
                { pos = Vector(2504, 2400, 129.55), yaw = 180 },
                { pos = Vector(2508, 2300, 128.24), yaw = 180 },
                { pos = Vector(2512, 2112, 128.26), yaw = 180 },
                { pos = Vector(2512, 2208, 128.53), yaw = 180 },
                { pos = Vector(2516, 2000, 127.65), yaw = 180 },
                { pos = Vector(2528, 1872, 128.51), yaw = 180 }
            }
        }
    }
}
