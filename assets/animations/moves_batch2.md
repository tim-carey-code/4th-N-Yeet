# Move clips, batch 2 (issue #497)

Football move clips keyframed for the `base_player.glb` skeleton. Built by `tools/blender/moves/build.py` in Blender 5.3 on Tim's PC (2026-12-11); the same script in Blender 5.3.1 gives the same keys to within 1e-6. No library clip and no AI tool was used: every pose is written as numbers in `tools/blender/moves/clips.py`, so there is nothing to log in `art/prompts/`.

Rebuild (Flatpak Blender needs full paths):

```
blender --background --python tools/blender/moves/build.py -- \
  assets/characters/base_player.glb /tmp/moves_out [--clips juke_left,spin_move] [--render]
```

`--render` also writes Workbench preview frames (side, 3/4, front) per clip.

## How the files are made

- 30 fps, every frame keyed, linear between frames. Each file holds the armature only (no meshes or textures, about 100 to 180 KB) and one action.
- In place: the hips stay within about 0.1 m of the origin over the clip; the game moves and turns the capsule. Feet are placed with two-bone IK, so planted feet do not slide inside a clip.
- The ball is carried in the right (dominant) hand in every clip, including `juke_right`. A left-handed carrier would need mirrored copies.
- Bones not posed keep the `Idle_A` frame 0 pose (collarbones, fingers unless curled or opened).
- Godot import: `nodes/import_as_skeleton_bones=true` in each `.glb.import`, so the bones come in as a `Skeleton3D` (without it Godot makes plain nodes, since the files have no skinned mesh). Track paths are `Skeleton3D:<Bone>`, while `base_player.glb`'s own clips use `Armature/Skeleton3D:<Bone>`: copy the animation and rename the track paths when adding it to the player's library, or append it with `tools/art/add_clips.py`-style code by bone name. Loop mode is set in the `.import` for the two looping clips.
- `tests/assets/animations_test.gd` checks name, length, loop flag, bone names and that the hips stay over the origin.

## Clips

Frames are 30 fps frame numbers from 0.

| File | Action | Length | Loop | Key frames |
| --- | --- | --- | --- | --- |
| `stance_three_point.glb` | `StanceThreePoint` | 1.5 s (45 f) | yes | One breath: in to frame 22, out to 45. Right hand down, right foot back with heel up, left forearm on the left thigh, eyes up. |
| `qb_dropback.glb` | `QBDropback` | 0.8 s (24 f) | yes | Four steps per loop, a plant every 6 frames: left 0 and 12, right 6 and 18. Each planted foot sweeps 0.36 m in 0.2 s, so 1x playback matches about 1.8 m/s backwards. Ball held at the chest in both hands. |
| `juke_left.glb` | `JukeLeft` | 0.4 s (12 f) | no | Right foot plants at 2 and is pushed off by 4 as the body leaves it, left foot lands wide left at 5 and rides the side-step, back to a run at 10. Planted feet sweep under the game's side-step (#762, see below). |
| `juke_right.glb` | `JukeRight` | 0.4 s (12 f) | no | Mirror of the left juke (left foot plants), ball still in the right arm. Same frames. |
| `spin_move.glb` | `SpinMove` | 0.5 s (15 f) | no | Spins left (counter-clockwise from above, the same way as `CarrierMoves.spin_angle()`), pivoting on the left foot. Plant 2, back to the defender 7, right foot lands 10, facing upfield again 15. |
| `catch_hands.glb` | `CatchHands` | 0.467 s (14 f) | no | Hands out, palms forward 4, ball contact 6, give and secure 9, tucked in the right arm 13. Feet stay set (no running legs). |

## Fitting the game's timing

- Juke feet (#762, Tim's playtest 2026-12-15): the game slides the body 1.6 m sideways in 0.25 s on top of the run while the clip plays at `JUKE_CLIP_SCALE` 1.3, so a foot that stood still in the clip skated up to 0.8 m. The feet now come from `tools/blender/moves/foot_track.py`: each planted foot sweeps away under the body at the side-step speed plus `(1 - juke_speed_cost) * sprint_speed_mps`, so it holds still on the turf (under 3 mm at that run speed, about 10 cm a plant at a jog).
- Juke: the move itself lasts `juke_duration_s` 0.25 s and CarrierMotion's posed juke 0.28 to 0.32 s (`data/players/carrier_move_tuning.tres`, `carrier_motion_tuning.tres`). The clip is 0.4 s as asked; play it at about 1.4x, or lengthen the move.
- Spin: `spin_duration_s` is 0.38 s; the clip is 0.5 s (play at about 1.3x). The clip carries the full 360 on the Hips. The controller already turns the body by `spin_angle()` (`player_controller.gd`), so when this clip is wired in, either stop that body turn for the visual or strip the Hips yaw, or the player will spin twice. The existing turn clips strip their yaw for the same reason.
- Dropback: QB AI walks dropback waypoints at normal run speed. Scale playback by backwards speed / 1.8 m/s to keep the feet planted. Issue #439 (3/5/7-step cadence, pocket stance) is separate work.

## What still looks rough

- All of it is hand-keyed by numbers, so it is cleaner than the bone posing in code but stiffer than motion capture: no secondary motion, and wrists and fingers are simple.
- Spin: the free left arm swings up high near the end (frames 10 to 13), and the pivot foot turns on the ankle rather than the ball of the foot.
- Catch: the palms face forward but the thumbs do not quite form a diamond. Only the upper body moves.
- Dropback: an upright, choppy backpedal; it is not the crossover drop of a deep 7-step.
