-- Authored objective data for de_dust2, measured in game on 2026-11-29 (notes/39-css-map-objectives.md
-- section 12). Ordinary spawns stay auto-detected (03-mapdata.md d.3), so the first spawn of a match stays in
-- the team base. Per point: nav place, team-axis ratio r (0 = T spawn, 1 = CT spawn), cover = share of 16
-- directions blocked within 400 units (full: at standing eye height, low: only at crouch height) and exits =
-- independent routes out of the 350-unit neighbourhood (1 would be a dead end).
MAP.Name = "de_dust2"

MAP.Modes = {
    dom = {
        -- Paths AB 2709, BC 3302, AC 5443; mirror asymmetry 157 / 39 units (D 3878).
        flags = {
            -- A: Tunnel, r 0.33, cover 0.56 (full 0.50, low 0.06), exits 4
            A = Vector(-1612.5, 525, 16.83),
            -- B: Middle, r 0.46, cover 0.75 (full 0.69, low 0.06), exits 3
            B = Vector(-387.5, 875, -21.27),
            -- C: Side, r 0.65, cover 0.69 (full 0.69, low 0.00), exits 2
            C = Vector(1387.5, 1487.5, 2.38)
        }
    },
    hardpoint = {
        -- Rotation order as listed; bias -0.018, rotation legs 4948, 2919, 1160, 3286.
        zones = {
            -- 1: Side, r 0.50, cover 0.44 (full 0.44, low 0.00), exits 3
            { id = "Side", pos = Vector(962.5, 975, 1.68), radius = 160, above = 96, below = 16 },
            -- 2: Tunnel, r 0.45, cover 0.81 (full 0.81, low 0.00), exits 2
            { id = "Tunnel", pos = Vector(-1937.5, 1175, 32.03), radius = 160, above = 96, below = 16 },
            -- 3: Middle, r 0.34, cover 0.63 (full 0.63, low 0.00), exits 3
            { id = "Middle", pos = Vector(-475, 450, 6), radius = 160, above = 96, below = 16 },
            -- 4: DoubleDoors, r 0.63, cover 0.88 (full 0.88, low 0.00), exits 4
            { id = "DoubleDoors", pos = Vector(-487.5, 1562.5, -121.69), radius = 160, above = 96, below = 16 }
        }
    },
    snd = {
        -- Real func_bomb_target sites, A/B labels from the nav places; spawns are the
        -- floor-snapped T (side 1, attackers) and CT (side 2) spawn entities.
        sites = {
            -- A: BombsiteA, r 0.68, cover 0.50 (full 0.06, low 0.44), exits 3
            { id = "A", pos = Vector(1162.5, 2450, 96.03), radius = 89, above = 96.97, below = 16,
                approach = Vector(1162.5, 2450, 96.03) },
            -- B: BombsiteB, r 0.65, cover 0.88 (full 0.69, low 0.19), exits 3
            { id = "B", pos = Vector(-1537.5, 2712.5, 1.9), radius = 185, above = 95.1, below = 16,
                approach = Vector(-1537.5, 2712.5, 1.9) }
        },
        bomb = Vector(-1040, -912, 141.4),
        spawns = {
            [1] = {
                { pos = Vector(-1040, -912, 141.4), yaw = 156 },
                { pos = Vector(-1024, -784, 130.43), yaw = 156 },
                { pos = Vector(-1024, -688, 129.17), yaw = 140 },
                { pos = Vector(-928, -872, 130.99), yaw = 140 },
                { pos = Vector(-928, -776, 129.62), yaw = 140 },
                { pos = Vector(-832, -856, 128.67), yaw = 10 },
                { pos = Vector(-832, -760, 130.01), yaw = 159 },
                { pos = Vector(-736, -920, 141.75), yaw = 356 },
                { pos = Vector(-736, -824, 133.41), yaw = 0 },
                { pos = Vector(-736, -736, 135.99), yaw = 0 },
                { pos = Vector(-648, -920, 142.44), yaw = 356 },
                { pos = Vector(-648, -824, 134.56), yaw = 0 },
                { pos = Vector(-648, -736, 136.88), yaw = 0 },
                { pos = Vector(-552, -920, 148.12), yaw = 356 },
                { pos = Vector(-552, -824, 132.52), yaw = 0 },
                { pos = Vector(-552, -736, 134.45), yaw = 0 },
                { pos = Vector(-464, -952, 143.01), yaw = 356 },
                { pos = Vector(-464, -856, 122.7), yaw = 356 },
                { pos = Vector(-464, -760, 121.58), yaw = 0 },
                { pos = Vector(-464, -672, 125.6), yaw = 0 }
            },
            [2] = {
                { pos = Vector(160, 2144, -126.45), yaw = 180 },
                { pos = Vector(160, 2224, -125.92), yaw = 222 },
                { pos = Vector(160, 2304, -126.05), yaw = 255 },
                { pos = Vector(160, 2384, -126.99), yaw = 255 },
                { pos = Vector(160, 2464, -121.07), yaw = 255 },
                { pos = Vector(256, 2144, -126.85), yaw = 180 },
                { pos = Vector(256, 2224, -126.19), yaw = 222 },
                { pos = Vector(256, 2304, -126.05), yaw = 255 },
                { pos = Vector(256, 2384, -126.67), yaw = 255 },
                { pos = Vector(256, 2464, -118.66), yaw = 255 },
                { pos = Vector(352, 2144, -126.9), yaw = 0 },
                { pos = Vector(352, 2224, -127.46), yaw = 324 },
                { pos = Vector(352, 2304, -127.29), yaw = 255 },
                { pos = Vector(352, 2384, -126.24), yaw = 255 },
                { pos = Vector(352, 2464, -116.32), yaw = 255 },
                { pos = Vector(448, 2144, -126.83), yaw = 0 },
                { pos = Vector(448, 2224, -126.57), yaw = 324 },
                { pos = Vector(448, 2304, -122.26), yaw = 255 },
                { pos = Vector(448, 2384, -117.94), yaw = 255 },
                { pos = Vector(448, 2464, -114.59), yaw = 255 }
            }
        }
    }
}
