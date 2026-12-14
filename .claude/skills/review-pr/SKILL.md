---
name: review-pr
description: Review a pull request or diff against the studio rules and Definition of done, and write a clear approve / request-changes note. Use for Lead Engineer code review and Art Director visual review.
---

# Review a PR

The Lead Engineer reviews every code PR; the Art Director reviews anything visual (`docs/gdd/02-studio-setup-two-ceos-and-an-ai-dev-team.md`). A review is advice to the CEOs: it never merges.

1. Read the linked issue, its acceptance criteria and the GDD page it cites. Read any `docs/decisions/` record it touches.
2. Find the PR's disciplines (code, rules and balance, AI, UI, art, audio, build, release) from the paths it changes, and run each discipline's gate from the table in `studio/STUDIO.md` on top of the checks below. Name the gates you ran in the review.
3. Check the diff against `AGENTS.md`:
   - [ ] Branch name and one-issue scope are right.
   - [ ] The PR's base is `main`, or it is a stacked PR whose base is the lower PR's branch (`AGENTS.md`, "Stacked PRs").
   - [ ] The PR only changes paths its role owns (`AGENTS.md`, "Who owns which path"), and follows "Shared files": `project.godot` and autoloads in their own PR, no edits to another role's `.tscn`, no binary another open PR also changes.
   - [ ] No edits to the rules files (`AGENTS.md`, `CLAUDE.md`, `studio/`, `.claude/`, `.github/`) without a CEO asking for them.
   - [ ] Every acceptance criterion is met, or the gap is named.
   - [ ] Numbers, rules, teams and plays live in `data/`; no hard-coded team size (7v7 and 11v11 both work).
   - [ ] GDScript is statically typed where possible; `snake_case` files and functions, `PascalCase` classes and scenes.
   - [ ] Systems talk through the match state machine signals and the `Events` bus, not by calling each other (`docs/gdd/14-godot-technical-architecture.md`).
   - [ ] Tests exist for gameplay logic, in `tests/` mirroring `scripts/`, and CI is green.
   - [ ] AI changes include a 500-game sim report (`ai-sim-report` skill).
   - [ ] Player-facing text goes through translation tables.
   - [ ] Visual assets: prompt logged in `art/prompts/`, budget met, no Mixamo FBX committed, style matches the art bible.
   - [ ] Binary assets are tracked by Git LFS (`.gitattributes` patterns). No `.fbx` and nothing from `assets/_raw/`.
   - [ ] Workflow changes follow CLAUDE.md "CI cost": PR and manual triggers only, no `paths-ignore` (docs-only PRs skip inside the job), `ubuntu-latest`, 15-minute timeout, and export builds only by hand or on a release tag.
   - [ ] UI or performance changes: desktop Deck-readiness check at 1280x800 with the Steam Deck preset, text at least 9 px, controller-only pass noted. No claim of a real Deck test.
   - [ ] Nothing on the "Never" list.
4. Flag, do not decide, anything that needs a human: changes to autoloads, the match state machine or the Godot version, rule changes without a decision record, and every approval gate in GDD page 02.
5. Write the review as: **Verdict** (approve / request changes), **Must fix** (numbered, with file:line), **Nice to have**, **Needs a CEO**.
