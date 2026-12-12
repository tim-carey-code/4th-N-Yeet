# Catch reach IK (#553)

When a pass is about to arrive, the receiver's two hands reach for the ball. Visual only: it moves arm bones, never the ball or the catch result.

## Spike note: which IK to use
- Godot 4.7.2 has `TwoBoneIK3D` (a `SkeletonModifier3D`, replacing the old `SkeletonIK3D`). It works on any skeleton with the bones, so the retargeted rig's `LeftUpperArm`, `LeftLowerArm`, `LeftHand` (and the right side) are fine for it.
- It needs a target node and a pole node per setting (the engine warns "must have a pole target to work").
- **I could not get it to solve from script** in the headless test runner: not on the player rig, and not on a bare 3-bone skeleton with target and pole set (the end bone never moved, in idle or manual modifier mode). It may work in the editor, but we cannot test that in CI, so it is a poor base for a gameplay feature with tests.
- So `CatchReach` (`scripts/player/catch_reach.gd`) solves the two bones itself, analytically: the elbow goes on the circle both bones can reach, on the side of an elbow hint, then `CarrierMotion.aim_bone` turns the upper and lower arm bones to it. It is the same style as the other code poses, runs from the tree's `mixer_applied` after them, and is covered by tests. Skip feet planting: the field is flat.
- If `TwoBoneIK3D` later proves reliable, swap only `CatchReach.pose_bones`; the rest (when to reach, blending, tuning) stays.

## How it works
- `PlayerVisual._step_catch_reach` asks `CatchReach.should_reach`: a pass is within `reach_window_s` of arriving, lands within `trigger_radius_m` of the body, and the arms are free. "Free" means no wall catch, dive or tackle clip, and `upper_body.active_clip()` is idle or one of `compatible_clips` (the catch-hands clip, which the reach refines). Any other layer clip (throw, stiff arm) owns the arms and the reach blends out.
- The weight eases in over `blend_in_s` and out over `blend_out_s`, so a clip ending or a caught ball never snaps the arms.
- Each hand aims at the ball (split by `hand_spread_m`), held within `max_reach_m` of its shoulder and within the arm's own length. `max_influence` is how much of the authored pose the reach replaces at full blend.
- Carried-ball hand attachment (`CarrierMotion`/`CarrierPose`) is untouched: the reach only runs while a pass is incoming, and a carrier is not a receiver.
- Works for 7v7 and 11v11 (nothing is per-team).

## Tuning and the switch
All numbers are in `data/players/catch_reach_tuning.tres` and are guesses, tuned by feel. Set `enabled = false` there (or call `PlayerVisual.set_catch_reach_enabled(false)`) to switch it off.
