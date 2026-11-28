-- Authored objective data for cs_militia, measured in game on 2026-11-29 (notes/39-css-map-objectives.md
-- section 12). Ordinary spawns stay auto-detected (03-mapdata.md d.3), so the first spawn of a match stays in
-- the team base. Per point: nav place, team-axis ratio r (0 = T spawn, 1 = CT spawn), cover = share of 16
-- directions blocked within 400 units (full: at standing eye height, low: only at crouch height) and exits =
-- independent routes out of the 350-unit neighbourhood (1 would be a dead end).
-- Hardpoint is not written: the best rotation leans to the T side (bias -0.12, only 3 zones).
-- S&D is not written: no second site with fair CT travel exists (notes/39 section 7.3).
MAP.Name = "cs_militia"

MAP.Modes = {
    dom = {
        -- Paths AB 3408, BC 3727, AC 4468; mirror asymmetry 9 / 142 units (D 5066).
        flags = {
            -- A: Kitchen, r 0.25, cover 0.75 (full 0.69, low 0.06), exits 4
            A = Vector(37.5, 812.5, -151.97),
            -- B: FrontYard, r 0.54, cover 0.69 (full 0.38, low 0.31), exits 2
            B = Vector(2012.5, -1200, -170.32),
            -- C: Water, r 0.75, cover 0.81 (full 0.75, low 0.06), exits 2
            C = Vector(-62.5, -1337.5, -387.02)
        }
    }
}
