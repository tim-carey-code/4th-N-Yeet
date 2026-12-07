# CLAUDE.md

Read [`AGENTS.md`](AGENTS.md) first. It holds the rules for every agent and human in this repo; this file only adds Claude Code specifics.

## Studio agents
Each studio role is a Claude Code subagent in `.claude/agents/` (producer, game-designer, lead-engineer, gameplay-programmer, ai-programmer, ui-ux-engineer, tools-engineer, art-director, technical-artist, audio-designer, qa, release-manager). Each one reads its role file in `studio/agents/` before working. Hand a task to the role that owns it.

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
