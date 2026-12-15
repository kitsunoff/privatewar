---
name: privatewar-change-record
description: Write or update a Private War change record in changes/ or a research note in notes/. Use when the maintainer dumps new work items, ideas or research requests to plan ("распланить", "записать таски", "ресерч"), when a record changes status, or when a note must be written for a planned change.
---

# Write a change record or a research note

Follow `AGENTS.md` first. A record is tracking, not authorization: writing it never authorizes code, design edits,
Deck access or publication. Public text is English; translate the maintainer's words faithfully.

## Where things go

- One thematic record per change in exactly one of `changes/planned/`, `changes/in-progress/`, `changes/blocked/`,
  `changes/done/`. Its `Status` line must match the directory.
- Every record is linked from `changes/INDEX.md` under its status; on a status change move the file, update the
  status, evidence and date, the index and every inbound link in the same commit.
- Research goes to `notes/NN-<topic>.md` (next free number). Research explains *why*; it is not a decision. When a
  note and `design/` disagree, `design/` wins.
- Decided design lives in `design/NN-*.md`. Never edit it from a record; propose the change in the record and wait
  for approval.

## Record template

Use this order; drop a section only when it truly does not apply. Examples: `changes/done/unlock-entitlements.md`,
`changes/in-progress/weekly-challenges.md`, `changes/planned/battle-passes.md`.

```markdown
# <Title>

Status: `planned`  
Recorded: YYYY-MM-DD

Tracking, not authorization: <what needs approval>. Paths without a prefix are relative to
`addons/privatewar/lua/privatewar/`; references taken at `<short sha>`.

## 1. User request

- [ ] Recorded (translated, YYYY-MM-DD): <faithful translation of the request>.

## 2. Maintainer decisions (YYYY-MM-DD)

1. <Each answer the maintainer gave, numbered; mark agent recommendations that were accepted without objection.>

## 3. Design changes requiring approval

- [ ] **D-XX1, `design/NN-file.md` d.N:** <one line why>

    (a fenced `diff` block with the exact proposed wording: `-` old lines, `+` new lines)

## 4. Current state / target shape

<What exists (file paths, functions), what is reusable, what must change. Tables for layer-by-layer findings.>

## 5. Files to create or modify

| File | Change |
| --- | --- |

## 6. Implementation steps (TDD, one commit per step)

- [ ] Tests for X; implement X.

## 7. Mandatory test cases

- [ ] <Observable behaviour, one per line; these become obligatory when approved.>

## 8. Open questions

1. <Question> (proposed default: <answer>).

## 9. Gates

`nix develop --command make check`, `nix develop --command make test`; human checkpoint: <what to look at>.

## Related

- [Other record](other-record.md): <relation>.
```

Rules for the content:

1. Record the maintainer's words and answers, not the agent's interpretation. Separate decisions from proposals.
2. Design changes are numbered `D-<prefix><n>` with the exact target file and decision and a `diff` block.
3. Cite code by path and function; give the commit the references were taken at. Never claim a test passed or a
   Deck check happened without evidence in the record.
4. Name dependencies between records in "Related" and in the steps (for example "depends on battle-passes").
5. Third-party content and code: reference only (`CLAUDE.md`, "Third-party code"); Workshop items by ID and link.
6. Keep private material (hosts, accounts, the local manual checklist) out of the record.

## Research note template

```markdown
# NN — <Topic>: research

Status: research (YYYY-MM-DD). Research explains *why*; it is not a decision. The plan is
`../changes/<status>/<record>.md`. Where this note and `../design/` disagree, `design/` wins.

## Question

## 1. Method and evidence labels

[code] read in the source at <commit>, [api] from an API, [desc] from a description, [page] from a web page,
[inference] the author's conclusion, [estimate] unmeasured.

## 2..N. Findings

## Proposed changes (ranked: effect, cost, design impact)

## Open questions for the maintainer

## Sources
```

## Workflow

1. Collect the items in chat; ask the open questions before writing, one topic at a time.
2. Work on a branch (`docs/plan-YYYY-MM-DD`), never on `main`.
3. Write one record per item, update `changes/INDEX.md`.
4. Run `nix develop --command make markdown agent-guides` (notes/ are not linted, records are).
5. Commit with `--signoff` and the `Assisted-by: LLM` trailer; push and open a draft PR only with the maintainer's
   approval of the PR text.
