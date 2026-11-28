-- Authored objective data for de_train, measured in game on 2026-11-29 (notes/39-css-map-objectives.md
-- section 12). Ordinary spawns stay auto-detected (03-mapdata.md d.3), so the first spawn of a match stays in
-- the team base. Per point: nav place, team-axis ratio r (0 = T spawn, 1 = CT spawn), cover = share of 16
-- directions blocked within 400 units (full: at standing eye height, low: only at crouch height) and exits =
-- independent routes out of the 350-unit neighbourhood (1 would be a dead end).
MAP.Name = "de_train"

MAP.Modes = {
    dom = {
        -- Paths AB 2489, BC 2433, AC 4922; mirror asymmetry 11 / 16 units (D 4723).
        flags = {
            -- A: BackAlley, r 0.25, cover 0.81 (full 0.81, low 0.00), exits 3
            A = Vector(87.5, 1462.5, -218.23),
            -- B: BombsiteA, r 0.45, cover 0.75 (full 0.69, low 0.06), exits 4
            B = Vector(125, 325, -227.59),
            -- C: BombsiteB, r 0.75, cover 0.88 (full 0.75, low 0.13), exits 8
            C = Vector(512.5, -1150, -351.97)
        }
    },
    hardpoint = {
        -- Rotation order as listed; bias -0.010, rotation legs 3759, 5381, 4632, 4073.
        zones = {
            -- 1: BombsiteA, r 0.51, cover 0.56 (full 0.50, low 0.06), exits 7
            { id = "BombsiteA", pos = Vector(350, 150, -219.43), radius = 160, above = 96, below = 16 },
            -- 2: BombsiteB, r 0.65, cover 0.69 (full 0.69, low 0.00), exits 2
            { id = "BombsiteB", pos = Vector(-370.87, -1510.15, -288.34), radius = 160, above = 96, below = 16 },
            -- 3: SideAlley, r 0.46, cover 0.69 (full 0.69, low 0.00), exits 3
            { id = "SideAlley", pos = Vector(1387.5, 1587.5, -224.04), radius = 160, above = 96, below = 16 },
            -- 4: Bathroom, r 0.35, cover 0.94 (full 0.94, low 0.00), exits 5
            { id = "Bathroom", pos = Vector(-850, -37.5, 16.03), radius = 160, above = 96, below = 16 }
        }
    },
    snd = {
        -- Real func_bomb_target sites, A/B labels from the targetnames; spawns are the
        -- floor-snapped T (side 1, attackers) and CT (side 2) spawn entities.
        sites = {
            -- A: BombsiteA, r 0.67, cover 0.88 (full 0.81, low 0.06), exits 3
            { id = "A", pos = Vector(1250, -237.5, -215.97), radius = 81, above = 128.97, below = 16,
                approach = Vector(1250, -237.5, -215.97) },
            -- B: BombsiteB, r 0.70, cover 0.63 (full 0.44, low 0.19), exits 5
            { id = "B", pos = Vector(112.5, -1212.5, -351.97), radius = 81, above = 128.97, below = 16,
                approach = Vector(112.5, -1212.5, -351.97) }
        },
        bomb = Vector(-1952, 1632, -217.79),
        spawns = {
            [1] = {
                { pos = Vector(-1952, 1632, -217.79), yaw = 0 },
                { pos = Vector(-1935, 1536, -217.12), yaw = 0 },
                { pos = Vector(-1904, 1332, -214.74), yaw = 45 },
                { pos = Vector(-1904, 1424, -216.02), yaw = 0 },
                { pos = Vector(-1904, 1712, -224.15), yaw = 270 },
                { pos = Vector(-1824, 1616, -227.29), yaw = 315 },
                { pos = Vector(-1792, 1376, -221.36), yaw = 0 },
                { pos = Vector(-1792, 1472, -226.85), yaw = 270 },
                { pos = Vector(-1792, 1760, -216.32), yaw = 270 },
                { pos = Vector(-1760, 1568, -225.87), yaw = 270 },
                { pos = Vector(-1712, 1696, -227.06), yaw = 270 },
                { pos = Vector(-1696, 1312, -221.35), yaw = 45 },
                { pos = Vector(-1680, 1456, -226.72), yaw = 315 },
                { pos = Vector(-1600, 1376, -227.57), yaw = 0 },
                { pos = Vector(-1536, 1504, -225.45), yaw = 270 },
                { pos = Vector(-1488, 1312, -226.73), yaw = 0 },
                { pos = Vector(-1472, 1440, -227.3), yaw = 0 },
                { pos = Vector(-1406, 1496, -226.15), yaw = 0 },
                { pos = Vector(-1312, 1312, -226.49), yaw = 0 },
                { pos = Vector(-1312, 1440, -228.04), yaw = 0 }
            },
            [2] = {
                { pos = Vector(1504, -1280, -323.97), yaw = 0 },
                { pos = Vector(1536, -1600, -323.97), yaw = 45 },
                { pos = Vector(1536, -1088, -323.97), yaw = 90 },
                { pos = Vector(1600, -1488, -323.97), yaw = 90 },
                { pos = Vector(1600, -1264, -323.97), yaw = 90 },
                { pos = Vector(1632, -1360, -323.97), yaw = 0 },
                { pos = Vector(1664, -1584, -323.97), yaw = 90 },
                { pos = Vector(1680, -1168, -323.97), yaw = 180 },
                { pos = Vector(1696, -1056, -323.97), yaw = 90 },
                { pos = Vector(1728, -1428, -323.97), yaw = 134 },
                { pos = Vector(1760, -1536, -323.97), yaw = 135 },
                { pos = Vector(1776, -1712, -323.97), yaw = 180 },
                { pos = Vector(1856, -1344, -283.97), yaw = 180 },
                { pos = Vector(1872, -1760, -323.97), yaw = 90 },
                { pos = Vector(1888, -1584, -323.97), yaw = 180 },
                { pos = Vector(1904, -1168, -283.97), yaw = 180 },
                { pos = Vector(1978, -1698, -323.97), yaw = 90 },
                { pos = Vector(1984, -1424, -283.97), yaw = 180 },
                { pos = Vector(1984, -1264, -283.97), yaw = 180 },
                { pos = Vector(1988, -1548, -323.97), yaw = 180 }
            }
        }
    }
}
