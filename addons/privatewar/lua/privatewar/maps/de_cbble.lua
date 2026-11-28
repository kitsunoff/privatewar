-- Authored objective data for de_cbble, measured in game on 2026-11-29 (notes/39-css-map-objectives.md
-- section 12). Ordinary spawns stay auto-detected (03-mapdata.md d.3), so the first spawn of a match stays in
-- the team base. Per point: nav place, team-axis ratio r (0 = T spawn, 1 = CT spawn), cover = share of 16
-- directions blocked within 400 units (full: at standing eye height, low: only at crouch height) and exits =
-- independent routes out of the 350-unit neighbourhood (1 would be a dead end).
MAP.Name = "de_cbble"

MAP.Modes = {
    dom = {
        -- Paths AB 2009, BC 5174, AC 2834; mirror asymmetry 7 / 60 units (D 6498).
        flags = {
            -- A: Inside, r 0.36, cover 0.75 (full 0.75, low 0.00), exits 3
            A = Vector(-825, 875, 32.03),
            -- B: Courtyard, r 0.50, cover 0.38 (full 0.38, low 0.00), exits 4
            B = Vector(-2187.5, 1637.5, 0.03),
            -- C: BombsiteB, r 0.64, cover 0.38 (full 0.31, low 0.06), exits 4
            C = Vector(100, -762.5, -125.99)
        }
    },
    hardpoint = {
        -- Rotation order as listed; bias 0.060, rotation legs 6129, 6227, 5183, 3162.
        zones = {
            -- 1: Courtyard, r 0.50, cover 0.38 (full 0.38, low 0.00), exits 4
            { id = "Courtyard", pos = Vector(-2187.5, 1637.5, 0.03), radius = 160, above = 96, below = 16 },
            -- 2: BombsiteB, r 0.62, cover 0.63 (full 0.63, low 0.00), exits 11
            { id = "BombsiteB", pos = Vector(850, -1362.5, -121.89), radius = 160, above = 96, below = 16 },
            -- 3: SideHall, r 0.67, cover 0.75 (full 0.75, low 0.00), exits 3
            { id = "SideHall", pos = Vector(-2950, 375, 0.03), radius = 160, above = 96, below = 16 },
            -- 4: Inside, r 0.44, cover 0.88 (full 0.88, low 0.00), exits 3
            { id = "Inside", pos = Vector(-743.45, 55.2, 0.03), radius = 160, above = 96, below = 16 }
        }
    },
    snd = {
        -- Real func_bomb_target sites, A/B labels from the nav places; spawns are the
        -- floor-snapped T (side 1, attackers) and CT (side 2) spawn entities.
        sites = {
            -- A: BombsiteA, r 0.89, cover 0.56 (full 0.56, low 0.00), exits 2
            { id = "A", pos = Vector(-2860.54, -1763.73, 176.03), radius = 273, above = 72, below = 16,
                approach = Vector(-2860.54, -1763.73, 176.03) },
            -- B: BombsiteB, r 0.62, cover 0.56 (full 0.56, low 0.00), exits 3
            { id = "B", pos = Vector(1000, -1012.5, -127.7), radius = 273, above = 72, below = 16,
                approach = Vector(1000, -1012.5, -127.7) }
        },
        bomb = Vector(-352, 2704, 1.75),
        spawns = {
            [1] = {
                { pos = Vector(-352, 2704, 1.75), yaw = 260 },
                { pos = Vector(-265, 2820, 17.87), yaw = 260 },
                { pos = Vector(-176, 2704, 9), yaw = 260 },
                { pos = Vector(-40, 2408, -255.97), yaw = 180 },
                { pos = Vector(-25, 2739, 20.42), yaw = 260 },
                { pos = Vector(0, 2208, -255.97), yaw = 180 },
                { pos = Vector(0, 2320, -255.97), yaw = 180 },
                { pos = Vector(48, 2640, 3.72), yaw = 260 },
                { pos = Vector(80, 2432, -255.97), yaw = 180 },
                { pos = Vector(112, 2304, -255.97), yaw = 180 },
                { pos = Vector(144, 2176, -255.97), yaw = 180 },
                { pos = Vector(186, 2695, 9.03), yaw = 260 },
                { pos = Vector(224, 2400, -255.97), yaw = 180 },
                { pos = Vector(227, 2245, -255.97), yaw = 180 },
                { pos = Vector(304, 2320, -255.97), yaw = 180 },
                { pos = Vector(352, 2688, 8.03), yaw = 260 },
                { pos = Vector(368, 2176, -255.97), yaw = 180 },
                { pos = Vector(416, 2448, -255.97), yaw = 180 },
                { pos = Vector(432, 2264, -255.97), yaw = 180 }
            },
            [2] = {
                { pos = Vector(-2808, -1424, 48.03), yaw = 90 },
                { pos = Vector(-2760, -1536, 48.03), yaw = 90 },
                { pos = Vector(-2728, -1168, 6.25), yaw = 90 },
                { pos = Vector(-2672, -1400, 48.03), yaw = 90 },
                { pos = Vector(-2576, -1216, 0.03), yaw = 90 },
                { pos = Vector(-2432, -1808, 0.03), yaw = 90 },
                { pos = Vector(-2416, -1376, 0.03), yaw = 90 },
                { pos = Vector(-2408, -1160, 0.03), yaw = 90 },
                { pos = Vector(-2399, -1932, 0.03), yaw = 90 },
                { pos = Vector(-2368, -1592, 0.03), yaw = 90 },
                { pos = Vector(-2312, -1712, 0.03), yaw = 90 },
                { pos = Vector(-2272, -1440, 0.03), yaw = 90 },
                { pos = Vector(-2264, -1920, 0.03), yaw = 90 },
                { pos = Vector(-2264, -1232, 0.03), yaw = 90 },
                { pos = Vector(-2246, -1617, 0.03), yaw = 90 },
                { pos = Vector(-2239, -1829, 0.03), yaw = 90 },
                { pos = Vector(-2160, -1528, 0.03), yaw = 90 },
                { pos = Vector(-2148, -1893, 0.03), yaw = 90 },
                { pos = Vector(-2136, -1784, 0.03), yaw = 90 },
                { pos = Vector(-2136, -1664, 0.03), yaw = 90 }
            }
        }
    }
}
