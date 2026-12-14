---
name: open-pr
description: Take a finished change from branch to pull request the studio way - one issue, one branch, one PR, filled-in template, tests and demo. Use whenever an agent is ready to hand work to the CEOs.
---

# Open a PR

Rules come from `AGENTS.md` and `.github/pull_request_template.md`. Follow them exactly.

1. **One issue, one branch, one PR.** The branch is `feature/<issue#>-<short-name>`, `fix/<issue#>-<short-name>` or `asset/<issue#>-<short-name>`. If there is no issue yet, create one first (see the `plan-issues` skill) or ask the Producer. If your tool picks the branch name for you (Claude Code cloud sessions use `claude/...`), keep it and name the issue in the PR title and with `Closes #<issue>`.
   You should already have claimed the issue and opened a draft PR (`AGENTS.md`, "Claiming work"). This skill fills that draft in and marks it ready for review; it does not open a second PR.
2. **Self-check against the Definition of done** before pushing:
   - Runs in the editor with no errors or warnings (run the `run-checks` skill).
   - Tests added or updated for any gameplay logic, in `tests/` mirroring `scripts/`.
   - No hard-coded numbers or team size: values live in `data/`, and it works for 7v7 and 11v11.
   - Player-facing text goes through the translation tables.
   - Binaries are Git LFS pointers (`git lfs status`).
   - Any AI-generated asset has its prompt logged (`log-asset-prompt` skill).
   - Only paths your role owns changed, and no shared file (`project.godot`, autoloads, another role's `.tscn`, a binary another open PR changes) unless the issue is for that (`AGENTS.md`, "Shared files").
   - Your branch has the latest `main` merged or rebased in, and checks pass after it.
   - Prefer branching from `main`. If you must stack on another open PR, say so in the body and read "Stacked PRs" in `AGENTS.md` (merge bottom-up, check the base is `main` before merging).
   - Nothing from the "Never" list in `AGENTS.md` (Mixamo FBX or raw downloads, real NFL/EA names or likenesses, paid gameplay advantages, online multiplayer).
3. **Fill the PR template** (`.github/pull_request_template.md`) with no section left blank:
   - What changed, and `Closes #<issue>`.
   - How it was tested: paste the `run-checks` report, plus sim results for AI changes.
   - Demo: a GIF or test output. Required if it touches gameplay or UI.
   - Tick only the checklist items that are true. Leave the others unticked and say why.
   - Deck-readiness check on desktop for UI or performance changes (`AGENTS.md`, Definition of done): screenshots at 1280x800 with the Steam Deck preset, smallest text at least 9 px. Ask a CEO for the controller-only pass. Do not call it a Steam Deck test: nobody has a Deck yet.
4. **Name CEO decisions.** If the change touches anything on your role file's "Must ask a human before" list, or the approval gates in `docs/gdd/02-studio-setup-two-ceos-and-an-ai-dev-team.md` (final art, logos, team names, legal, money, milestone sign-off, store page, release), write the question under "Needs a CEO decision?". Do not decide it.
5. Ask for review: the Lead Engineer reviews code (`review-pr` skill); the Art Director reviews anything visual.
6. **Never merge.** Never bypass hooks or CI. A CEO merges to `main`.
