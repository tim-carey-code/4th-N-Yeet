# 4th N Yeet

A 3D arcade street football game: over-the-top moves, wall plays and big hits. Single-player season mode, 7v7 with two fictional teams, built in Godot 4.7 for Windows, Linux and Steam Deck.

## Start here
- Design: [`docs/gdd/`](docs/gdd/README.md)
- Decisions: [`docs/decisions/`](docs/decisions/)
- Agent rules: [`AGENTS.md`](AGENTS.md)
- Agent roles: [`studio/agents/`](studio/agents/)
- Claude Code notes and commands: [`CLAUDE.md`](CLAUDE.md)
- Studio subagents for Claude Code: [`.claude/agents/`](.claude/agents/)

## Setup
1. Install Godot 4.7 (stable; CI uses 4.7.2).
2. Install Git LFS and run `git lfs install` once, then clone. Models, textures and audio are stored in LFS.
3. Open `project.godot` in the editor, or check it loads with `godot --headless --path . --import`.
4. Tests use gdUnit4 (vendored in `addons/gdUnit4/`, plugin enabled). Run them with `godot --headless --path . -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests --ignoreHeadlessMode -c`, or from the GdUnit panel in the editor. CI runs them on every PR.

## Playtest builds
Linux and Windows builds are exported by hand, never per PR or merge. On GitHub open **Actions > Export builds > Run workflow** (pick a branch), or push a release tag like `v0.1.0`. When it finishes, download `4th-n-yeet-linux-x86_64` or `4th-n-yeet-windows-x86_64` from the run's Artifacts (kept 14 days) and unzip it. Linux: `chmod +x 4th-n-yeet.x86_64` then run it. Windows: run `4th-n-yeet.exe` (unsigned, so SmartScreen may warn: More info > Run anyway). The build starts in the main scene. To export locally, install the Godot 4.7 export templates and run `godot --headless --path . --export-release "Linux x86_64"` (or `"Windows x86_64"`); output goes to `builds/`.

## Working in the studio
File work with the issue templates (feature, bug, asset request, balance change). Each PR follows the PR template and the rules in `AGENTS.md`. CI imports the project with Godot and runs the gdUnit4 tests on pull requests (docs-only PRs pass in seconds) and on demand. It does not run on push to `main` (see `CLAUDE.md`, "CI cost").

## License
All rights reserved; this repo is public to view, not to reuse. See [`LICENSE`](LICENSE). Third-party parts such as `addons/gdUnit4/` keep their own licenses.

## Status
Pre-production. Next milestone: prototype (see the roadmap in `docs/gdd/17-roadmap-and-milestones.md`).
