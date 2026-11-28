-- Authored objective data for de_aztec, measured in game on 2026-11-29 (notes/39-css-map-objectives.md
-- section 12). Ordinary spawns stay auto-detected (03-mapdata.md d.3), so the first spawn of a match stays in
-- the team base. Per point: nav place, team-axis ratio r (0 = T spawn, 1 = CT spawn), cover = share of 16
-- directions blocked within 400 units (full: at standing eye height, low: only at crouch height) and exits =
-- independent routes out of the 350-unit neighbourhood (1 would be a dead end).
MAP.Name = "de_aztec"

MAP.Modes = {
    dom = {
        -- Paths AB 3985, BC 2159, AC 6145; mirror asymmetry 260 / 43 units (D 6530).
        flags = {
            -- A: Water, r 0.26, cover 0.44 (full 0.44, low 0.00), exits 3
            A = Vector(2000, 812.5, -517.93),
            -- B: BombsiteB, r 0.50, cover 0.63 (full 0.19, low 0.44), exits 3
            B = Vector(225, -1112.5, -228.61),
            -- C: SideHall, r 0.77, cover 0.75 (full 0.75, low 0.00), exits 2
            C = Vector(-1300, -1237.5, -223.97)
        }
    },
    hardpoint = {
        -- Rotation order as listed; bias 0.000, rotation legs 2746, 3242, 3285, 1639.
        zones = {
            -- 1: Water, r 0.50, cover 0.56 (full 0.50, low 0.06), exits 3
            { id = "Water", pos = Vector(-25, 550, -524.04), radius = 160, above = 96, below = 16 },
            -- 2: BombsiteB, r 0.50, cover 0.63 (full 0.19, low 0.44), exits 3
            { id = "BombsiteB", pos = Vector(225, -1112.5, -228.61), radius = 160, above = 96, below = 16 },
            -- 3: Bridge, r 0.68, cover 0.88 (full 0.88, low 0.00), exits 2
            { id = "Bridge", pos = Vector(-1387.5, 762.5, -191.97), radius = 160, above = 96, below = 16 },
            -- 4: Water, r 0.32, cover 0.50 (full 0.50, low 0.00), exits 2
            { id = "Water 4", pos = Vector(1500, 825, -519.33), radius = 160, above = 96, below = 16 }
        }
    },
    snd = {
        -- Real func_bomb_target sites, A/B labels from the nav places; spawns are the
        -- floor-snapped T (side 1, attackers) and CT (side 2) spawn entities.
        sites = {
            -- A: BombsiteA, r 0.78, cover 0.56 (full 0.56, low 0.00), exits 1
            { id = "A", pos = Vector(-1775, 1062.5, -222.84), radius = 225, above = 72, below = 16,
                approach = Vector(-1775, 1062.5, -222.84) },
            -- B: BombsiteB, r 0.59, cover 0.56 (full 0.56, low 0.00), exits 3
            { id = "B", pos = Vector(-300, -1462.5, -224.78), radius = 153, above = 72, below = 16,
                approach = Vector(-300, -1462.5, -224.78) }
        },
        bomb = Vector(2280, -104, -287.22),
        spawns = {
            [1] = {
                { pos = Vector(2280, -104, -287.22), yaw = 180 },
                { pos = Vector(2280, 60, -287.97), yaw = 180 },
                { pos = Vector(2316, 188, -290.3), yaw = 180 },
                { pos = Vector(2316, 352, -287.16), yaw = 180 },
                { pos = Vector(2352, -256, -290.68), yaw = 180 },
                { pos = Vector(2416, 400, -288.69), yaw = 180 },
                { pos = Vector(2424, -128, -293.88), yaw = 180 },
                { pos = Vector(2424, -16, -293.8), yaw = 180 },
                { pos = Vector(2424, 112, -292.27), yaw = 180 },
                { pos = Vector(2444, 264, -292.19), yaw = 180 },
                { pos = Vector(2552, 152, -285.26), yaw = 180 },
                { pos = Vector(2556, 428, -292.7), yaw = 180 },
                { pos = Vector(2560, -312, -282.93), yaw = 180 },
                { pos = Vector(2580, 296, -293.64), yaw = 180 },
                { pos = Vector(2612, 20, -291.39), yaw = 180 },
                { pos = Vector(2692, 144, -292.03), yaw = 180 },
                { pos = Vector(2700, 416, -292.02), yaw = 180 },
                { pos = Vector(2712, 276, -285.89), yaw = 180 },
                { pos = Vector(2736, -288, -287.87), yaw = 180 },
                { pos = Vector(2736, 36, -289.72), yaw = 180 }
            },
            [2] = {
                { pos = Vector(-3000, -208, -311.75), yaw = 0 },
                { pos = Vector(-2968, -440, -223.3), yaw = 0 },
                { pos = Vector(-2960, -576, -223.36), yaw = 0 },
                { pos = Vector(-2888, -24, -321.05), yaw = 0 },
                { pos = Vector(-2872, 248, -319.58), yaw = 0 },
                { pos = Vector(-2872, 408, -315.24), yaw = 0 },
                { pos = Vector(-2824, 120, -321.26), yaw = 0 },
                { pos = Vector(-2800, 552, -318.81), yaw = 0 },
                { pos = Vector(-2792, -520, -224.86), yaw = 0 },
                { pos = Vector(-2760, -144, -319.09), yaw = 0 },
                { pos = Vector(-2752, 424, -319.64), yaw = 0 },
                { pos = Vector(-2696, -8, -319.88), yaw = 0 },
                { pos = Vector(-2696, 120, -316.62), yaw = 0 },
                { pos = Vector(-2688, -440, -223.4), yaw = 0 },
                { pos = Vector(-2664, 264, -311.87), yaw = 0 },
                { pos = Vector(-2648, -616, -228.17), yaw = 0 },
                { pos = Vector(-2616, 376, -316.91), yaw = 180 },
                { pos = Vector(-2568, 96, -320.2), yaw = 182 },
                { pos = Vector(-2552, -96, -322.25), yaw = 183 },
                { pos = Vector(-2544, -248, -319.97), yaw = 174 }
            }
        }
    }
}
