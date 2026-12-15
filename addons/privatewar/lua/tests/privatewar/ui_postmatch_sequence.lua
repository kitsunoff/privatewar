local function pm() return assert(assert(PW.UI).Postmatch) end

---@return PW.UIPostmatchSequenceStage[]
local function stages()
    local lib = pm()
    return lib._BuildSequence({ summary = { xp = 600, levelBefore = 2, levelAfter = 4, weapons = {}, medals = {},
        postmatch = { seq = 12, account = { start = { level = 2, into = 20, need = 120 },
            finish = { level = 4, into = 35, need = 140 } }, weapons = {
            { class = "smg", xpBefore = 20, xpAfter = 60, start = { level = 1, into = 20, need = 100 },
                finish = { level = 1, into = 60, need = 100 } }
        } } }, fallback = {}, cards = {
        { name = "One", text = "Perk", level = 3 }, { name = "Two", text = "Perk", level = 3 },
        { name = "Three", text = "Perk", level = 4 }, { name = "Reward", text = "Equipment" }
    }, weekly = {} })
end

return {
    groupName = "PW postmatch sequence",
    cases = {
        {
            name = "Multi-level and exact endpoint bars attach unlocks in order and keep non-level unlocks unlabelled",
            func = function()
                local result = stages()
                local player, weapon = result[1], result[2]
                expect(player.kind).to.equal("player")
                expect(#player.bars[1].steps).to.equal(3)
                expect(player.bars[1].steps[1].from).to.equal(20 / 120)
                expect(player.bars[1].steps[3].to).to.equal(0.25)
                expect(player.bars[1].cards[1].level).to.equal(3)
                expect(player.bars[1].cards[2].name).to.equal("Two")
                expect(player.bars[1].cards[3].level).to.equal(4)
                expect(player.bars[1].cards[4].level == nil).to.beTrue()
                expect(weapon.bars[1].steps[1].from).to.equal(0.2)
                expect(weapon.bars[1].steps[1].to).to.equal(0.6)
            end
        },
        {
            name = "Weapon unlock cards attach to their own reached level and never to the account track",
            func = function()
                local lib = pm()
                local result = lib._BuildSequence({ summary = { xp = 200, levelBefore = 1, levelAfter = 1,
                    weapons = {}, medals = {}, postmatch = { seq = 1, weapons = { { class = "rifle",
                        xpBefore = 20, xpAfter = 220, start = { level = 1, into = 20, need = 100 },
                        finish = { level = 3, into = 20, need = 100 } } } } }, fallback = {}, weekly = {},
                    cards = { { class = "rifle", level = 2, name = "Optic", text = "Attachment" } } })
                expect(#result[1].bars[1].cards).to.equal(0)
                expect(#result[2].bars[1].steps).to.equal(3)
                local event = result[2].cues[3]
                expect(event.levelUp).to.beTrue()
                expect(event.step.level).to.equal(2)
                expect(assert(event.card).name).to.equal("Optic")
            end
        },
        {
            name = "Legacy summary keeps player stage and optional weekly is absent with no supported rows",
            func = function()
                local lib = pm()
                local summary = { xp = 30, levelBefore = 1, levelAfter = 1, weapons = {}, medals = {} }
                local level = lib.LevelSteps({ xp = 30, levelBefore = 1, levelAfter = 1, into = 40, need = 100 },
                    function() return 100 end)
                ---@type PW.UIPostmatchSequenceInput
                local input = { summary = summary, fallback = level, cards = {}, weekly = {} }
                local result = lib._BuildSequence(input)
                expect(#result).to.equal(1)
                expect(result[1].bars[1].steps[1].from).to.equal(0.1)
                summary.xp = 0
                expect(#lib._BuildSequence(input)).to.equal(0)
                summary.xp = 30
                input.weekly = { { name = "Wins", text = "1 / 2" } }
                local weekly = lib._BuildSequence(input)
                expect(#weekly).to.equal(2)
                expect(weekly[2].kind).to.equal("weekly")
            end
        },
        {
            name = "Enter completes then advances; Esc, autoplay and phase deadline end the sequence",
            func = function()
                local lib = pm()
                local sequence = lib._NewSequence(stages(), 10, 1)
                expect(assert(lib._StepAt(sequence, 10)).done).to.beFalse()
                lib._SequenceAction(sequence, "accept", 10)
                expect(assert(lib._StepAt(sequence, 10)).done).to.beTrue()
                lib._SequenceAction(sequence, "accept", 10)
                expect(assert(lib._StepAt(sequence, 10)).stage.kind).to.equal("weapons")
                lib._SequenceAction(sequence, "back", 10)
                expect(lib._StepAt(sequence, 10) == nil).to.beTrue()
                local auto = lib._NewSequence(stages(), 10, 1)
                expect(assert(lib._StepAt(auto, 10.9)).stage.kind).to.equal("weapons")
                expect(lib._StepAt(auto, 11) == nil).to.beTrue()
            end
        },
        {
            name = "Tagged summaries may arrive before phase replication but never apply to a stale phase or reopen",
            func = function()
                local lib = pm()
                expect(lib._SummaryDisposition("LIVE", 13, 14)).to.equal("hold")
                expect(lib._SummaryDisposition("POSTMATCH", 14, 14)).to.equal("use")
                expect(lib._SummaryDisposition("POSTMATCH", 17, 14)).to.equal("drop")
                expect(lib._SummaryDisposition("VOTE", 15, 14)).to.equal("drop")
                expect(lib._CanStartSequence("POSTMATCH", 14, nil, true, false, 1)).to.beTrue()
                expect(lib._CanStartSequence("POSTMATCH", 14, 14, true, false, 1)).to.beFalse()
                expect(lib._CanStartSequence("POSTMATCH", 14, nil, true, true, 1)).to.beFalse()
                expect(lib._CanStartSequence("VOTE", 15, nil, true, false, 1)).to.beFalse()
                expect(lib._CanStartSequence("POSTMATCH", 14, nil, true, false, 0)).to.beFalse()
            end
        },
        {
            name = "Deck layout stays inside the body and sequence copy has no near miss",
            func = function()
                local lib = pm()
                local rects = lib._SequenceLayout(1280, 520, function(n) return math.floor(n * 2 / 3) end)
                expect(rects.primary.x + rects.primary.w < rects.detail.x).to.beTrue()
                expect(rects.detail.x + rects.detail.w <= 1280).to.beTrue()
                expect(rects.primary.y + rects.primary.h <= 520).to.beTrue()
                expect(rects.detail.y + rects.detail.h <= 520).to.beTrue()
                for _, label in pairs(lib._SequenceLabels) do expect(lib.NearMiss(label)).to.beFalse() end
            end
        }
    }
}
