-- Spawn cards: plain presentation data built once per spawn, and allocation-free timing.
local hud = PW.HUD --[[@as PW.HudLib]]

---@param text string
---@param count integer
---@return string
local function initials(text, count)
    return string.upper(utf8.sub(text, 1, count))
end

---@param name string
---@return string
local function monogram(name)
    local first, second = string.match(name, "(%S+)%s+(%S+)")
    if second ~= nil then return initials(first, 1) .. initials(second, 1) end
    return initials(string.match(name, "%S+") or "?", 2)
end

---@param def PW.PerkCardDef
---@param group? number
---@param validIcon? fun(path: string): boolean
---@return PW.PerkCardRow
local function rowOf(def, group, validIcon)
    local path = def.Icon
    if path ~= nil and path ~= "" and validIcon ~= nil and validIcon(path) then
        return { name = def.Name, group = group, icon = path }
    end
    return { name = def.Name, group = group, badge = monogram(def.Name) }
end

function hud._PerkCardRows(perks, wildcards, defs)
    ---@type PW.PerkCardRow[]
    local rows = {}
    for group = 1, 3 do
        for _, id in ipairs(perks) do
            local def = defs.perks[id]
            if def ~= nil and def.Group == group then rows[#rows + 1] = rowOf(def, group, defs.validIcon) end
        end
    end
    for _, id in ipairs(wildcards) do
        local def = defs.wildcards[id]
        if def ~= nil then rows[#rows + 1] = rowOf(def, nil, defs.validIcon) end
    end
    return rows
end

function hud._PerkCardBottom(stockTop, padding, frame, paintedFrame, paintedTop)
    return ((paintedFrame == frame and paintedTop) or stockTop) - padding
end

function hud._PerkCardRoom(bottom, left, right, scale, frame, toast)
    if toast ~= nil and toast.frame == frame and left < toast.right and right > toast.left and toast.top < bottom then
        return bottom - toast.bottom - 8 * scale
    end
    return bottom - 8 * scale
end

function hud._PerkCardSlots(rows, room, side, scale, offsets)
    local used, sectionGaps = 0, 0
    for index, row in ipairs(rows) do
        if index > 1 and rows[index - 1].group ~= row.group then sectionGaps = sectionGaps + 1 end
        -- Every gap is four design units; section breaks add another six.
        local nextUsed = index * side + scale * (4 * (index - 1) + 6 * sectionGaps)
        if nextUsed > room then
            -- The final slot, when available, is used to show how many rows did not fit.
            local slots = index - 1
            return slots, #rows - math.max(0, slots - 1), used
        end
        used = nextUsed
        if offsets ~= nil then offsets[index] = used end
    end
    return #rows, 0, used
end

function hud._PerkCardAlpha(elapsed, index, timing, count)
    local remaining = timing.duration - elapsed
    -- Keep enough hold time even with many visible rows at the minimum duration.
    local step = math.min(timing.stagger, timing.duration / (4 * math.max(1, count or 1)))
    local fade = math.min(timing.fade, timing.duration / 3)
    local age = elapsed - index * step
    if remaining <= 0 or age <= 0 then return 0 end
    local entry = step > 0 and age / step or 1
    local exit = fade > 0 and remaining / fade or 1
    return math.min(1, entry, exit)
end

function hud._PerkCardVisible(phase, enabled, count, elapsed, duration)
    return phase == "LIVE" and enabled and count > 0 and elapsed >= 0 and elapsed < duration
end
