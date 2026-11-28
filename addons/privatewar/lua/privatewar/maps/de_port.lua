-- Authored objective data for de_port, measured in game on 2026-11-29 (notes/39-css-map-objectives.md
-- section 12). Ordinary spawns stay auto-detected (03-mapdata.md d.3), so the first spawn of a match stays in
-- the team base. Per point: nav place, team-axis ratio r (0 = T spawn, 1 = CT spawn), cover = share of 16
-- directions blocked within 400 units (full: at standing eye height, low: only at crouch height) and exits =
-- independent routes out of the 350-unit neighbourhood (1 would be a dead end).
MAP.Name = "de_port"

MAP.Modes = {
    dom = {
        -- Paths AB 2536, BC 5475, AC 1910; mirror asymmetry 25 / 23 units (D 5193).
        flags = {
            -- A: Alley, r 0.36, cover 0.88 (full 0.75, low 0.13), exits 3
            A = Vector(1200, -1012.5, 560.03),
            -- B: Middle, r 0.52, cover 0.56 (full 0.50, low 0.06), exits 5
            B = Vector(-312.5, -187.5, 512.03),
            -- C: BombsiteA, r 0.65, cover 0.63 (full 0.56, low 0.06), exits 5
            C = Vector(2275, -87.5, 512.03)
        }
    },
    hardpoint = {
        -- Rotation order as listed; bias 0.049, rotation legs 5489, 5721, 5790, 2484.
        zones = {
            -- 1: Middle, r 0.51, cover 0.56 (full 0.50, low 0.06), exits 5
            { id = "Middle", pos = Vector(-325, -237.5, 512.03), radius = 160, above = 96, below = 16 },
            -- 2: BombsiteA, r 0.67, cover 0.63 (full 0.63, low 0.00), exits 5
            { id = "BombsiteA", pos = Vector(2662.5, 0, 512.03), radius = 160, above = 96, below = 16 },
            -- 3: House, r 0.66, cover 0.31 (full 0.25, low 0.06), exits 4
            { id = "House", pos = Vector(-1675, 1487.5, 512.03), radius = 160, above = 96, below = 16 },
            -- 4: Alley, r 0.36, cover 0.88 (full 0.75, low 0.13), exits 3
            { id = "Alley", pos = Vector(1200, -1012.5, 560.03), radius = 160, above = 96, below = 16 }
        }
    },
    snd = {
        -- Real func_bomb_target sites, A/B labels from the nav places; spawns are the
        -- floor-snapped T (side 1, attackers) and CT (side 2) spawn entities.
        sites = {
            -- A: BombsiteA, r 0.63, cover 0.25 (full 0.25, low 0.00), exits 4
            { id = "A", pos = Vector(875, 125, 666.02), radius = 320, above = 102.98, below = 16,
                approach = Vector(875, 125, 666.02) },
            -- B: BombsiteB, r 0.50, cover 0.06 (full 0.00, low 0.06), exits 4
            { id = "B", pos = Vector(-2950, 200, 640.03), radius = 225, above = 128.97, below = 16,
                approach = Vector(-2950, 200, 640.03) }
        },
        bomb = Vector(480, -2752, 796.15),
        spawns = {
            [1] = {
                { pos = Vector(480, -2752, 796.15), yaw = 180 },
                { pos = Vector(480, -2624, 787.51), yaw = 180 },
                { pos = Vector(480, -2496, 777.03), yaw = 180 },
                { pos = Vector(480, -2368, 769.95), yaw = 180 },
                { pos = Vector(480, -2240, 768.13), yaw = 180 },
                { pos = Vector(608, -2752, 792.48), yaw = 180 },
                { pos = Vector(608, -2624, 784.86), yaw = 180 },
                { pos = Vector(608, -2496, 775.36), yaw = 180 },
                { pos = Vector(608, -2368, 769.16), yaw = 180 },
                { pos = Vector(608, -2208, 768.22), yaw = 180 },
                { pos = Vector(736, -2752, 782.93), yaw = 180 },
                { pos = Vector(736, -2624, 779.05), yaw = 180 },
                { pos = Vector(736, -2496, 773.34), yaw = 180 },
                { pos = Vector(736, -2368, 769.16), yaw = 180 },
                { pos = Vector(736, -2208, 768.22), yaw = 180 },
                { pos = Vector(864, -2624, 770.99), yaw = 180 },
                { pos = Vector(864, -2496, 770.43), yaw = 180 },
                { pos = Vector(864, -2368, 768.03), yaw = 180 },
                { pos = Vector(864, -2208, 768.22), yaw = 180 },
                { pos = Vector(992, -2208, 768.08), yaw = 180 }
            },
            [2] = {
                { pos = Vector(656, 1568, 512.03), yaw = 270 },
                { pos = Vector(720, 1568, 512.03), yaw = 270 },
                { pos = Vector(720, 1696, 512.03), yaw = 270 },
                { pos = Vector(720, 1824, 512.03), yaw = 270 },
                { pos = Vector(816, 1568, 512.03), yaw = 270 },
                { pos = Vector(816, 1696, 512.03), yaw = 270 },
                { pos = Vector(816, 1824, 512.03), yaw = 270 },
                { pos = Vector(912, 1568, 512.03), yaw = 270 },
                { pos = Vector(912, 1696, 512.03), yaw = 270 },
                { pos = Vector(912, 1824, 512.03), yaw = 270 },
                { pos = Vector(1008, 1568, 512.03), yaw = 270 },
                { pos = Vector(1008, 1696, 512.03), yaw = 270 },
                { pos = Vector(1008, 1824, 512.03), yaw = 270 },
                { pos = Vector(1104, 1568, 512.03), yaw = 270 },
                { pos = Vector(1104, 1696, 512.03), yaw = 270 },
                { pos = Vector(1104, 1824, 512.03), yaw = 270 },
                { pos = Vector(1200, 1568, 512.03), yaw = 270 },
                { pos = Vector(1200, 1696, 512.03), yaw = 270 },
                { pos = Vector(1200, 1824, 512.03), yaw = 270 },
                { pos = Vector(1264, 1568, 512.03), yaw = 270 }
            }
        }
    }
}
