local lib = assert(PW.MatchIntro)

---@type PW.MatchIntroCard?
local card

function lib.Card()
    local deadline = lib.Window()
    if card == nil or deadline ~= card.deadline or CurTime() >= card.deadline then return nil end
    return card
end

---@return string
local function mapName()
    local bsp = game.GetMap()
    local maps, map = PW.Maps, PW.Map
    local entry = maps ~= nil and map ~= nil and maps.Get(map.Id(bsp)) or nil
    return lib._MapName(bsp, entry ~= nil and entry.Name or nil)
end

-- Cache the intro card outside HUDPaint; it does not display team or role labels.
PW.HookFor(MODULE, "Think", function()
    local deadline = lib.Window()
    if deadline == nil or CurTime() >= deadline then card = nil return end
    local mode, badge = GetGlobal2String(lib.ModeKey, ""), GetGlobal2String(lib.BadgeKey, "")
    if mode == "" then return end
    local ffa = GetGlobal2Bool(lib.FFAKey, false)
    local seconds = math.ceil(deadline - CurTime())
    if card == nil or card.deadline ~= deadline or card.mode ~= mode or card.badge ~= badge or card.ffa ~= ffa then
        card = { deadline = deadline, mode = mode, badge = badge, title = mapName(), ffa = ffa,
            detail = ffa and "Free for all" or nil, seconds = seconds, countdown = tostring(seconds) }
    elseif seconds ~= card.seconds then
        card.seconds, card.countdown = seconds, tostring(seconds)
    end
end)

-- The intro owns stock vital suppression, independent of the optional gameplay HUD.
PW.HookFor(MODULE, "HUDShouldDraw", function(_, name)
    if (name ~= "CHudHealth" and name ~= "CHudBattery") or lib.Window() == nil then return end
    local ply = LocalPlayer()
    if IsValid(ply) and ply:Alive() and ply:GetObserverMode() == OBS_MODE_NONE then return false end
end)

local grading = {
    ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0,
    ["$pp_colour_brightness"] = 0, ["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 0,
    ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0
}

-- The world postprocess runs before HUDPaint and VGUI; never grade the frame after drawing UI.
PW.HookFor(MODULE, "RenderScreenspaceEffects", function()
    local deadline = lib.Window()
    if deadline == nil then return end
    local startsAt = GetGlobal2Float(lib.StartKey, -1)
    if startsAt < 0 or startsAt >= deadline then return end
    local saturation = lib._Saturation(CurTime(), startsAt, deadline)
    if saturation >= 1 then return end
    grading["$pp_colour_colour"] = saturation
    DrawColorModify(grading)
end)
