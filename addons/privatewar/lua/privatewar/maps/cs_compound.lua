-- Authored objective data for cs_compound, measured in game on 2026-11-29 (notes/39-css-map-objectives.md
-- section 12). Ordinary spawns stay auto-detected (03-mapdata.md d.3), so the first spawn of a match stays in
-- the team base. Per point: nav place, team-axis ratio r (0 = T spawn, 1 = CT spawn), cover = share of 16
-- directions blocked within 400 units (full: at standing eye height, low: only at crouch height) and exits =
-- independent routes out of the 350-unit neighbourhood (1 would be a dead end).
MAP.Name = "cs_compound"

MAP.Modes = {
    dom = {
        -- Paths AB 3543, BC 1381, AC 3923; mirror asymmetry 64 / 115 units (D 4133).
        flags = {
            -- A: Side, r 0.29, cover 0.38 (full 0.38, low 0.00), exits 3
            A = Vector(2787.5, -625, 1.35),
            -- B: FarSide, r 0.51, cover 0.69 (full 0.63, low 0.06), exits 2
            B = Vector(712.5, 912.5, 0.03),
            -- C: FarSide, r 0.73, cover 0.50 (full 0.50, low 0.00), exits 2
            C = Vector(1112.5, 1437.5, 3.18)
        }
    },
    hardpoint = {
        -- Rotation order as listed; bias -0.057, rotation legs 5009, 4619, 3086, 4033.
        zones = {
            -- 1: FarSide, r 0.51, cover 0.69 (full 0.63, low 0.06), exits 2
            { id = "FarSide", pos = Vector(712.5, 912.5, 0.03), radius = 160, above = 96, below = 16 },
            -- 2: Outside, r 0.57, cover 0.44 (full 0.44, low 0.00), exits 2
            { id = "Outside", pos = Vector(4187.5, 1062.5, 1.3), radius = 160, above = 96, below = 16 },
            -- 3: Back, r 0.32, cover 0.31 (full 0.13, low 0.19), exits 5
            { id = "Back", pos = Vector(1212.5, -1287.5, 3.51), radius = 160, above = 96, below = 16 },
            -- 4: Side, r 0.37, cover 0.56 (full 0.56, low 0.00), exits 2
            { id = "Side", pos = Vector(3162.5, -887.5, 2.83), radius = 160, above = 96, below = 16 }
        }
    },
    snd = {
        -- Beta, needs human check: generated sites (cluster + generic), attackers are the CT
        -- spawns (side 1), defenders the T spawns (side 2).
        sites = {
            -- A: FarSide, r 0.36, cover 0.63 (full 0.56, low 0.06), exits 4
            { id = "A", pos = Vector(637.5, 387.5, 0.03), radius = 160, above = 96, below = 16,
                approach = Vector(637.5, 387.5, 0.03) },
            -- B: Back, r 0.25, cover 0.81 (full 0.69, low 0.13), exits 3
            { id = "B", pos = Vector(1662.5, -1337.5, 0.9), radius = 160, above = 96, below = 16,
                approach = Vector(1662.5, -1337.5, 0.9) }
        },
        bomb = Vector(1600, 2712, 0.03),
        spawns = {
            [1] = {
                { pos = Vector(1600, 2712, 0.03), yaw = 225 },
                { pos = Vector(1664, 2656, 0.03), yaw = 225 },
                { pos = Vector(1696, 2800, 0.03), yaw = 225 },
                { pos = Vector(1760, 2752, 0.03), yaw = 225 },
                { pos = Vector(1871.67, 2408, 8.03), yaw = 270 },
                { pos = Vector(1882.98, 2532.45, 8.03), yaw = 270 },
                { pos = Vector(1973.49, 2408, 8.03), yaw = 270 },
                { pos = Vector(1973.49, 2543.76, 8.03), yaw = 270 },
                { pos = Vector(2064, 2408, 8.03), yaw = 270 },
                { pos = Vector(2064, 2532.45, 8.03), yaw = 270 },
                { pos = Vector(2208, 2288, 8.03), yaw = 225 },
                { pos = Vector(2280, 2216, 8.03), yaw = 225 },
                { pos = Vector(2304, 2368, 8.03), yaw = 225 },
                { pos = Vector(2344, 2152, 8.03), yaw = 225 },
                { pos = Vector(2376, 2312, 8.03), yaw = 225 },
                { pos = Vector(2432, 2240, 8.03), yaw = 225 }
            },
            [2] = {
                { pos = Vector(1696, -736, 0.03), yaw = 90 },
                { pos = Vector(1792, -736, 0.03), yaw = 90 },
                { pos = Vector(1792, -624, 0.03), yaw = 90 },
                { pos = Vector(1872, -834, 258.03), yaw = 90 },
                { pos = Vector(1888, -736, 0.03), yaw = 90 },
                { pos = Vector(1888, -624, 0.03), yaw = 90 },
                { pos = Vector(1888, -528, 0.03), yaw = 90 },
                { pos = Vector(1968, -834, 258.03), yaw = 90 },
                { pos = Vector(1984, -736, 0.03), yaw = 90 },
                { pos = Vector(1984, -624, 0.03), yaw = 90 },
                { pos = Vector(1984, -528, 0.03), yaw = 90 },
                { pos = Vector(2080, -736, 0.03), yaw = 90 },
                { pos = Vector(2080, -624, 0.03), yaw = 90 },
                { pos = Vector(2080, -512, 0.03), yaw = 135 },
                { pos = Vector(2176, -736, 0.03), yaw = 90 },
                { pos = Vector(2176, -624, 0.03), yaw = 135 }
            }
        }
    }
}
