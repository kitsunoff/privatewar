-- Authored objective data for de_piranesi, measured in game on 2026-11-29 (notes/39-css-map-objectives.md
-- section 12). Ordinary spawns stay auto-detected (03-mapdata.md d.3), so the first spawn of a match stays in
-- the team base. Per point: nav place, team-axis ratio r (0 = T spawn, 1 = CT spawn), cover = share of 16
-- directions blocked within 400 units (full: at standing eye height, low: only at crouch height) and exits =
-- independent routes out of the 350-unit neighbourhood (1 would be a dead end).
MAP.Name = "de_piranesi"

MAP.Modes = {
    dom = {
        -- Paths AB 1886, BC 2380, AC 2078; mirror asymmetry 29 / 207 units (D 6181).
        flags = {
            -- A: SideHall, r 0.36, cover 0.88 (full 0.88, low 0.00), exits 3
            A = Vector(912.5, 637.5, 176.03),
            -- B: BombsiteA, r 0.52, cover 0.69 (full 0.56, low 0.13), exits 7
            B = Vector(100, -300, -71.97),
            -- C: FrontRoom, r 0.66, cover 0.94 (full 0.88, low 0.06), exits 3
            C = Vector(-650, 675, 184.03)
        }
    },
    hardpoint = {
        -- Rotation order as listed; bias 0.010, rotation legs 4421, 2929, 2856, 2119.
        zones = {
            -- 1: BombsiteA, r 0.52, cover 0.69 (full 0.56, low 0.13), exits 7
            { id = "BombsiteA", pos = Vector(100, -300, -71.97), radius = 160, above = 96, below = 16 },
            -- 2: BombsiteB, r 0.54, cover 0.63 (full 0.63, low 0.00), exits 2
            { id = "BombsiteB", pos = Vector(-1400, 2550, 211.98), radius = 160, above = 96, below = 16 },
            -- 3: Courtyard, r 0.65, cover 0.44 (full 0.44, low 0.00), exits 4
            { id = "Courtyard", pos = Vector(-1137.5, 600, 479.68), radius = 160, above = 96, below = 16 },
            -- 4: Side, r 0.33, cover 0.63 (full 0.56, low 0.06), exits 3
            { id = "Side", pos = Vector(212.5, 1537.5, 64.03), radius = 160, above = 96, below = 16 }
        }
    },
    snd = {
        -- Real func_bomb_target sites, A/B labels from the nav places; spawns are the
        -- floor-snapped T (side 1, attackers) and CT (side 2) spawn entities.
        sites = {
            -- A: BombsiteA, r 0.62, cover 0.81 (full 0.63, low 0.19), exits 2
            { id = "A", pos = Vector(-175, -650, 96.03), radius = 193, above = 80.97, below = 16,
                approach = Vector(-175, -650, 96.03) },
            -- B: BombsiteB, r 0.55, cover 0.69 (full 0.63, low 0.06), exits 1
            { id = "B", pos = Vector(-1662.5, 2462.5, 224.03), radius = 257, above = 72, below = 16,
                approach = Vector(-1662.5, 2462.5, 224.03) }
        },
        bomb = Vector(1968, 1647.96, 137.03),
        spawns = {
            [1] = {
                { pos = Vector(1968, 1647.96, 137.03), yaw = 270 },
                { pos = Vector(1984, 1120, 248.03), yaw = 225 },
                { pos = Vector(1984, 1232, 192.03), yaw = 270 },
                { pos = Vector(1984, 1344, 136.03), yaw = 270 },
                { pos = Vector(1984, 1472, 128.03), yaw = 270 },
                { pos = Vector(2079.07, 1648, 137.03), yaw = 270 },
                { pos = Vector(2080, 1568.04, 126.81), yaw = 270 },
                { pos = Vector(2111.07, 1232.04, 192.01), yaw = 270 },
                { pos = Vector(2111.07, 1344.04, 136.01), yaw = 270 },
                { pos = Vector(2112, 1120, 248.03), yaw = 225 },
                { pos = Vector(2112, 1472, 128.03), yaw = 225 },
                { pos = Vector(2176, 992, 256.03), yaw = 225 },
                { pos = Vector(2224, 1136, 248.03), yaw = 225 },
                { pos = Vector(2240, 1052, 248.92), yaw = 225 },
                { pos = Vector(2240, 1220, 248.03), yaw = 225 },
                { pos = Vector(2240, 1296, 252.3), yaw = 225 },
                { pos = Vector(2272, 944, 270.08), yaw = 180 },
                { pos = Vector(2320, 1032, 259.59), yaw = 225 },
                { pos = Vector(2352, 1168, 258.7), yaw = 225 }
            },
            [2] = {
                { pos = Vector(-2786, 62, 152.03), yaw = 0 },
                { pos = Vector(-2786, 190, 152.03), yaw = 0 },
                { pos = Vector(-2785, -81, 152.03), yaw = 0 },
                { pos = Vector(-2784.93, -208.52, 152.03), yaw = 45 },
                { pos = Vector(-2674, -81, 152.03), yaw = 0 },
                { pos = Vector(-2674, 47, 152.03), yaw = 0 },
                { pos = Vector(-2674, 175, 152.03), yaw = 0 },
                { pos = Vector(-2673.07, -209.48, 152.03), yaw = 45 },
                { pos = Vector(-2596, -284, 152.03), yaw = 45 },
                { pos = Vector(-2552, 144, 152.03), yaw = 0 },
                { pos = Vector(-2546, -81, 152.03), yaw = 45 },
                { pos = Vector(-2546, 47, 152.03), yaw = 0 },
                { pos = Vector(-2534, -182, 152.03), yaw = 45 },
                { pos = Vector(-2420, -160, 152.03), yaw = 45 },
                { pos = Vector(-2420, 316, 152.03), yaw = 315 },
                { pos = Vector(-2418, 14, 152.03), yaw = 0 },
                { pos = Vector(-2418, 142, 152.03), yaw = 0 },
                { pos = Vector(-2408, -304, 160.03), yaw = 90 },
                { pos = Vector(-2316, 364, 152.03), yaw = 270 },
                { pos = Vector(-2312, 252, 152.03), yaw = 315 }
            }
        }
    }
}
