# Move clips, batch 3: sharp cuts, starts and stops (issue #630)

Hand-keyed on `base_player.glb`'s skeleton with the batch 2 pipeline (see `moves_batch2.md`). Poses are numbers in `tools/blender/moves/clips_batch3.py`. Built in Tim's live Blender 5.3.1 through the Blender MCP (scene `Batch3_630`). No library clip and no AI tool was used, so there is nothing to log in `art/prompts/`.

A headless rebuild gives the same keys exactly:

```
blender --background --python tools/blender/moves/build.py -- \
  assets/characters/base_player.glb /tmp/moves_out --clips plant_cut_left,plant_cut_right,run_start,run_stop [--render]
```

| File | Action | Length | Loop | Key frames (30 fps, from 0) |
| --- | --- | --- | --- | --- |
| `plant_cut_left.glb` | `PlantCutLeft` | 0.3 s (9 f) | no | right foot plants wide 1, lowest 3, push-off 5, left foot lands on the new line 7, first stride 9 |
| `plant_cut_right.glb` | `PlantCutRight` | 0.3 s (9 f) | no | mirror: left foot plants wide, same frames |
| `run_start.glb` | `RunStart` | 0.333 s (10 f) | no | starts on `Idle_A` frame 0, pads drop 2, first step (right) 5, second step (left) 9 |
| `run_stop.glb` | `RunStop` | 0.333 s (10 f) | no | right heel digs 2, lowest 4, left heel 6, both feet down 8, settled 10 |

## How they move

- Plant cuts: frames 1 to 3 are the wide outer-foot plant with the hips dropping to 0.68 m; frames 4 to 9 push off it, leaning 17 to 21 degrees into the new direction. The planted foot does not slide while it is down. The toes turn into the cut, but the clip does not turn the body: the game turns the capsule.
- Run start: the feet stay on the idle spots until the push (frame 2). Low pads (hips 0.73 to 0.81 m, trunk pitched about 40 degrees) for two short steps, then rising into the run. The feet on the turf sweep back faster every frame (0.08 to 0.13 m a frame), so the clip only speeds up.
- Run stop: the right heel lands ahead with the toes up and the shoulders thrown back behind the hips. From frame 4, when the sole is flat, the right foot does not move again: the body rides forward over it, and a left heel step lands level with it on frame 8. The free arm flies forward for balance.
- Ball in the right hand in every clip, both cut directions included. Left-handed carriers need #632's mirroring.
- Both arms move all through each clip: the free hand travels 0.47 to 0.73 m against the chest, and the ball wrist 0.19 to 0.29 m while staying tucked.
- Checked on every frame: the arms do not pass through the torso or thighs, the legs do not pass through each other, and no joint goes below the turf. The thigh against the belly was not tested: in the deep squat of the cuts the hip crease folds into itself, which is normal for this mesh.
- Feet on the turf: in each clip a planted foot either holds still to within 4 mm or sweeps straight back at the clip's running speed. The most a foot on the turf drifts sideways is 2.6 cm, on one frame of the run start's push while the heel is up.
- Plant cut right: the ball arm is on the inside of the turn, so the ball wrist is lifted on frames 3 to 5 to keep it clear of the rising right thigh.

## For wiring them into the game

- Wired into `PlayerVisual` (issue #630), on top of the locomotion blend; each is one input of the tree's `move` transition and the coded pose is the fallback when a clip is missing:
  - `plant_cut_left` / `plant_cut_right`: from the controller's plant (`PlayerMovement.is_planting()`, turn sign + is left), including table-driven cut bands. Plays at its own speed (0.3 s, about the plant plus its exit boost). A second plant restarts it. The coded plant crouch and lean are off while it plays. Left-handed carriers get the opposite clip mirrored, so a left cut stays a left cut.
  - `run_start`: when a body leaves a standstill (speed above 0.3 m/s) with the stick aimed at jog speed or more; a half-tilted stick (a walk) does not play it. Dropped if the stick is let go.
  - `run_stop`: when the stick is let go at jog speed or faster, fitted to the controller's stop time from that speed (0.8x to 2x). Dropped if the stick is pressed again. A reversal is not a stop.
  - Button mashing: the juke clip plays to its end even after the shorter juke move; the spin, cut, run start and run stop clips play at least 60% before new stick input (a new plant, a release, a re-press) can cancel or restart them. Hits, wall moves, hurdles, dives and other carrier moves still take over at once.
- Known risk: the cut clips hold the plant foot still on frames 1 to 5, as if the capsule stops, but `cut_table_tuning.tres` keeps 45 to 72% of the speed through a cut. Until the plant frames line up with the cut band and a foot lock (#553 IK) holds the foot, the plant foot may skate.
- `run_start` begins on the idle pose and ends mid-stride with the right foot swinging through. `run_stop` begins mid-stride (left foot planted) and ends in a ready stance, not the idle pose, so blend into idle.

## What still looks rough

- Hand-keyed, so stiffer than motion capture, with simple wrists and fingers.
- There is no ball mesh in the previews, so the tuck is judged from the arm only.
