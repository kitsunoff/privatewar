-- Authored objective data for de_nuke, measured in game on 2026-11-29 (notes/39-css-map-objectives.md
-- section 12). Ordinary spawns stay auto-detected (03-mapdata.md d.3), so the first spawn of a match stays in
-- the team base. Per point: nav place, team-axis ratio r (0 = T spawn, 1 = CT spawn), cover = share of 16
-- directions blocked within 400 units (full: at standing eye height, low: only at crouch height) and exits =
-- independent routes out of the 350-unit neighbourhood (1 would be a dead end).
MAP.Name = "de_nuke"

MAP.Modes = {
    dom = {
        -- Paths AB 2437, BC 3249, AC 2092; mirror asymmetry 19 / 16 units (D 7451).
        flags = {
            -- A: Inside, r 0.39, cover 0.88 (full 0.88, low 0.00), exits 5
            A = Vector(12.5, -787.5, -415.97),
            -- B: SideYard, r 0.51, cover 0.81 (full 0.81, low 0.00), exits 3
            B = Vector(662.5, -2137.5, -415.97),
            -- C: SideHall, r 0.61, cover 0.63 (full 0.63, low 0.00), exits 3
            C = Vector(875, -50, -415.97)
        }
    },
    hardpoint = {
        -- Rotation order as listed; bias 0.015, rotation legs 3991, 3684, 5155, 2808.
        zones = {
            -- 1: SideYard, r 0.51, cover 0.81 (full 0.81, low 0.00), exits 3
            { id = "SideYard", pos = Vector(662.5, -2137.5, -415.97), radius = 160, above = 96, below = 16 },
            -- 2: Ramp, r 0.57, cover 0.69 (full 0.63, low 0.06), exits 3
            { id = "Ramp", pos = Vector(612.5, 762.5, -479.97), radius = 160, above = 96, below = 16 },
            -- 3: Underground, r 0.66, cover 0.88 (full 0.88, low 0.00), exits 2
            { id = "Underground", pos = Vector(2237.5, -1750, -415.97), radius = 160, above = 96, below = 16 },
            -- 4: Roof, r 0.32, cover 0.25 (full 0.25, low 0.00), exits 6
            { id = "Roof", pos = Vector(-137.5, -687.5, -171.97), radius = 160, above = 96, below = 16 }
        }
    },
    snd = {
        -- Real func_bomb_target sites, A/B labels from the targetnames; spawns are the
        -- floor-snapped T (side 1, attackers) and CT (side 2) spawn entities.
        sites = {
            -- A: BombsiteA, r 0.47, cover 0.44 (full 0.44, low 0.00), exits 3
            { id = "A", pos = Vector(656.09, -791.7, -366.97), radius = 169, above = 72, below = 16,
                approach = Vector(656.09, -791.7, -366.97) },
            -- B: BombsiteB, r 0.48, cover 0.44 (full 0.44, low 0.00), exits 9
            { id = "B", pos = Vector(662.5, -975, -767.97), radius = 145, above = 95.97, below = 16,
                approach = Vector(662.5, -975, -767.97) }
        },
        bomb = Vector(-2944, -1112, -414.51),
        spawns = {
            [1] = {
                { pos = Vector(-2944, -1112, -414.51), yaw = 355 },
                { pos = Vector(-2936, -1008, -416.4), yaw = 317 },
                { pos = Vector(-2920, -1232, -415.97), yaw = 28 },
                { pos = Vector(-2840, -1168, -415.97), yaw = 2 },
                { pos = Vector(-2840, -1040, -417.06), yaw = 340 },
                { pos = Vector(-2736, -1224, -415.97), yaw = 0 },
                { pos = Vector(-2736, -1128, -416.98), yaw = 0 },
                { pos = Vector(-2728, -1016, -417.32), yaw = 0 },
                { pos = Vector(-2616, -976, -419.2), yaw = 0 },
                { pos = Vector(-2608, -1200, -415.97), yaw = 33 },
                { pos = Vector(-2608, -1088, -419.37), yaw = 32 },
                { pos = Vector(-2480, -1184, -415.97), yaw = 0 },
                { pos = Vector(-2480, -1088, -422.03), yaw = 0 },
                { pos = Vector(-2480, -992, -415.27), yaw = 0 },
                { pos = Vector(-2360, -1120, -420.12), yaw = 355 },
                { pos = Vector(-2360, -1032, -418.28), yaw = 355 },
                { pos = Vector(-2360, -952, -412.68), yaw = 355 },
                { pos = Vector(-2232, -1112, -419.41), yaw = 0 },
                { pos = Vector(-2232, -1040, -417.27), yaw = 0 },
                { pos = Vector(-2232, -952, -414.39), yaw = 0 }
            },
            [2] = {
                { pos = Vector(3088, -616, -351.97), yaw = 180 },
                { pos = Vector(3088, -536, -351.97), yaw = 180 },
                { pos = Vector(3088, -376, -351.97), yaw = 180 },
                { pos = Vector(3120, -456, -351.97), yaw = 180 },
                { pos = Vector(3168, -376, -351.97), yaw = 180 },
                { pos = Vector(3184, -616, -351.97), yaw = 180 },
                { pos = Vector(3184, -536, -351.97), yaw = 180 },
                { pos = Vector(3200, -456, -351.97), yaw = 180 },
                { pos = Vector(3248, -376, -351.97), yaw = 180 },
                { pos = Vector(3280, -616, -351.97), yaw = 180 },
                { pos = Vector(3280, -536, -351.97), yaw = 180 },
                { pos = Vector(3280, -456, -351.97), yaw = 180 },
                { pos = Vector(3336, -376, -351.97), yaw = 180 },
                { pos = Vector(3368, -456, -351.97), yaw = 180 },
                { pos = Vector(3376, -616, -351.97), yaw = 180 },
                { pos = Vector(3376, -536, -351.97), yaw = 180 },
                { pos = Vector(3424, -376, -351.97), yaw = 180 },
                { pos = Vector(3456, -456, -351.97), yaw = 180 },
                { pos = Vector(3464, -616, -351.97), yaw = 180 },
                { pos = Vector(3464, -536, -351.97), yaw = 180 }
            }
        }
    }
}
