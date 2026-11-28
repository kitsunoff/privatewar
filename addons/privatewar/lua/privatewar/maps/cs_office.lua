-- Authored objective data for cs_office, measured in game on 2026-11-29 (notes/39-css-map-objectives.md
-- section 12). Ordinary spawns stay auto-detected (03-mapdata.md d.3), so the first spawn of a match stays in
-- the team base. Per point: nav place, team-axis ratio r (0 = T spawn, 1 = CT spawn), cover = share of 16
-- directions blocked within 400 units (full: at standing eye height, low: only at crouch height) and exits =
-- independent routes out of the 350-unit neighbourhood (1 would be a dead end).
MAP.Name = "cs_office"

MAP.Modes = {
    dom = {
        -- Paths AB 902, BC 3337, AC 2563; mirror asymmetry 4 / 84 units (D 3390).
        flags = {
            -- A: BackWay, r 0.25, cover 0.88 (full 0.88, low 0.00), exits 4
            A = Vector(937.5, -900, -159.97),
            -- B: BackYard, r 0.51, cover 0.56 (full 0.56, low 0.00), exits 2
            B = Vector(937.5, -1725, -312.59),
            -- C: FrontYard, r 0.75, cover 0.31 (full 0.25, low 0.06), exits 4
            C = Vector(-1087.5, -700, -326.03)
        }
    },
    hardpoint = {
        -- Rotation order as listed; bias 0.053, rotation legs 4213, 2693, 1572, 3538.
        zones = {
            -- 1: BackYard, r 0.51, cover 0.56 (full 0.56, low 0.00), exits 2
            { id = "BackYard", pos = Vector(937.5, -1725, -312.59), radius = 160, above = 96, below = 16 },
            -- 2: FrontYard, r 0.66, cover 0.81 (full 0.81, low 0.00), exits 2
            { id = "FrontYard", pos = Vector(-1362.5, 125, -300.94), radius = 160, above = 96, below = 16 },
            -- 3: SideHall, r 0.38, cover 0.94 (full 0.81, low 0.13), exits 3
            { id = "SideHall", pos = Vector(150, -87.5, -159.97), radius = 160, above = 96, below = 16 },
            -- 4: FrontYard, r 0.66, cover 0.81 (full 0.69, low 0.13), exits 3
            { id = "FrontYard 4", pos = Vector(-650, -837.5, -326.29), radius = 160, above = 96, below = 16 }
        }
    },
    snd = {
        -- Beta, needs human check: generated sites (generic), attackers are the CT
        -- spawns (side 1), defenders the T spawns (side 2).
        sites = {
            -- A: MainHall, r 0.42, cover 0.94 (full 0.94, low 0.00), exits 4
            { id = "A", pos = Vector(-212.5, -487.5, -159.97), radius = 160, above = 96, below = 16,
                approach = Vector(-212.5, -487.5, -159.97) },
            -- B: BackYard, r 0.40, cover 0.63 (full 0.63, low 0.00), exits 3
            { id = "B", pos = Vector(1225, -1262.5, -311.27), radius = 160, above = 96, below = 16,
                approach = Vector(1225, -1262.5, -311.27) }
        },
        bomb = Vector(-1417, -1946, -335.97),
        spawns = {
            [1] = {
                { pos = Vector(-1417, -1946, -335.97), yaw = 90 },
                { pos = Vector(-1400, -1696, -335.97), yaw = 58 },
                { pos = Vector(-1345, -1846, -335.97), yaw = 90 },
                { pos = Vector(-1300, -1976, -335.97), yaw = 34 },
                { pos = Vector(-1280, -1468, -335.97), yaw = 90 },
                { pos = Vector(-1277, -1732, -335.97), yaw = 90 },
                { pos = Vector(-1272, -1584, -335.97), yaw = 90 },
                { pos = Vector(-1184, -1456, -335.97), yaw = 90 },
                { pos = Vector(-1180, -1925, -335.97), yaw = 0 },
                { pos = Vector(-1172, -1660, -335.97), yaw = 90 },
                { pos = Vector(-1170, -1791, -335.97), yaw = 90 },
                { pos = Vector(-1112, -1552, -335.97), yaw = 90 },
                { pos = Vector(-1088, -2004, -335.97), yaw = 0 },
                { pos = Vector(-1056, -1856, -335.97), yaw = 0 },
                { pos = Vector(-929, -2101, -335.97), yaw = 0 },
                { pos = Vector(-928, -1782, -335.97), yaw = 0 },
                { pos = Vector(-920, -1930, -335.97), yaw = 0 },
                { pos = Vector(-780, -2002, -335.97), yaw = 0 },
                { pos = Vector(-752, -1744, -335.97), yaw = 0 },
                { pos = Vector(-664, -1876, -335.97), yaw = 0 }
            },
            [2] = {
                { pos = Vector(900, 56, -159.97), yaw = 281 },
                { pos = Vector(1020, 180, -159.97), yaw = 293 },
                { pos = Vector(1052, 68, -159.97), yaw = 257 },
                { pos = Vector(1160, 296, -159.97), yaw = 293 },
                { pos = Vector(1228, 188, -159.97), yaw = 180 },
                { pos = Vector(1328, 268, -159.97), yaw = 180 },
                { pos = Vector(1332, 116, -159.97), yaw = 180 },
                { pos = Vector(1336, 732, -159.97), yaw = 307 },
                { pos = Vector(1356, 484, -159.97), yaw = 51 },
                { pos = Vector(1420, 624, -159.97), yaw = 94 },
                { pos = Vector(1440, 184, -159.97), yaw = 180 },
                { pos = Vector(1484, 508, -159.97), yaw = 153 },
                { pos = Vector(1500, 728, -159.97), yaw = 225 },
                { pos = Vector(1516, 289, -159.97), yaw = 223 },
                { pos = Vector(1536, 76, -159.97), yaw = 128 },
                { pos = Vector(1596, 560, -159.97), yaw = 153 },
                { pos = Vector(1636, 728, -159.97), yaw = 273 },
                { pos = Vector(1728, 528, -159.97), yaw = 153 },
                { pos = Vector(1804, -472, -159.97), yaw = 183 },
                { pos = Vector(1808, 160, -159.97), yaw = 183 }
            }
        }
    }
}
