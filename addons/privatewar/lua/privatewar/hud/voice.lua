-- A compact perk-style badge and team-coloured name, stacked upwards from the native chat box.
HUDELEMENT.Order = 34
local hud = assert(PW.HUD)
local nameFont = CLIENT and hud.Font("voice_name", 22, 600) or ""
local icon = CLIENT and Material("icon16/sound.png", "smooth") or nil
local panel, badge = Color(11, 15, 12, 184), Color(20, 27, 22, 217)
---@type Player[]
local rows = {}
local lastCheck = -2

-- An idle element has not painted a row yet. Require a recent pass through the HUD loop instead.
function HUDELEMENT:ReplacesVoice()
    local enabled = GetConVar("pw_hud")
    return enabled ~= nil and enabled:GetBool() and IsValid(PW.Modules.Get("hud"))
        and isfunction(self.Draw) and FrameNumber() - lastCheck <= 1
end

function HUDELEMENT:ShouldDraw()
    local voice = PW.Voice
    if voice == nil or voice.Speakers == nil then return false end
    local visible = voice.Speakers(LocalPlayer(), rows)
    lastCheck = FrameNumber()
    return visible
end

function HUDELEMENT:Draw()
    local x, y = chat.GetChatBoxPos()
    local side, pad = hud.S(32), hud.S(6)
    surface.SetFont(nameFont)
    for _, ply in ipairs(rows) do
        y = y - side - pad
        if y < 0 then break end
        local name = ply:Nick()
        local width, height = surface.GetTextSize(name)
        surface.SetDrawColor(panel)
        surface.DrawRect(x + side, y, width + pad * 2, side)
        surface.SetDrawColor(badge)
        surface.DrawRect(x, y, side, side)
        if icon ~= nil then
            surface.SetDrawColor(255, 255, 255, 255)
            surface.SetMaterial(icon)
            surface.DrawTexturedRect(x + pad, y + pad, side - pad * 2, side - pad * 2)
        end
        surface.SetTextColor(team.GetColor(ply:Team()))
        surface.SetTextPos(x + side + pad, y + (side - height) / 2)
        surface.DrawText(name)
    end
end
