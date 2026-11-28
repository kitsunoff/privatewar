-- Bots tactics: the S&D bomb carrier stays on task (07-bots.md d.17, an amendment of d.13 approved by the maintainer
-- on 2026-11-28). Pure rules over plain data; the behaviours search, third_party, take_cover and reload_cover read
-- them. Not implemented yet: tests in lua/tests/privatewar/bots_snd_carrier_focus.lua describe the behaviour.

local lib = PW.BotTactics --[[@as PW.BotTacticsLib]]
local cfg = lib.Config

cfg.carrierCoverRadius = 350 -- units: the carrier's cover (and its peek) is at most this far from it
cfg.carrierCoverDetour = 300 -- units: extra straight-line way to the site through the cover point
cfg.carrierCoverTime = 5 -- s: one take_cover run of the carrier ends after this long
cfg.carrierCoverCycles = 1 -- hide and peek cycles of one carrier take_cover run

function lib.CarrierSite(_, _, _)
    return nil
end

function lib.RouteLocal(_, _, _)
    return false
end

function lib.CarrierCover(_, _, _)
    return false
end

function lib.CarrierOf(_)
    return nil
end
