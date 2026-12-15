---@meta

---@class PW.UIPostmatchUnlock : PW.UIPostmatchLine
---@field level? integer
---@field class? string

---@class PW.UIPostmatchSequenceBar
---@field class? string
---@field steps PW.UILevelStep[]
---@field cards PW.UIPostmatchUnlock[]

---@class PW.UIPostmatchSequenceCue
---@field bar integer
---@field step PW.UILevelStep
---@field at number start in unscaled seconds within the stage
---@field time number weight in unscaled seconds
---@field card? PW.UIPostmatchUnlock
---@field levelUp? boolean

---@class PW.UIPostmatchSequenceStage
---@field kind "player"|"weapons"|"weekly"
---@field bars PW.UIPostmatchSequenceBar[]
---@field cues PW.UIPostmatchSequenceCue[]
---@field duration number
---@field lines PW.UIPostmatchLine[]

---@class PW.UIPostmatchSequence
---@field stages PW.UIPostmatchSequenceStage[]
---@field index integer
---@field started number
---@field deadline number
---@field scale number
---@field completed? boolean

---@class PW.UIPostmatchSequenceFrame
---@field stage PW.UIPostmatchSequenceStage
---@field done boolean
---@field progress number
---@field cue? PW.UIPostmatchSequenceCue

---@class PW.UIPostmatchSequenceLayout
---@field primary PW.UIRect
---@field detail PW.UIRect

---@alias PW.UIPostmatchNew
---| fun(stages: PW.UIPostmatchSequenceStage[], now: number, remaining: number): PW.UIPostmatchSequence
---@alias PW.UIPostmatchCanStart
---| fun(phase: string, seq: integer, used: integer?, open: boolean, dismissed: boolean, remaining: number): boolean

---@class PW.UIPostmatchSequenceInput
---@field summary PW.ProgressionSummary
---@field fallback PW.UILevelStep[]
---@field cards PW.UIPostmatchUnlock[]
---@field weekly PW.UIPostmatchLine[]
---@field weeklyProgress? boolean owner counters justify a Weekly-only sequence

---@class PW.UIPostmatchLib
---@field _BuildSequence fun(input: PW.UIPostmatchSequenceInput): PW.UIPostmatchSequenceStage[]
---@field _SequenceLabels table<string, string>
---@field _NewSequence PW.UIPostmatchNew
---@field _StepAt fun(sequence: PW.UIPostmatchSequence, now: number): PW.UIPostmatchSequenceFrame?
---@field _UpdateSequenceWeekly fun(sequence: PW.UIPostmatchSequence, lines: PW.UIPostmatchLine[], now: number)
---@field _SequenceAction fun(sequence: PW.UIPostmatchSequence, action: string, now: number)
---@field _SequenceLayout fun(w: number, h: number, px: fun(n: number): integer): PW.UIPostmatchSequenceLayout
---@field _SummaryDisposition fun(phase: string, seq: integer, summarySeq: integer): "hold"|"use"|"drop"
---@field _CanStartSequence PW.UIPostmatchCanStart
---@field _SequenceView fun(): PW.UIPostmatchSequence?, PW.UIPostmatchLine[]?, (fun(class: string): string)?