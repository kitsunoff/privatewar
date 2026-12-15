-- Presentation clock only: no phase, score or progression mutations. A stage holds after its last animation.
local pm = (PW.UI --[[@as PW.UILib]]).Postmatch --[[@as PW.UIPostmatchLib]]
local hold, totalCap, weeklyDuration = 0.55, 10, 1.5
pm._SequenceLabels = { player = "PLAYER LEVEL", weapons = "WEAPONS EARNING XP", weekly = "WEEKLY CHALLENGES",
    levelUp = "LEVEL UP", unlocked = "UNLOCKED", xp = "XP EARNED" }

---@param point PW.PostmatchEndpoint
---@return number
local function fraction(point)
    return point.need == 0 and 1 or math.Clamp(point.into / point.need, 0, 1)
end

---@param track PW.PostmatchTrack
---@return PW.UILevelStep[]
local function stepsOf(track)
    local first, last = track.start, track.finish
    ---@type PW.UILevelStep[]
    local steps = {}
    for level = first.level, last.level do
        steps[#steps + 1] = { level = level, from = level == first.level and fraction(first) or 0,
            to = level == last.level and fraction(last) or 1, levelUp = level < last.level }
    end
    return steps
end

---@param kind "player"|"weapons"|"weekly"
---@return PW.UIPostmatchSequenceStage
local function stageOf(kind)
    return { kind = kind, bars = {}, cues = {}, duration = 0, lines = {} }
end

---@param stage PW.UIPostmatchSequenceStage
---@param bar integer
---@param step PW.UILevelStep
---@param time number
---@param card? PW.UIPostmatchUnlock
---@param levelUp? boolean
local function cue(stage, bar, step, time, card, levelUp)
    stage.cues[#stage.cues + 1] = { bar = bar, step = step, at = stage.duration, time = time,
        card = card, levelUp = levelUp }
    stage.duration = stage.duration + time
end

---@param stage PW.UIPostmatchSequenceStage
---@param bar PW.UIPostmatchSequenceBar
---@param index integer
---@param nextStep PW.UILevelStep
local function celebration(stage, bar, index, nextStep)
    local reached = { level = nextStep.level, from = nextStep.from, to = nextStep.from, levelUp = false }
    cue(stage, index, reached, 0.40, nil, true)
    for _, card in ipairs(bar.cards) do
        if card.level == reached.level then cue(stage, index, reached, 0.80, card, true) end
    end
end

---@param stage PW.UIPostmatchSequenceStage
---@param bar PW.UIPostmatchSequenceBar
local function timeline(stage, bar)
    stage.bars[#stage.bars + 1] = bar
    local index = #stage.bars
    local final = bar.steps[#bar.steps] or { level = 1, from = 0, to = 0, levelUp = false }
    for offset, step in ipairs(bar.steps) do
        cue(stage, index, step, 0.65)
        local nextStep = bar.steps[offset + 1]
        if step.levelUp and nextStep ~= nil then celebration(stage, bar, index, nextStep) end
    end
    for _, card in ipairs(bar.cards) do
        if card.level == nil then
            cue(stage, index, { level = final.level, from = final.to, to = final.to, levelUp = false }, 0.80, card)
        end
    end
end

---@param bar PW.UIPostmatchSequenceBar
---@param card PW.UIPostmatchUnlock
local function addCard(bar, card)
    ---@type PW.UIPostmatchUnlock
    local copy = { name = card.name, text = card.text, class = card.class, level = card.level }
    local first, last = bar.steps[1], bar.steps[#bar.steps]
    if first == nil or last == nil or copy.level == nil or copy.level <= first.level or copy.level > last.level then
        copy.level = nil
    end
    bar.cards[#bar.cards + 1] = copy
end

function pm._BuildSequence(input)
    local summary, fallback, cards, weekly = input.summary, input.fallback, input.cards, input.weekly
    local tail = summary.postmatch
    local account = tail and tail.account
    ---@type PW.UIPostmatchSequenceBar
    local player = { steps = account ~= nil and stepsOf(account) or fallback, cards = {} }
    ---@type PW.UIPostmatchSequenceBar[]
    local weapons = {}
    ---@type table<string, PW.UIPostmatchSequenceBar>
    local byClass = {}
    local entries = tail ~= nil and tail.weapons or {}
    for index = 1, math.min(#entries, 6) do
        local weapon = entries[index]
        local bar = { class = weapon.class, steps = stepsOf(weapon), cards = {} }
        weapons[index], byClass[weapon.class] = bar, bar
    end
    for _, card in ipairs(cards) do
        local weapon = card.class ~= nil and byClass[card.class] or nil
        if weapon ~= nil then
            addCard(weapon, card)
        elseif card.class ~= nil then
            addCard(player, { name = card.name, text = card.text })
        else
            addCard(player, card)
        end
    end
    ---@type PW.UIPostmatchSequenceStage[]
    local stages = {}
    if summary.xp > 0 or #player.cards > 0 then
        local stage = stageOf("player")
        timeline(stage, player)
        stages[#stages + 1] = stage
    end
    if #weapons > 0 then
        local stage = stageOf("weapons")
        for _, bar in ipairs(weapons) do timeline(stage, bar) end
        stages[#stages + 1] = stage
    end
    if #weekly > 0 and (#stages > 0 or input.weeklyProgress) then
        local stage = stageOf("weekly")
        stage.lines, stage.duration = weekly, weeklyDuration
        stages[#stages + 1] = stage
    end
    return stages
end

function pm._NewSequence(stages, now, remaining)
    local natural = 0
    for _, stage in ipairs(stages) do natural = natural + stage.duration + hold end
    local budget = math.min(totalCap, math.max(0, remaining))
    -- Natural completion still exits early; an owner update may use otherwise unused budget, not move this cap.
    return { stages = stages, index = 1, started = now, deadline = now + budget,
        scale = natural > 0 and math.min(1, budget / natural) or 0 }
end

---@param stage PW.UIPostmatchSequenceStage
---@param elapsed number
---@param completed? boolean
---@return PW.UIPostmatchSequenceFrame
local function frameAt(stage, elapsed, completed)
    if completed or elapsed >= stage.duration then return { stage = stage, done = true, progress = 1 } end
    for _, item in ipairs(stage.cues) do
        if elapsed < item.at + item.time then
            return { stage = stage, done = false, cue = item, progress = (elapsed - item.at) / item.time }
        end
    end
    return { stage = stage, done = false, progress = 0 }
end

function pm._StepAt(sequence, now)
    if now >= sequence.deadline then return nil end
    while sequence.index <= #sequence.stages do
        local stage = sequence.stages[sequence.index]
        local elapsed = math.max(0, now - sequence.started) / sequence.scale
        if elapsed < stage.duration + hold then return frameAt(stage, elapsed, sequence.completed) end
        sequence.started = sequence.started + (stage.duration + hold) * sequence.scale
        sequence.index, sequence.completed = sequence.index + 1, nil
    end
    return nil
end

function pm._UpdateSequenceWeekly(sequence, lines, now)
    if #lines == 0 or pm._StepAt(sequence, now) == nil then return end
    local stages = sequence.stages
    local last = stages[#stages]
    if last.kind == "weekly" then
        last.lines = lines
    else
        local stage = stageOf("weekly")
        stage.lines, stage.duration = lines, weeklyDuration
        stages[#stages + 1] = stage
    end
end

function pm._SequenceAction(sequence, action, now)
    if action == "back" then sequence.index = #sequence.stages + 1 return end
    if action ~= "accept" then return end
    local frame = pm._StepAt(sequence, now)
    if frame == nil then return end
    if frame.done then
        sequence.index, sequence.started, sequence.completed = sequence.index + 1, now, nil
    else
        sequence.completed = true
        sequence.started = now - frame.stage.duration * sequence.scale
    end
end

function pm._SummaryDisposition(phase, seq, summarySeq)
    if summarySeq > seq then return "hold" end
    if summarySeq == seq and phase == "POSTMATCH" then return "use" end
    return "drop"
end

function pm._CanStartSequence(phase, seq, used, open, dismissed, remaining)
    return phase == "POSTMATCH" and seq ~= used and open and not dismissed and remaining > 0
end

function pm._SequenceLayout(w, h, px)
    local margin, gap = math.min(px(96), math.floor(w / 8)), math.min(px(40), math.floor(w / 8))
    local available = math.max(0, w - 2 * margin - gap)
    local left = math.floor(available * 0.57)
    local height = math.max(0, h - math.min(px(24), h))
    return { primary = { x = margin, y = 0, w = left, h = height },
        detail = { x = margin + left + gap, y = 0, w = available - left, h = height } }
end
