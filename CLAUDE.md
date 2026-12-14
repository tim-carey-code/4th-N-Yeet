# CLAUDE.md

Read [`studio/STUDIO.md`](studio/STUDIO.md) first (who does what, who reviews it, which skill to use), then [`AGENTS.md`](AGENTS.md). It holds the rules for every agent and human in this repo; this file only adds Claude Code specifics.

## Studio agents
Each studio role is a Claude Code subagent in `.claude/agents/` (producer, game-designer, lead-engineer, gameplay-programmer, ai-programmer, ui-ux-engineer, tools-engineer, art-director, technical-artist, audio-designer, qa, release-manager). Each one reads its role file in `studio/agents/` before working. Hand a task to the role that owns it.

## Guardrails
`.claude/settings.json` denies pushes to `main`, force-pushes and PR merges for every Claude Code session in this repo. It is a backstop for the rules in `AGENTS.md`, not a replacement for the `main` branch ruleset on GitHub.

## Skills
Recurring studio workflows are Claude Code skills in `.claude/skills/`, each in its own folder with a `SKILL.md`. Any role can use them:

- `run-checks`: run CI's import and gdUnit4 checks locally.
- `open-pr`: branch, Definition of done self-check and PR template.
- `review-pr`: Lead Engineer / Art Director review checklist.
- `plan-issues`: Producer turns goals or feel notes into issues.
- `decision-record`: write a numbered record in `docs/decisions/`.
- `balance-change`: data-only balance edit with before/after sim.
- `ai-sim-report`: 500-game headless AI-vs-AI report.
- `log-asset-prompt`: log AI asset prompts in `art/prompts/` for the Steam disclosure.
- `status-report`: Producer daily note and weekly milestone report.

## Commands
Godot 4.7.x is pinned (CI uses 4.7.2). With `godot` on your PATH:

- Import the project and check that it loads: `godot --headless --path . --import`
- Open the editor: `godot --path . -e`
- Run the game: `godot --path .` (no main scene is set yet)
- Tests: gdUnit4 6.2.3 is vendored in `addons/gdUnit4/`. Import once, then run all tests: `godot --headless --path . -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests --ignoreHeadlessMode -c`. Exit code 0 means pass; 100 means a test failed. Reports go to `reports/` (ignored by git).
- Run one suite: swap `res://tests` for its path, e.g. `-a res://tests/smoke_test.gd`.

## Conventions
- GDScript, static typing where possible, `snake_case` files and functions, `PascalCase` classes and scenes.
- Numbers, rules, teams and plays live in `data/`, never hard-coded.
- Tests go in `tests/`, mirroring the `scripts/` folder they cover.
- Binary assets (models, textures, audio) are tracked with Git LFS. Run `git lfs install` once per machine.

## CI cost
Keep GitHub Actions inside the free tier. Do not add a workflow or trigger that breaks these rules without a CEO OK.
- `CI` (`.github/workflows/ci.yml`) runs on pull requests and on demand. It does not run on push to `main`, since every change reaches `main` through a tested PR.
- Its "Import and test" check reports on every PR so it can be a required check. A PR that only touches docs, design notes or prompts passes in seconds: a first step lists the changed files and skips the Godot, LFS and test steps. Do not add `paths-ignore` back, or docs-only PRs will wait forever for the required check.
- Superseded runs are cancelled. Jobs have a 15-minute timeout (raised from 10 with a CEO OK on 2026-12-13, when the suite reached 8 to 10 minutes). Godot and Git LFS files are cached.
- Windows and Linux export builds never run on PRs or on every merge. When they are added, they run only by hand (`workflow_dispatch`) or on a release tag.
- Use `ubuntu-latest` runners. Windows runners cost 2x and macOS 10x on private repos.
