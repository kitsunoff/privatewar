-- Authored objective data for de_tides, measured in game on 2026-11-29 (notes/39-css-map-objectives.md
-- section 12). Ordinary spawns stay auto-detected (03-mapdata.md d.3), so the first spawn of a match stays in
-- the team base. Per point: nav place, team-axis ratio r (0 = T spawn, 1 = CT spawn), cover = share of 16
-- directions blocked within 400 units (full: at standing eye height, low: only at crouch height) and exits =
-- independent routes out of the 350-unit neighbourhood (1 would be a dead end).
-- Hardpoint is not written: the map is too small for 3 separated balanced zones.
MAP.Name = "de_tides"

MAP.Modes = {
    dom = {
        -- Paths AB 2771, BC 3309, AC 1630; mirror asymmetry 25 / 29 units (D 3191).
        flags = {
            -- A: BombsiteA, r 0.38, cover 0.69 (full 0.56, low 0.13), exits 3
            A = Vector(562.5, -100, -135.93),
            -- B: Bridge, r 0.54, cover 0.88 (full 0.38, low 0.50), exits 4
            B = Vector(-1087.5, -425, -15.87),
            -- C: BombsiteA, r 0.62, cover 0.75 (full 0.75, low 0.00), exits 3
            C = Vector(650, -1525, -52.32)
        }
    },
    snd = {
        -- Real func_bomb_target sites, A/B labels from the targetnames; spawns are the
        -- floor-snapped T (side 1, attackers) and CT (side 2) spawn entities.
        sites = {
            -- A: BombsiteA, r 0.49, cover 0.69 (full 0.56, low 0.13), exits 4
            { id = "A", pos = Vector(587.5, -462.5, 0.03), radius = 113, above = 72, below = 16,
                approach = Vector(587.5, -462.5, 0.03) },
            -- B: BombsiteB, r 1.00, cover 0.75 (full 0.69, low 0.06), exits 5
            { id = "B", pos = Vector(-1187.5, -1412.5, -118.37), radius = 156, above = 106.37, below = 16,
                approach = Vector(-1187.5, -1412.5, -118.37) }
        },
        bomb = Vector(-1072, 960, -95.97),
        spawns = {
            [1] = {
                { pos = Vector(-1072, 960, -95.97), yaw = 270 },
                { pos = Vector(-1056, 784, -95.48), yaw = 345 },
                { pos = Vector(-1056, 880, -95.59), yaw = 270 },
                { pos = Vector(-992, 960, -95.97), yaw = 270 },
                { pos = Vector(-976, 864, -95.97), yaw = 270 },
                { pos = Vector(-960, 768, -95.97), yaw = 330 },
                { pos = Vector(-920, 1000, -95.97), yaw = 270 },
                { pos = Vector(-912, 832, -95.97), yaw = 270 },
                { pos = Vector(-912, 1080, -95.97), yaw = 270 },
                { pos = Vector(-904, 920, -95.97), yaw = 270 },
                { pos = Vector(-864, 1016, -95.97), yaw = 270 },
                { pos = Vector(-848, 1120, -95.97), yaw = 270 },
                { pos = Vector(-836, 848, -95.77), yaw = 270 },
                { pos = Vector(-812, 936, -96.34), yaw = 270 },
                { pos = Vector(-792, 1040, -99.02), yaw = 270 },
                { pos = Vector(-768, 1120, -100.97), yaw = 270 },
                { pos = Vector(-704, 1120, -108.47), yaw = 270 },
                { pos = Vector(-624, 1120, -115.49), yaw = 270 },
                { pos = Vector(-592, 1168, -113.97), yaw = 270 },
                { pos = Vector(-528, 1120, -118.53), yaw = 270 }
            },
            [2] = {
                { pos = Vector(-1224, -1630, -103.97), yaw = 0 },
                { pos = Vector(-1217, -1335, -107.62), yaw = 0 },
                { pos = Vector(-1211, -1431, -117.5), yaw = 0 },
                { pos = Vector(-1184, -1520, -100.9), yaw = 0 },
                { pos = Vector(-1157, -1602, -103.97), yaw = 0 },
                { pos = Vector(-1140, -1418, -122.46), yaw = 0 },
                { pos = Vector(-1136, -1296, -103.97), yaw = 0 },
                { pos = Vector(-1094, -1542, -104.98), yaw = 0 },
                { pos = Vector(-1094, -1492, -117.26), yaw = 0 },
                { pos = Vector(-1088, -1253, -105.41), yaw = 0 },
                { pos = Vector(-1072, -1432, -123.27), yaw = 0 },
                { pos = Vector(-1072, -1344, -111.3), yaw = 0 },
                { pos = Vector(-1035, -1564, -100.87), yaw = 30 },
                { pos = Vector(-1028, -1487, -116.54), yaw = 0 },
                { pos = Vector(-1010, -1384, -120.56), yaw = 21 },
                { pos = Vector(-992, -1255, -107.53), yaw = 0 },
                { pos = Vector(-928, -1440, -116.06), yaw = 21 },
                { pos = Vector(-928, -1360, -113.93), yaw = 21 },
                { pos = Vector(-912, -1597, -103.97), yaw = 30 },
                { pos = Vector(-880, -1408, -111.97), yaw = 21 }
            }
        }
    }
}
