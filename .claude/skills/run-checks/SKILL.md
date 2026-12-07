---
name: run-checks
description: Run the same checks CI runs (Godot headless import, then gdUnit4 tests) before opening or updating a PR. Use after any change to scripts, scenes, data or addons.
---

# Run checks

Run what `.github/workflows/ci.yml` runs, locally, so a PR is green before a CEO looks at it.

1. Make sure `godot --version` reports 4.7.x (CI uses 4.7.2). If it does not, stop and say so. Do not change the pinned version: that needs a CEO (see `studio/agents/lead-engineer.md`).
2. Import the project and fail on any error:
   ```sh
   godot --headless --path . --import 2>&1 | tee /tmp/import.log
   grep -E "SCRIPT ERROR|Parse Error|ERROR:" /tmp/import.log && echo "IMPORT FAILED"
   ```
3. If `addons/gdUnit4/` exists, run the tests:
   ```sh
   godot --headless --path . -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests --ignoreHeadlessMode -c
   ```
   If it does not exist yet, say "gdUnit4 not added yet, no tests ran" in the report. Do not count that as passing tests for gameplay logic.
4. While fixing failures, re-run only the failing test file (`-a res://tests/<path>`), then the whole suite once at the end.
5. If the change touches AI, also run the `ai-sim-report` skill.

Report: the commands run, pass/fail counts, and the first error lines of any failure. Paste this into the PR's "How it was tested" section.
