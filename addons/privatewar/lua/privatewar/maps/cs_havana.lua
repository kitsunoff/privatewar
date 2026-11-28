-- Authored objective data for cs_havana, measured in game on 2026-11-29 (notes/39-css-map-objectives.md
-- section 12). Ordinary spawns stay auto-detected (03-mapdata.md d.3), so the first spawn of a match stays in
-- the team base. Per point: nav place, team-axis ratio r (0 = T spawn, 1 = CT spawn), cover = share of 16
-- directions blocked within 400 units (full: at standing eye height, low: only at crouch height) and exits =
-- independent routes out of the 350-unit neighbourhood (1 would be a dead end).
MAP.Name = "cs_havana"

MAP.Modes = {
    dom = {
        -- Paths AB 3770, BC 4447, AC 1405; mirror asymmetry 64 / 17 units (D 4210).
        flags = {
            -- A: BackAlley, r 0.35, cover 0.81 (full 0.81, low 0.00), exits 3
            A = Vector(925, 1050, 16.03),
            -- B: Dumpster, r 0.45, cover 0.44 (full 0.44, low 0.00), exits 2
            B = Vector(-1025, 475, 16.03),
            -- C: BackAlley, r 0.66, cover 0.69 (full 0.56, low 0.13), exits 3
            C = Vector(1462.5, 12.5, 24.03)
        }
    },
    hardpoint = {
        -- Rotation order as listed; bias -0.017, rotation legs 4610, 2685, 3295, 2410.
        zones = {
            -- 1: BackAlley, r 0.49, cover 0.75 (full 0.50, low 0.25), exits 2
            { id = "BackAlley", pos = Vector(1237.5, 500, 0.03), radius = 160, above = 96, below = 16 },
            -- 2: Dumpster, r 0.43, cover 0.56 (full 0.56, low 0.00), exits 2
            { id = "Dumpster", pos = Vector(-1475, 600, 16.03), radius = 160, above = 96, below = 16 },
            -- 3: Apartments, r 0.68, cover 0.94 (full 0.94, low 0.00), exits 3
            { id = "Apartments", pos = Vector(112.5, -237.5, 32.03), radius = 160, above = 96, below = 16 },
            -- 4: Courtyard, r 0.33, cover 0.44 (full 0.44, low 0.00), exits 4
            { id = "Courtyard", pos = Vector(-50, 1662.5, 17.71), radius = 160, above = 96, below = 16 }
        }
    },
    snd = {
        -- Beta, needs human check: generated sites (generic), attackers are the CT
        -- spawns (side 1), defenders the T spawns (side 2).
        sites = {
            -- A: Dumpster, r 0.41, cover 0.63 (full 0.56, low 0.06), exits 3
            { id = "A", pos = Vector(-1250, 687.5, 0.03), radius = 160, above = 96, below = 16,
                approach = Vector(-1250, 687.5, 0.03) },
            -- B: BackAlley, r 0.37, cover 0.63 (full 0.63, low 0.00), exits 3
            { id = "B", pos = Vector(1212.5, 1187.5, 0.03), radius = 160, above = 96, below = 16,
                approach = Vector(1212.5, 1187.5, 0.03) }
        },
        bomb = Vector(-12, -994, 0.03),
        spawns = {
            [1] = {
                { pos = Vector(-12, -994, 0.03), yaw = 90 },
                { pos = Vector(-12, -792, 0.03), yaw = 90 },
                { pos = Vector(50, -912, 0.03), yaw = 90 },
                { pos = Vector(84, -994, 0.03), yaw = 90 },
                { pos = Vector(84, -792, 0.03), yaw = 90 },
                { pos = Vector(146, -912, 0.03), yaw = 90 },
                { pos = Vector(210, -700, 0.03), yaw = 90 },
                { pos = Vector(216, -796, 0.03), yaw = 90 },
                { pos = Vector(228, -994, 0.03), yaw = 90 },
                { pos = Vector(290, -912, 0.03), yaw = 90 },
                { pos = Vector(404, -994, 0.03), yaw = 90 },
                { pos = Vector(404, -840, 0.03), yaw = 90 },
                { pos = Vector(484, -914, 0.03), yaw = 90 },
                { pos = Vector(484, -760, 0.03), yaw = 90 },
                { pos = Vector(580, -994, 0.03), yaw = 90 },
                { pos = Vector(580, -840, 0.03), yaw = 90 },
                { pos = Vector(660, -930, 0.03), yaw = 90 },
                { pos = Vector(660, -776, 0.03), yaw = 90 },
                { pos = Vector(756, -994, 0.03), yaw = 90 },
                { pos = Vector(756, -840, 0.03), yaw = 90 }
            },
            [2] = {
                { pos = Vector(32, 1000, 248.03), yaw = 271 },
                { pos = Vector(38, 874, 248.03), yaw = 271 },
                { pos = Vector(64, 1107, 248.03), yaw = 84 },
                { pos = Vector(66, 1234, 248.03), yaw = 84 },
                { pos = Vector(118, 936, 248.03), yaw = 271 },
                { pos = Vector(152, 1170, 248.03), yaw = 89 },
                { pos = Vector(168, 1000, 248.03), yaw = 271 },
                { pos = Vector(174, 874, 248.03), yaw = 271 },
                { pos = Vector(200, 1107, 248.03), yaw = 89 },
                { pos = Vector(202, 1234, 248.03), yaw = 89 },
                { pos = Vector(242, 936, 248.03), yaw = 271 },
                { pos = Vector(272, 1170, 248.03), yaw = 86 },
                { pos = Vector(292, 1000, 248.03), yaw = 271 },
                { pos = Vector(298, 874, 248.03), yaw = 271 },
                { pos = Vector(320, 1107, 248.03), yaw = 86 },
                { pos = Vector(322, 1234, 248.03), yaw = 86 },
                { pos = Vector(424, 1000, 248.03), yaw = 271 },
                { pos = Vector(430, 874, 248.03), yaw = 271 },
                { pos = Vector(440, 1107, 248.03), yaw = 88 },
                { pos = Vector(442, 1234, 248.03), yaw = 88 }
            }
        }
    }
}
