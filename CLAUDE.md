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
The repo is public, so standard GitHub Actions runner minutes are free (Tim, 2026-12-14). The goal is a fast feedback loop, not saving minutes: make runs faster (parallel shards, caching), never by dropping tests or coverage. Keep these rules:
- `CI` (`.github/workflows/ci.yml`) runs on pull requests and on demand. It does not run on push to `main`, since every change reaches `main` through a tested PR.
- The gdUnit4 suite runs as parallel shards (a matrix of whole test folders; never single suites, since some `scripts/ai` suites hit a cyclic-parse error alone). A new folder under `tests/` must be added to a shard: `tools/ci/check_shards.sh` fails CI otherwise.
- The required check "Import and test" is a final aggregate job. It always reports and passes only if every shard passed, or if the PR is docs-only (shards skipped). Keep that exact name, since the main ruleset requires it. Do not add `paths-ignore`, or docs-only PRs will wait forever for the required check.
- Git LFS bandwidth is still metered on public repos, so keep the LFS cache. Godot and the Godot import (`.godot/imported`) are cached too.
- Superseded runs are cancelled. Jobs have a 15-minute timeout per shard.
- Windows and Linux export builds never run on PRs or on every merge. When they are added, they run only by hand (`workflow_dispatch`) or on a release tag, unless Tim says otherwise.
- Use `ubuntu-latest` runners. Free minutes apply to standard runners only; larger runners and any private repo are billed.

## Game-dev skill pack
The [awesome-gamedev-agent-skills](https://github.com/gamedev-skills/awesome-gamedev-agent-skills) pack (Apache-2.0, 82 skills) is installed in `.agents/skills/`, symlinked into `.claude/skills/` and pinned in `skills-lock.json`. Do not edit those files; update with `npx skills add gamedev-skills/awesome-gamedev-agent-skills -y`.

For any game-development task, load the `router` skill first and follow the skill it points to.

**Our own rules, the GDD (`docs/gdd/`), decision records, `studio/STUDIO.md` and the studio skills in `.claude/skills/` (the ones listed in `CLAUDE.md`) win on any conflict with the pack.** The pack has no sports genre and defaults to other engines and habits (C#, other engines, other test frameworks); here it is GDScript, gdUnit4 and the rules in this file. Role files list the pack skills that fit each role.
