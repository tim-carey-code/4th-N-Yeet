# CLAUDE.md

Read [`AGENTS.md`](AGENTS.md) first. It holds the rules for every agent and human in this repo; this file only adds Claude Code specifics.

## Studio agents
Each studio role is a Claude Code subagent in `.claude/agents/` (producer, game-designer, lead-engineer, gameplay-programmer, ai-programmer, ui-ux-engineer, tools-engineer, art-director, technical-artist, audio-designer, qa, release-manager). Each one reads its role file in `studio/agents/` before working. Hand a task to the role that owns it.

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
- Tests: gdUnit4 goes in `addons/gdUnit4/` (not added yet). Once it is there: `godot --headless --path . -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests`

## Conventions
- GDScript, static typing where possible, `snake_case` files and functions, `PascalCase` classes and scenes.
- Numbers, rules, teams and plays live in `data/`, never hard-coded.
- Tests go in `tests/`, mirroring the `scripts/` folder they cover.
- Binary assets (models, textures, audio) are tracked with Git LFS. Run `git lfs install` once per machine.
