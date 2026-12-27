# December batch integration playtest

Status: `planned`
Recorded: 2026-12-27

Once implementation slices from [PR #42](https://github.com/kitsunoff/privatewar/pull/42),
[PR #43](https://github.com/kitsunoff/privatewar/pull/43) and the
[Gunsmith attachment effects follow-up](gunsmith-attachment-effects.md) are ready, assemble them on a separate
integration branch from current `main`. The linked PRs describe the batch; they are not implementation evidence.
Keep incomplete slices out of the playtest build and explicitly report what was excluded and why. Research-only
items contribute findings, not runtime changes that have not been approved.

- Review the combined diff and run the applicable repository gates on the exact integration commit. Report
  skipped or blocked checks explicitly. Do not treat isolated branch passes as evidence for the combined build.
- Hand the maintainer the branch and commit, included and excluded changes, and a short in-game checklist with
  reproduction steps and expected behavior. Any device access or deployment requires separate authorization.
- Stop for the maintainer's playtest and explicit acceptance or feedback. No integration merge into `main` without
  that acceptance and the repository's separate merge approval.
