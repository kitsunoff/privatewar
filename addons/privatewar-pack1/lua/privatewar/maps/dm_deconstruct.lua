-- Three measured nav-area centers for objective mode evaluation; native spawns remain auto-detected.
-- Sampled floor separation and Hardpoint activation are not a substitute for objective match playtests.
MAP.Modes = {
    dom = {
        flags = {
            A = Vector(-225, -525, -383.96875),
            B = Vector(-275, -1412.5, 112.03125),
            C = Vector(-1237.5, 337.5, 280.03125)
        }
    },
    hardpoint = {
        zones = {
            { id = "A", pos = Vector(-225, -525, -383.96875), radius = 128, above = 48, below = 16 },
            { id = "B", pos = Vector(-275, -1412.5, 112.03125), radius = 128, above = 48, below = 16 },
            { id = "C", pos = Vector(-1237.5, 337.5, 280.03125), radius = 128, above = 48, below = 16 }
        }
    }
}
