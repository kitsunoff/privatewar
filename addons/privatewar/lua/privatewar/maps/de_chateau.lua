-- Authored objective data for de_chateau, measured in game on 2026-11-29 (notes/39-css-map-objectives.md
-- section 12). Ordinary spawns stay auto-detected (03-mapdata.md d.3), so the first spawn of a match stays in
-- the team base. Per point: nav place, team-axis ratio r (0 = T spawn, 1 = CT spawn), cover = share of 16
-- directions blocked within 400 units (full: at standing eye height, low: only at crouch height) and exits =
-- independent routes out of the 350-unit neighbourhood (1 would be a dead end).
MAP.Name = "de_chateau"

MAP.Modes = {
    dom = {
        -- Paths AB 2978, BC 2041, AC 4602; mirror asymmetry 134 / 23 units (D 4815).
        flags = {
            -- A: BombsiteA, r 0.33, cover 0.88 (full 0.81, low 0.06), exits 4
            A = Vector(300, -362.5, -156.19),
            -- B: BackWay, r 0.53, cover 0.81 (full 0.81, low 0.00), exits 3
            B = Vector(1587.5, 737.5, -158.03),
            -- C: BombsiteB, r 0.65, cover 0.75 (full 0.75, low 0.00), exits 7
            C = Vector(2225, 1450, 0.03)
        }
    },
    hardpoint = {
        -- Rotation order as listed; bias 0.035, rotation legs 4529, 2889, 2354.
        zones = {
            -- 1: WineCellar, r 0.50, cover 0.81 (full 0.81, low 0.00), exits 3
            { id = "WineCellar", pos = Vector(3037.5, 1025, -55.97), radius = 160, above = 96, below = 16 },
            -- 2: BombsiteA, r 0.44, cover 0.69 (full 0.56, low 0.13), exits 8
            { id = "BombsiteA", pos = Vector(137.5, 175, -39.97), radius = 160, above = 96, below = 16 },
            -- 3: Inside, r 0.66, cover 0.75 (full 0.75, low 0.00), exits 3
            { id = "Inside", pos = Vector(1412.5, 1125, 4.2), radius = 160, above = 96, below = 16 }
        }
    },
    snd = {
        -- Real func_bomb_target sites, A/B labels from the nav places; spawns are the
        -- floor-snapped T (side 1, attackers) and CT (side 2) spawn entities.
        sites = {
            -- A: BombsiteA, r 0.44, cover 0.69 (full 0.56, low 0.13), exits 8
            { id = "A", pos = Vector(137.5, 175, -39.97), radius = 185, above = 72, below = 16,
                approach = Vector(137.5, 175, -39.97) },
            -- B: BombsiteB, r 0.65, cover 0.94 (full 0.94, low 0.00), exits 6
            { id = "B", pos = Vector(2275, 1225, 0.03), radius = 185, above = 72, below = 16,
                approach = Vector(2275, 1225, 0.03) }
        },
        bomb = Vector(1148, -897, -102.43),
        spawns = {
            [1] = {
                { pos = Vector(1148, -897, -102.43), yaw = 18 },
                { pos = Vector(1184, -800, -98.97), yaw = 17 },
                { pos = Vector(1202, -1105, -106.28), yaw = 71 },
                { pos = Vector(1216, -968, -109.97), yaw = 54 },
                { pos = Vector(1262, -853, -122.2), yaw = 45 },
                { pos = Vector(1273, -1213, -92.43), yaw = 74 },
                { pos = Vector(1289, -1351, -49.25), yaw = 83 },
                { pos = Vector(1333, -970, -129.53), yaw = 72 },
                { pos = Vector(1350, -1082, -108.04), yaw = 75 },
                { pos = Vector(1387, -864, -144.99), yaw = 69 },
                { pos = Vector(1389, -1173, -78.15), yaw = 84 },
                { pos = Vector(1404, -1260, -50.18), yaw = 85 },
                { pos = Vector(1456, -944, -118.97), yaw = 77 },
                { pos = Vector(1481, -1046, -94.65), yaw = 85 },
                { pos = Vector(1514, -861, -130.7), yaw = 69 },
                { pos = Vector(1522, -1142, -68.4), yaw = 97 },
                { pos = Vector(1572, -1020, -94.16), yaw = 85 },
                { pos = Vector(1580, -1276, -33.62), yaw = 95 },
                { pos = Vector(1613, -1116, -70.76), yaw = 97 },
                { pos = Vector(1671, -1250, -39.28), yaw = 95 }
            },
            [2] = {
                { pos = Vector(868, 2652, -7.97), yaw = 311 },
                { pos = Vector(955, 2816, -7.97), yaw = 280 },
                { pos = Vector(961, 2726, -7.97), yaw = 280 },
                { pos = Vector(980, 2616, -7.97), yaw = 294 },
                { pos = Vector(1093, 2816, -7.97), yaw = 280 },
                { pos = Vector(1101, 2702, -7.97), yaw = 280 },
                { pos = Vector(1109, 2606, -7.97), yaw = 280 },
                { pos = Vector(1182, 2812, -7.97), yaw = 292 },
                { pos = Vector(1189, 2704, -7.97), yaw = 279 },
                { pos = Vector(1231, 2599, -7.97), yaw = 280 },
                { pos = Vector(1261, 2814, -7.97), yaw = 292 },
                { pos = Vector(1268, 2706, -7.97), yaw = 279 },
                { pos = Vector(1344, 2717, -7.97), yaw = 270 },
                { pos = Vector(1350, 2816, -7.97), yaw = 280 },
                { pos = Vector(1378, 2603, -7.97), yaw = 280 },
                { pos = Vector(1463, 2722, -7.97), yaw = 265 },
                { pos = Vector(1466, 2818, -7.97), yaw = 270 },
                { pos = Vector(1527, 2598, -7.97), yaw = 270 },
                { pos = Vector(1572, 2692, -7.97), yaw = 265 },
                { pos = Vector(1664, 2600, -7.97), yaw = 251 }
            }
        }
    }
}
