local function ai()
    return assert(assert(PW.Streaks)._AI)
end

-- Box with a real floor and either sky or solid sides and roof. Expand each plane by the traced hull.
---@param top number
---@param sky boolean
---@param width number
---@param stub any
---@param length? number
---@param walls? boolean
---@param aim? number
---@param body? {kind: 'owner'|'other', probe: 'sky'|'sight'}
local function box(top, sky, width, stub, length, walls, aim, body)
    local limit, openSides = length or 2500, sky and not walls
    local calls = 0
    local owner = { EyePos = function() return Vector(aim or 0, 0, 64) end,
        GetAimVector = function() return Vector(0, 0, -1) end, Team = function() return 1 end } --[[@as Player]]
    local other = {} --[[@as Entity]]
    local blocker = body ~= nil and (body.kind == "owner" and owner or other) or nil
    ---@param data {start: Vector, endpos: Vector, mins?: Vector, maxs?: Vector, filter?: Entity}
    local function trace(data)
        calls = calls + 1
        local start, delta = data.start, data.endpos - data.start
        -- Sample a horizontal cross-section through the feet of a player standing on the aim point.
        if body ~= nil and data.mins == nil and data.filter ~= blocker
            and ((body.probe == "sky" and start.z == 4 and delta.z > 0)
                or (body.probe == "sight" and data.endpos.z == 4 and delta.z < 0)) then
            local fraction = (12 - start.z) / delta.z
            local point = start + delta * fraction
            if fraction > 0 and fraction < 1 and math.abs(point.x - (aim or 0)) < 16 and math.abs(point.y) < 16 then
                return { Hit = true, Entity = blocker, HitPos = point }
            end
        end
        local mins, maxs = data.mins or vector_origin, data.maxs or vector_origin
        local fraction, solid, outside = 1, false, false
        ---@param gap number
        ---@param travel number
        ---@param open boolean
        local function plane(gap, travel, open)
            if gap < 0 then solid = true end
            if travel > 0 and gap < travel * fraction then fraction, outside = gap / travel, open end
        end
        plane(start.z + mins.z, -delta.z, false)
        plane(top - start.z - maxs.z, delta.z, sky)
        plane(limit - start.x - maxs.x, delta.x, openSides)
        plane(limit + start.x + mins.x, -delta.x, openSides)
        plane(width - start.y - maxs.y, delta.y, openSides)
        plane(width + start.y + mins.y, -delta.y, openSides)
        return { Hit = fraction < 1, HitWorld = fraction < 1, HitSky = outside, StartSolid = solid,
            AllSolid = solid, HitNormal = Vector(0, 0, 1), HitPos = start + delta * fraction, Fraction = fraction }
    end
    stub(util, "TraceLine").with(trace)
    stub(util, "TraceHull").with(trace)
    stub(util, "IsInWorld").with(function(p) return p.z > 0 and p.z < top end)
    local plan = ai().Flight(owner)
    assert(calls <= 200, "flight probe exceeded trace budget")
    return plan
end

return {
    groupName = "PW AI streak placement",
    cases = {
        {
            name = "Attack Helicopter: an open roof does not turn a wall into a sky edge",
            func = function() expect(box(1200, true, 2500, stub, 2500, true) == nil).to.beTrue() end
        },
        {
            name = "Attack Helicopter: the caller's body above the aim point is not a ceiling",
            func = function()
                local plan = box(1600, true, 2500, stub, nil, nil, nil, { kind = "owner", probe = "sky" })
                expect(plan ~= nil).to.beTrue()
            end
        },
        {
            name = "Attack Helicopter: another body still obstructs the aim point's sky ray",
            func = function()
                local plan = box(1600, true, 2500, stub, nil, nil, nil, { kind = "other", probe = "sky" })
                expect(plan == nil).to.beTrue()
            end
        },
        {
            name = "Attack Helicopter: the caller does not hide the aim point from a compact station",
            func = function()
                local plan = box(640, true, 420, stub, 860, false, 670, { kind = "owner", probe = "sight" })
                expect(plan ~= nil).to.beTrue()
                expect(assert(plan).speed).to.equal(112)
            end
        },
        {
            name = "Attack Helicopter: a foreign obstruction still hides the aim point from a compact station",
            func = function()
                local plan = box(640, true, 420, stub, 860, false, 670, { kind = "other", probe = "sight" })
                expect(plan == nil).to.beTrue()
            end
        },
        {
            name = "Attack Helicopter: move in from a tight edge, leaving room to brake before the aim-side wall",
            func = function()
                local plan = assert(box(640, true, 420, stub, 860, false, 670))
                expect(plan.station.x < 480 and plan.station.x > 200).to.beTrue()
                expect(plan.start:Distance(plan.station) >= 320).to.beTrue()
                expect(assert(plan.speed) < 200).to.beTrue()
                expect(ai().Arrived(plan.start, plan.station)).to.beFalse()
                expect(ai().Arrived(plan.station + Vector(160, 0, 0), plan.station, plan.speed)).to.beFalse()
                expect(ai().Arrived(plan.station, plan.station, plan.speed)).to.beTrue()
            end
        },
        {
            name = "Attack Helicopter: back up from rotor contact to preserve the full braking distance",
            func = function()
                local plan = assert(box(640, true, 420, stub, 860, false, 500))
                expect(plan.station.x < 500 and plan.station.x + 80 + 310 < 860).to.beTrue()
                expect(plan.start:Distance(plan.station) >= 320).to.beTrue()
            end
        },
        {
            name = "Attack Helicopter: a new obstacle in the actual velocity path blocks flight",
            func = function()
                local start = Vector(100, 200, 300)
                local velocity = Vector(0, 500, 0)
                stub(util, "TraceHull").with(function(data)
                    return { Hit = data.endpos.y > 300 and data.start == start }
                end)
                expect(ai().Ahead(NULL --[[@as NPC]], start, velocity)).to.beFalse()
            end
        },
        {
            name = "Attack Helicopter: descend below low sky without losing the approach",
            func = function()
                local plan = box(640, true, 2500, stub)
                expect(plan ~= nil).to.beTrue()
                assert(plan)
                expect(plan.station.z < 640 and plan.start:Distance(plan.station) > 1200).to.beTrue()
                expect(plan.speed).to.equal(500)
            end
        },
        {
            name = "Attack Helicopter: a straight corridor alone cannot fit a fast banking turn",
            func = function()
                local plan = assert(box(1600, true, 620, stub))
                expect(plan.speed).to.equal(500)
            end
        },
        {
            name = "Attack Helicopter: use fast cruise with clearance for the whole banking rotor",
            func = function()
                local plan = assert(box(1600, true, 2500, stub))
                expect(plan.speed).to.equal(950)
            end
        },
        {
            name = "Attack Helicopter: a sealed hangar is not an outdoor approach",
            func = function()
                expect(box(1200, false, 2500, stub) == nil).to.beTrue()
            end
        },
        {
            name = "Attack Helicopter: reject a slot narrower than the rotor",
            func = function()
                expect(box(640, true, 180, stub) == nil).to.beTrue()
            end
        },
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
            name = "Sentry: marker stays on the muzzle-to-center ray and never crosses a nearby muzzle",
            func = function()
                local origin = Vector(35, -120, 150)
                local toward = Vector(1, -1, -1):GetNormalized()
                for _, distance in ipairs({ 0, 10, 40, 64, 300, 1150 }) do
                    local center = origin + toward * distance
                    local marker = ai().AimPoint(origin, center)
                    expect(marker:Distance(origin + toward * math.max(distance / 2, distance - 40)) < 0.01).to.beTrue()
                end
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
