-- MW Base hands guard, pure rules (changes record stim-hands-arc9). With VManip installed, MW Base's c_hands draw
-- hook parents LocalPlayer():GetHands() to the mg_viewmodel being drawn, and it also runs for the mg_viewmodel of a
-- bot's MW Base weapon. The local hands then follow that bot: they vanish from an ARC9 (or any non-MW Base)
-- viewmodel, which keeps using the player's gmod_hands. MW Base's own weapon is not affected because its draw hook
-- parents the hands back every frame. The client glue (cl_init.lua) reattaches misplaced hands before the local
-- viewmodel draws. Shared and pure; included by shared.lua.

local lib = PW.MwBase

-- viewmodel -> player is one link, mg_viewmodel -> weapon -> player two; a longer chain is not a viewmodel's.
local maxLinks = 3

function lib._HandsHolder(parent, api)
    local current = parent
    for _ = 1, maxLinks do
        if current == nil or not api.valid(current) then return nil end
        current = api.owner(current)
        if current == nil or not api.valid(current) then return nil end
        if api.isPlayer(current) then return current end
    end
    return nil
end

function lib._HandsMisplaced(facts)
    if not facts.alive or facts.observing or not facts.hands or not facts.viewmodel then return false end
    return facts.holder ~= facts.me
end
