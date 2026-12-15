# Animation workflow (issue #735)

Every agent and human who adds or changes a move clip follows this. It was decided by Tim on 2026-12-14.

1. **Pose it visually first.** New clips are posed and checked in Tim's open Blender through the Blender MCP, from several angles (see `clip-critique.md` and `tools/blender/moves/sheet.py`).
2. **Write the numbers back.** The approved pose numbers go into `tools/blender/moves/clips.py` (or the batch file it pulls from), then rebuild with `build.py`, run headless. `clips.py` is the source of truth, not a backup. A fix made only in Blender is lost at the next rebuild, so every fix goes back into `clips.py`.
3. **Pass the motion QA.** Every batch passes the checks in `motion_qa.py` (`build.py --strict`) and adds no new `known_issues`.
3b. **Ball clearance (#760).** A clip listed in `ball_holds` in `motion_qa_tuning.tres` carries the ball in the right hand over that window. `build.py` swings the carry arm out about the shoulder (`cleanup.ball_clear`) wherever the ball seated on the palm would sink into the torso or a thigh, and the `ball_clearance` check fails the clip if it still does. A new ball-carrying clip gets a `ball_holds` entry; a clip where the ball has left the hand lists only the window before the release.
4. **Let Tim scrub it.** Before merge, load the batch's clips into Tim's Blender so he can scrub them, and say so in the PR.
5. **One batch, one PR.** One issue and one PR against `main`, with no stacking, plus an independent Opus review of the animations (a reviewer who is not the author).
6. **Bots never merge.** Only Tim or Nick merges.

No MCP or no access to Tim's PC (for example Nick's bot)? Use the frame sheets and contact sheets from #727 and #729 as the visual check, and say so in the PR.

**Tests.** Run only the affected folders locally, usually `tests/assets` and `tests/scripts/player` (`godot --headless --path . -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests/assets -a res://tests/scripts/player --ignoreHeadlessMode -c`). CI runs the full suite once per PR, in parallel shards.
