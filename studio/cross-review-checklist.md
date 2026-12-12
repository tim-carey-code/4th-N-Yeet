# Cross-review checklist

Used by both bots (see `AGENTS.md`, "Cross-review"). Same rules as the `review-pr` skill, cut to what a bot can check from the diff and CI. A review is advice to the CEOs: it never merges.

Start the review with `Cross-Model Review (bot)` and the head SHA reviewed.

## Discipline gates
Find the PR's disciplines from the paths it changes and apply each one's blocking checks from the "Review gates" table in `studio/STUDIO.md`. A missed gate check is a blocking finding. Name the gates you applied in the review.

## Blocking (any one means REQUEST_CHANGES)
1. **AGENTS.md rules.** One issue, one PR, branch name, only paths the author's role owns, shared files (`project.godot`, autoloads, other roles' `.tscn`, binaries) respected, nothing from the "Never" list.
2. **No hard-coded numbers.** Rules, balance, teams and plays live in `data/`. No hard-coded team size (7v7 and 11v11 must both work).
3. **Tests.** Gameplay logic has gdUnit4 tests in `tests/` mirroring `scripts/`, and the `Import and test` check is green on the head SHA.
4. **Sim numbers for AI changes.** A 500-game AI-vs-AI report (`ai-sim-report` skill) with before/after figures is in the PR.
5. **Evidence for visual or UI changes.** A GIF or screenshots at 1280x800, smallest text at least 9 px, and no claim of a real Steam Deck test. Exception: if the bot cannot open a display (headless cloud run), the author may instead state that limit in the PR and flag the CEO's live pass under "Needs a CEO decision?". The reviewer then notes it under "Needs a CEO" and does not block on it.
6. **Rules files.** Edits to `AGENTS.md`, `CLAUDE.md`, `studio/`, `.claude/`, `.github/` need a CEO's name in the PR body.
7. **Player-facing text** goes through translation tables; AI-generated assets have prompts logged in `art/prompts/`.

## Not blocking (say so under "Nice to have")
Style, naming, small refactors, wording.

## Verdict text
- No blocking findings: `APPROVE`, with "No blocking findings on <sha>. Merging is up to a CEO."
- Otherwise: `REQUEST_CHANGES`, numbered must-fix list with `file:line`.
- Always list "Needs a CEO" items (autoloads, state machine, Godot version, rule changes, approval gates in GDD 02). Never decide them.
- Round 4 and beyond: do not review again; comment that a human is needed.
