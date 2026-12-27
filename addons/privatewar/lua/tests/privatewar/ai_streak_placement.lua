local function ai()
    return assert(assert(PW.Streaks)._AI)
end

return {
    groupName = "PW AI streak placement",
    cases = {
        {
            name = "Sentry: solid level world floor required, never sky, steep or start-solid",
            func = function()
                local trace = { Hit = true, HitWorld = true, HitNormal = Vector(0, 0, 1) } --[[@as TraceResult]]
                expect(ai().Ground(trace)).to.beTrue()
                trace.HitSky = true
                expect(ai().Ground(trace)).to.beFalse()
                trace.HitSky, trace.StartSolid = false, true
                expect(ai().Ground(trace)).to.beFalse()
                trace.StartSolid, trace.HitWorld = false, false
                expect(ai().Ground(trace)).to.beFalse()
                trace.HitWorld, trace.HitNormal = true, Vector(0, 1, 0)
                expect(ai().Ground(trace)).to.beFalse()
            end
        },
        {
            name = "Attack Helicopter: choose a clear edge corridor or reject, never appear on station",
            func = function()
                local station = Vector(300, 100, 700)
                local attempts = 0
                local function edge(start, direction)
                    attempts = attempts + 1
                    if direction.x > 0.99 then return start + direction * 2500 end
                    return start + direction * 200
                end
                local begin = assert(ai().Edge(station, edge))
                expect(begin:Distance(station) > 2000).to.beTrue()
                expect(attempts <= 8).to.beTrue()
                expect(ai().Edge(station, function() return nil end) == nil).to.beTrue()
                expect(ai().Edge(station, function() return station end) == nil).to.beTrue()
                -- Elapsed time is not proof of arrival; use the native NPC's actual position.
                expect(ai().Arrived(begin, station)).to.beFalse()
                expect(ai().Arrived((begin + station) / 2, station)).to.beFalse()
                expect(ai().Arrived(station, station)).to.beTrue()
            end
        }
    }
}
