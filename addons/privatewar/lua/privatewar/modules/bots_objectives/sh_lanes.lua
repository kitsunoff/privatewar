-- Via-point lanes (changes/planned/snd-bot-behaviour.md step 3d; maintainer decision 4, 2026-11-28): an attacker that
-- approaches a plant site may first walk to one of up to three lateral via points between its position and the site
-- and then to the site, so the carrier does not take the same corridor every round. Pure over plain data:
--   ViaCandidates: points beside the midpoint of start -> goal (left, middle, right by default), projected on the
--     navmesh by an injected function; a candidate that is off the navmesh, snapped too far, or makes the trip longer
--     than maxDetour x the direct distance is dropped. Nothing for a short trip.
--   PickVia: one candidate or the direct path, by the route seed of the round and the bot id (deterministic).
--   LaneStep: the via point while its leg is running; done once the bot is near it, the leg ended, or the time ran out.

local lib = PW.BotObjectives --[[@as PW.BotObjectivesLib]]

lib.LaneConfig = { minDistance = 800, offsets = { -0.35, 0, 0.35 }, maxDetour = 1.6, snap = 256, reach = 128,
    timeout = 40 }

local ended = { arrived = true, failed = true, unreachable = true }

function lib.ViaCandidates(start, goal, project, opts)
    local o = opts or lib.LaneConfig
    local cfg = lib.LaneConfig
    local dx, dy = goal.x - start.x, goal.y - start.y
    local length = math.sqrt(dx * dx + dy * dy)
    ---@type Vector[]
    local out = {}
    if length < (o.minDistance or cfg.minDistance) then return out end
    local mid = (start + goal) * 0.5
    local side = Vector(-dy / length, dx / length, 0)
    local snap, limit = o.snap or cfg.snap, (o.maxDetour or cfg.maxDetour) * length
    for _, k in ipairs(o.offsets or cfg.offsets or {}) do
        local raw = mid + side * (k * length)
        local point = project(raw)
        if point ~= nil and point:Distance2D(raw) <= snap
            and start:Distance2D(point) + point:Distance2D(goal) <= limit then
            out[#out + 1] = point
        end
    end
    return out
end

function lib.PickVia(candidates, seed, botId)
    if #candidates == 0 then return nil end
    local pick = math.floor(PW.BotNav.Hash01(seed, botId) * (#candidates + 1))
    if pick < 1 then return nil end
    return candidates[math.min(pick, #candidates)]
end

function lib.LaneStep(lane, pos, status, now)
    local via = lane.via
    if via == nil then return nil end
    if pos:Distance2D(via) <= (lane.reach or lib.LaneConfig.reach) or (status ~= nil and ended[status])
        or now >= lane.deadline then
        lane.via = nil
        return nil
    end
    return via
end
