-- Authored objective data for cs_italy, measured in game on 2026-11-29 (notes/39-css-map-objectives.md
-- section 12). Ordinary spawns stay auto-detected (03-mapdata.md d.3), so the first spawn of a match stays in
-- the team base. Per point: nav place, team-axis ratio r (0 = T spawn, 1 = CT spawn), cover = share of 16
-- directions blocked within 400 units (full: at standing eye height, low: only at crouch height) and exits =
-- independent routes out of the 350-unit neighbourhood (1 would be a dead end).
MAP.Name = "cs_italy"

MAP.Modes = {
    dom = {
        -- Paths AB 1755, BC 4171, AC 2451; mirror asymmetry 122 / 77 units (D 4497).
        flags = {
            -- A: Middle, r 0.38, cover 0.94 (full 0.94, low 0.00), exits 2
            A = Vector(150, 662.5, -155.7),
            -- B: Market, r 0.50, cover 0.88 (full 0.50, low 0.38), exits 2
            B = Vector(712.5, -450, -159.97),
            -- C: FarSide, r 0.61, cover 0.81 (full 0.81, low 0.00), exits 3
            C = Vector(-1237.5, 37.5, -159.61)
        }
    },
    hardpoint = {
        -- Rotation order as listed; bias -0.054, rotation legs 4731, 3159, 2401, 2160.
        zones = {
            -- 1: Market, r 0.50, cover 0.88 (full 0.50, low 0.38), exits 2
            { id = "Market", pos = Vector(712.5, -450, -159.97), radius = 160, above = 96, below = 16 },
            -- 2: WineCellar, r 0.33, cover 0.94 (full 0.88, low 0.06), exits 2
            { id = "WineCellar", pos = Vector(-1325, 1875, -151.97), radius = 160, above = 96, below = 16 },
            -- 3: FarSide, r 0.62, cover 0.81 (full 0.81, low 0.00), exits 2
            { id = "FarSide", pos = Vector(-1162.5, -37.5, -155.6), radius = 160, above = 96, below = 16 },
            -- 4: Middle, r 0.33, cover 0.63 (full 0.63, low 0.00), exits 2
            { id = "Middle", pos = Vector(-12.5, 862.5, -156.1), radius = 160, above = 96, below = 16 }
        }
    },
    snd = {
        -- Beta, needs human check: generated sites (generic), attackers are the CT
        -- spawns (side 1), defenders the T spawns (side 2).
        sites = {
            -- A: WineCellar, r 0.37, cover 0.88 (full 0.88, low 0.00), exits 2
            { id = "A", pos = Vector(-1225, 1525, -127.76), radius = 160, above = 96, below = 16,
                approach = Vector(-1225, 1525, -127.76) },
            -- B: LongHall, r 0.21, cover 1.00 (full 0.94, low 0.06), exits 2
            { id = "B", pos = Vector(912.5, 1062.5, -97.56), radius = 160, above = 96, below = 16,
                approach = Vector(912.5, 1062.5, -97.56) }
        },
        bomb = Vector(-1056, -1976, -151.97),
        spawns = {
            [1] = {
                { pos = Vector(-1056, -1976, -151.97), yaw = 55 },
                { pos = Vector(-1056, -1874, -151.97), yaw = 52 },
                { pos = Vector(-1054, -1782, -151.97), yaw = 55 },
                { pos = Vector(-1054, -1662, -151.97), yaw = 52 },
                { pos = Vector(-808, -1696, -239.97), yaw = 89 },
                { pos = Vector(-794, -1612, -239.97), yaw = 89 },
                { pos = Vector(-778, -1774, -239.97), yaw = 89 },
                { pos = Vector(-768, -1856, -239.97), yaw = 89 },
                { pos = Vector(-712, -1968, -239.97), yaw = 90 },
                { pos = Vector(-694, -1598, -239.97), yaw = 89 },
                { pos = Vector(-684, -1892, -239.97), yaw = 89 },
                { pos = Vector(-664, -1704, -239.97), yaw = 89 },
                { pos = Vector(-608, -1920, -239.97), yaw = 89 },
                { pos = Vector(-604, -1656, -239.97), yaw = 89 },
                { pos = Vector(-596, -1566, -239.97), yaw = 89 },
                { pos = Vector(-584, -1800, -239.97), yaw = 89 },
                { pos = Vector(-532, -1890, -239.97), yaw = 89 },
                { pos = Vector(-520, -1680, -239.97), yaw = 89 },
                { pos = Vector(-504, -1984, -231.97), yaw = 89 },
                { pos = Vector(-494, -1790, -239.97), yaw = 89 }
            },
            [2] = {
                { pos = Vector(104, 1976, 0.03), yaw = 234 },
                { pos = Vector(128, 2208, 0.03), yaw = 234 },
                { pos = Vector(160, 2304, 0.03), yaw = 234 },
                { pos = Vector(172, 2124, 0.03), yaw = 234 },
                { pos = Vector(224, 2032, 0.03), yaw = 234 },
                { pos = Vector(272, 2168, 0.03), yaw = 234 },
                { pos = Vector(290, 2376, 0.03), yaw = 234 },
                { pos = Vector(290, 2494, 0.03), yaw = 234 },
                { pos = Vector(294, 2278, 0.03), yaw = 234 },
                { pos = Vector(322, 2110, 0.03), yaw = 234 },
                { pos = Vector(384, 2432, 0.03), yaw = 234 },
                { pos = Vector(392, 1968, 0.03), yaw = 183 },
                { pos = Vector(416, 2080, 0.03), yaw = 234 },
                { pos = Vector(492, 2010, 0.03), yaw = 234 },
                { pos = Vector(590, 2060, 0.03), yaw = 234 },
                { pos = Vector(640, 1992, 0.03), yaw = 296 },
                { pos = Vector(746, 2026, 0.03), yaw = 296 },
                { pos = Vector(804, 1952, 0.03), yaw = 296 },
                { pos = Vector(944, 1958, 128.03), yaw = 180 },
                { pos = Vector(944, 2040, 128.03), yaw = 180 }
            }
        }
    }
}
