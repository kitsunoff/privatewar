-- Bots tactics: the S&D bomb carrier stays on task (07-bots.md d.17, an amendment of d.13 approved by the maintainer
-- on 2026-11-28). Pure rules over plain data: who the carrier is (eligible for the round's plant objective in S&D)
-- and which cover is route-local for it. Consumers: search and third_party never rank for the carrier, CoverFor
-- (take_cover, the fight hand-over, reload_cover) drops a cover that is not route-local, take_cover caps the
-- carrier's run, reload_cover skips the flank back. The values are initial engineering values, tuned in game.

local lib = PW.BotTactics --[[@as PW.BotTacticsLib]]
local cfg = lib.Config

cfg.carrierCoverRadius = 350 -- units: the carrier's cover (and its peek) is at most this far from it
cfg.carrierCoverDetour = 300 -- units: extra straight-line way to the site through the cover point
cfg.carrierCoverTime = 5 -- s: one take_cover run of the carrier ends after this long
cfg.carrierCoverCycles = 1 -- hide and peek cycles of one carrier take_cover run

function lib.CarrierSite(isSnd, objectives, botId)
    if not isSnd or not isnumber(botId) or botId <= 0 then return nil end
    for _, obj in ipairs(objectives or {}) do
        local eligible = obj.eligible
        if obj.action == "plant" and eligible ~= nil and eligible[botId] == true then return obj.pos end
    end
    return nil
end

function lib.RouteLocal(botPos, point, site)
    local near = botPos:Distance(point)
    if near > cfg.carrierCoverRadius then return false end
    return near + point:Distance(site) - botPos:Distance(site) <= cfg.carrierCoverDetour
end

function lib.CarrierCover(cover, botPos, site)
    if not lib.RouteLocal(botPos, cover.pos, site) then return false end
    local peek = cover.peek
    return peek == nil or lib.RouteLocal(botPos, peek, site)
end

function lib.CarrierOf(ctx)
    local objectives = rawget(PW, "BotObjectives") --[[@as PW.BotObjectivesLib?]]
    local bot = ctx.bot
    if objectives == nil or not IsValid(bot) then return nil end
    local facts = objectives.Facts(ctx)
    return lib.CarrierSite(lib.IsSnd(facts.mode), facts.objectives, (bot --[[@as Player]]):UserID())
end
