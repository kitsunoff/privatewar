-- Authored objective data for de_dust, measured in game on 2026-11-29 (notes/39-css-map-objectives.md
-- section 12). Ordinary spawns stay auto-detected (03-mapdata.md d.3), so the first spawn of a match stays in
-- the team base. Per point: nav place, team-axis ratio r (0 = T spawn, 1 = CT spawn), cover = share of 16
-- directions blocked within 400 units (full: at standing eye height, low: only at crouch height) and exits =
-- independent routes out of the 350-unit neighbourhood (1 would be a dead end).
MAP.Name = "de_dust"

MAP.Modes = {
    dom = {
        -- Paths AB 3249, BC 2409, AC 4552; mirror asymmetry 55 / 1 units (D 7109).
        flags = {
            -- A: Bridge, r 0.32, cover 0.69 (full 0.13, low 0.56), exits 3
            A = Vector(-1250, 2875, -16.25),
            -- B: Middle, r 0.49, cover 0.81 (full 0.81, low 0.00), exits 3
            B = Vector(112.5, 1412.5, 32.03),
            -- C: Front, r 0.68, cover 0.81 (full 0.44, low 0.38), exits 2
            C = Vector(-587.5, 450, 0.06)
        }
    },
    hardpoint = {
        -- Rotation order as listed; bias -0.015, rotation legs 5705, 4749, 3491, 3564.
        zones = {
            -- 1: BombsiteA, r 0.58, cover 0.63 (full 0.31, low 0.31), exits 3
            { id = "BombsiteA", pos = Vector(2212.5, 725, 1.83), radius = 160, above = 96, below = 16 },
            -- 2: Back, r 0.34, cover 0.56 (full 0.56, low 0.00), exits 3
            { id = "Back", pos = Vector(-1675, 2700, 32.03), radius = 160, above = 96, below = 16 },
            -- 3: Front, r 0.68, cover 0.81 (full 0.44, low 0.38), exits 2
            { id = "Front", pos = Vector(-587.5, 450, 0.06), radius = 160, above = 96, below = 16 },
            -- 4: Back, r 0.34, cover 0.75 (full 0.75, low 0.00), exits 3
            { id = "Back 4", pos = Vector(250, 2075, 8.8), radius = 160, above = 96, below = 16 }
        }
    },
    snd = {
        -- Real func_bomb_target sites, A/B labels from the nav places; spawns are the
        -- floor-snapped T (side 1, attackers) and CT (side 2) spawn entities.
        sites = {
            -- A: BombsiteA, r 0.60, cover 0.63 (full 0.44, low 0.19), exits 2
            { id = "A", pos = Vector(1950, 662.5, 4.63), radius = 225, above = 156.37, below = 16,
                approach = Vector(1950, 662.5, 4.63) },
            -- B: BombsiteB, r 0.99, cover 0.81 (full 0.75, low 0.06), exits 3
            { id = "B", pos = Vector(387.5, -1687.5, 64), radius = 185, above = 129, below = 16,
                approach = Vector(387.5, -1687.5, 64) }
        },
        bomb = Vector(944, 3520, -123.97),
        spawns = {
            [1] = {
                { pos = Vector(944, 3520, -123.97), yaw = 180 },
                { pos = Vector(1016, 3392, -123.97), yaw = 180 },
                { pos = Vector(1072, 3504, -126.25), yaw = 180 },
                { pos = Vector(1136, 3248, -125.84), yaw = 135 },
                { pos = Vector(1136, 3376, -119.97), yaw = 180 },
                { pos = Vector(1200, 3504, -122.82), yaw = 180 },
                { pos = Vector(1248, 3208, -127.81), yaw = 180 },
                { pos = Vector(1280, 3344, -127.97), yaw = 180 },
                { pos = Vector(1376, 3168, -126.64), yaw = 180 },
                { pos = Vector(1376, 3448, -127.22), yaw = 180 },
                { pos = Vector(1392, 3040, -127.3), yaw = 180 },
                { pos = Vector(1392, 3304, -127.97), yaw = 180 },
                { pos = Vector(1496, 3528, -115.73), yaw = 180 },
                { pos = Vector(1504, 3264, -127.97), yaw = 180 },
                { pos = Vector(1528, 3384, -127.97), yaw = 180 },
                { pos = Vector(1536, 3008, -126.06), yaw = 180 },
                { pos = Vector(1536, 3136, -127.97), yaw = 180 },
                { pos = Vector(1648, 3240, -127.97), yaw = 180 },
                { pos = Vector(1664, 3064, -127.97), yaw = 180 },
                { pos = Vector(1664, 3456, -125.22), yaw = 180 },
                { pos = Vector(1736, 3344, -127.97), yaw = 180 }
            },
            [2] = {
                { pos = Vector(-688, -1616, 64.03), yaw = 62 },
                { pos = Vector(-624, -1728, 64.03), yaw = 31 },
                { pos = Vector(-576, -1584, 64.03), yaw = 29 },
                { pos = Vector(-512, -1728, 64.03), yaw = 31 },
                { pos = Vector(-448, -1600, 63.93), yaw = 13 },
                { pos = Vector(-384, -1760, 64.03), yaw = 61 },
                { pos = Vector(-336, -1648, 64.03), yaw = 76 },
                { pos = Vector(-336, -1520, 64.03), yaw = 35 },
                { pos = Vector(-224, -1744, 64.03), yaw = 62 },
                { pos = Vector(-224, -1504, 64.03), yaw = 19 },
                { pos = Vector(-208, -1616, 64.03), yaw = 45 },
                { pos = Vector(-96, -1664, 64.03), yaw = 70 },
                { pos = Vector(-96, -1536, 64.03), yaw = 83 },
                { pos = Vector(16, -1584, 64.03), yaw = 83 },
                { pos = Vector(120, -1496, 64.03), yaw = 83 },
                { pos = Vector(160, -1712, 64.03), yaw = 112 },
                { pos = Vector(176, -1600, 64.03), yaw = 83 },
                { pos = Vector(264, -1740, 64.03), yaw = 83 },
                { pos = Vector(352, -1600, 64.03), yaw = 83 },
                { pos = Vector(440, -1700, 64.03), yaw = 83 }
            }
        }
    }
}
