# Move clips, batch 1: hurdle and wall play (issue #517)

Hand-keyed on `base_player.glb`'s skeleton with the batch 2 pipeline (see `moves_batch2.md`). Poses are numbers in `tools/blender/moves/clips_batch1.py`. No library clip and no AI tool was used, so there is nothing to log in `art/prompts/`. Built with Blender 5.3.1.

```
blender --background --python tools/blender/moves/build.py -- \
  assets/characters/base_player.glb /tmp/moves_out --clips hurdle,wall_run,wall_kick_off,knockdown_fall,get_up [--render]
```

| File | Action | Length | Loop | Key frames (30 fps, from 0) |
| --- | --- | --- | --- | --- |
| `hurdle.glb` | `Hurdle` | 0.5 s (15 f) | no | crouch 2, take-off 4, knees tucked 7, both feet land 11, deepest 12, running again 15 |
| `wall_run.glb` | `WallRun` | 0.4 s (12 f) | yes | inside (left) foot lands 0, outside foot lands 6 |
| `wall_kick_off.glb` | `WallKickOff` | 0.333 s (10 f) | no | plant 2, push-off 5, airborne 7, facing the field 10 |
| `knockdown_fall.glb` | `KnockdownFall` | 0.533 s (16 f) | no | fold 3, knees buckle 6, seat hits 9, back hits 11 |
| `get_up.glb` | `GetUp` | 0.5 s (15 f) | no | off hand down 4, foot planted 7, drive 10, athletic stance 15 |

## For wiring them into the game

- Ball in the right hand in every clip. Left-handed carriers need #632's mirroring.
- The wall clips have the wall on the character's **left**, about 0.45 m from the origin. The body tips 45 degrees away from it with the feet on it, the same way round as `PlayerVisual`'s procedural wall run. A wall on the right needs the mirrored clip, which moves the ball to the left arm.
- The wall clips and the hurdle carry their own lean and tuck. Skip the procedural wall pose (and `wall_step_bob_m`) and CarrierMotion's hurdle bone pose while they play. The hurdle still relies on the game for the jump height (`hurdle_lift_m`); the clip raises the hips only about 0.2 m.
- `knockdown_fall` ends on the pose `get_up` starts from. The player lies on their back with the head behind them, so skip `knockdown_pose()`'s pitch and drop while they play. A hurdled diver falls forward in code today; this clip falls backward.
- `get_up` pushes off the left hand.

## What still looks rough

- Hand-keyed, so stiffer than motion capture, with simple wrists and fingers.
- Wall run: the feet are placed against a flat wall; in game they only touch if the visual sits about 0.45 m from the wall surface.
- Knockdown: it is a sit-back and roll, not a hard slam.
- There is no ball mesh in the previews, so the tuck is judged from the arm only.

## Wired in (issue #517)

`PlayerVisual.MOVE_CLIPS` plays all five. The procedural poses stay as the fallback when a model lacks the clip.

- `hurdle`: plays for the plain hurdle (CarrierMotion's `HURDLE`); the style hurdle stays procedural. Its bone pose and `hurdle_lift_m` are off while it plays: the controller's own jump gives the height. Speed is set so frame 11 (feet down) lands on the controller's touchdown (0.82x), and the landing frames play out after the jump window.
- `wall_run`, `wall_kick_off`: the wall side picks the clip. A wall on the body's left is the clip as authored; a wall on the right uses a copy mirrored at load (`wall_run_right`, `wall_kick_off_right`), which puts the ball in the left arm. Handedness is not applied to wall clips. `wall_run_pose()`, `wall_step_bob_m` and `spring_pose()` are off while they play. The kick-off is fitted to `spring_s`.
- `knockdown_fall`, `get_up`: a blocker downed by a Power shed move. `knockdown_pose()` is off while they play. The fall plays at 1.5x, the get-up is fitted to `knockdown_getup_s`. A hurdled tackler falls forward in code, so he stays procedural.
