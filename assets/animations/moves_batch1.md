# Move clips, batch 1: hurdle and wall play (issue #517)

Hand-keyed on `base_player.glb`'s skeleton with the batch 2 pipeline (see `moves_batch2.md`). Poses are numbers in `tools/blender/moves/clips_batch1.py`. No library clip and no AI tool was used, so there is nothing to log in `art/prompts/`. Built with Blender 5.3.1.

```
blender --background --python tools/blender/moves/build.py -- \
  assets/characters/base_player.glb /tmp/moves_out --clips hurdle,style_hurdle,wall_run,wall_kick_off,knockdown_fall,get_up [--render]
```

| File | Action | Length | Loop | Key frames (30 fps, from 0) |
| --- | --- | --- | --- | --- |
| `hurdle.glb` | `Hurdle` | 0.5 s (15 f) | no | crouch 2, take-off 4, knees tucked 7, both feet land 11, deepest 12, running again 15 |
| `style_hurdle.glb` | `StyleHurdle` | 1.133 s (34 f) | no | turned 90 degrees in a wide crouch by 3, take-off 6, tight tuck with the back near flat, knees forward under the chest and the feet pulled up behind 14, still over 19, unfolding 22, feet reaching down 24, both feet land about 300 degrees round 26, deepest 27, pivoting over a planted left foot 29, turned round 31, running upfield 34 |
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

- `style_hurdle`: plays for the Style (Ctrl + jump) hurdle (CarrierMotion's `STYLE_HURDLE`), the reverse hurdle. The turn to the left (about 90 degrees of it in the first 3 frames, in a wide crouch, as in the reference; the game's jump starts on frame 0, so a real turn on the ground first would need a wind-up before the jump; one continuous spin from frame 6 at a steady 10 degrees a frame, with no hold at 180 degrees: back to the tackler at about frame 14, about 300 degrees round when he lands on frame 26, then he pivots on the ball of the left foot, which stays planted, while the right foot swings out wide and round (frames 26 to 31, feet about half a metre apart) and the spin eases out to face upfield by 34); the fold into the near-flat tuck (toes lifted with the knees bent, not kicked out, ball held forward, free arm reaching down at the tackler, after the reference) builds slowly over frames 6 to 14 and unfolds over 19 to 24. In the tuck the legs reach out in front, with the knee bent about 55 to 70 degrees through the tuck, easing in and out between frames 10 and 24.
- `hurdle`: plays for the plain hurdle (CarrierMotion's `HURDLE`). Its bone pose and `hurdle_lift_m` are off while it plays: the controller's own jump gives the height. Speed is set so frame 11 (feet down) lands on the controller's touchdown (0.82x), and the landing frames play out after the jump window.
- `wall_run`, `wall_kick_off`: the wall side picks the clip. A wall on the body's left is the clip as authored; a wall on the right uses a copy mirrored at load (`wall_run_right`, `wall_kick_off_right`), which puts the ball in the left arm. Handedness is not applied to wall clips. `wall_run_pose()`, `wall_step_bob_m` and `spring_pose()` are off while they play. The kick-off is fitted to `spring_s`.
- `knockdown_fall`, `get_up`: a blocker downed by a Power shed move. `knockdown_pose()` is off while they play. The fall plays at 1.5x, the get-up is fitted to `knockdown_getup_s`. A hurdled tackler falls forward in code, so he stays procedural.
