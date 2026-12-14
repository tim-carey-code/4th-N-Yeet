# QB passing pack: crossover dropback, throws and pitch (issue #704)

Hand-keyed on `base_player.glb`'s skeleton with the move pipeline (see `moves_batch2.md`). Poses are numbers in `tools/blender/moves/clips_qb.py`. Built and exported in Tim's live Blender 5.3.1 through the Blender MCP (scene `QBThrows_704`). No library clip and no AI tool was used, so there is nothing to log in `art/prompts/`.

"Reference" and "Tim's references" in this file mean gameplay video of REF (decision 0018) that Tim pointed to for how a move should feel. It was watched for pace and posture, and those are the only things taken from it: no motion or pose data from it is in the clips or in this repo, and nothing was traced or retargeted. Every clip is keyed by hand from the numbers in `clips_qb.py`. Later sections replace earlier ones where they disagree; "Where things stand" at the end is the current state.

A headless rebuild gives the same keys:

```
blender --background --python tools/blender/moves/build.py -- \
  assets/characters/base_player.glb /tmp/moves_out \
  --clips qb_dropback,qb_throw_bullet,qb_throw_lob,qb_throw_on_run,qb_pitch_lateral [--render]
```

| File | Action | Length | Loop | Ball release | Key frames (30 fps, from 0) |
| --- | --- | --- | --- | --- | --- |
| `qb_dropback.glb` | `QBDropback` | 0.5 s (15 f) | yes | none | left foot on the turf 0 to 4, right foot on the turf 10 to 12 |
| `qb_throw_bullet.glb` | `QBThrowBullet` | 0.367 s (11 f) | no | **frame 5** (0.167 s) | both hands lift the ball 1, cock 2, left foot plants 4, release 5, arm across the body 8 |
| `qb_throw_lob.glb` | `QBThrowLob` | 0.5 s (15 f) | no | **frame 7** (0.233 s) | both hands lift the ball 1 to 2, cock 3, layback 5, left foot plants 6, release 7, follow-through 10 to 15 |
| `qb_throw_on_run.glb` | `QBThrowOnRun` | 0.4 s (12 f) | no | **frame 5** (0.167 s) | both hands lift the ball 1, spine coiled 2, release 5, follow-through 7 to 8 |
| `qb_pitch_lateral.glb` | `QBPitchLateral` | 0.3 s (9 f) | no | **frame 4** (0.133 s) | gather 2, release 4, hand at the target 6 |

Where the ball is at release (centre of the ball, character space, forward -Y, left +X): bullet (-0.08, -0.68, 1.60), lob (-0.13, -0.63, 1.72), on the run (0.05, -0.66, 1.59), pitch (-0.63, -0.04, 0.98). Every throw goes toward -Y; the pitch goes out to the right (-X).

## Skip drop, set and scramble run (rework after Tim's playtest)

- `qb_dropback` is now a skip drop, not a crossover: hips open about 45 degrees to the throwing side, shoulders side-on like the throws' set stance, short choppy skip steps back that never cross (the back foot reaches, the front foot skips after it), ball high in both hands, eyes downfield. 10 frames (0.33 s) a loop, made for 3.6 m/s at 1x.
- `qb_pocket_set` (16 frames, looping): the throws' own side-on stance (same feet, hips and ball as their frame 0), bouncing lightly on the toes twice a loop. Plays while the QB stands in the pocket, so a throw starts from it without a blend.
- `qb_scramble_run` (12 frames, looping, made for 5 m/s): he runs where he is going but keeps the ball up by his right ear in both hands, elbows out, ready to throw at any step. Plays while he scrambles behind the line.

After Tim's second and third references the pocket ball rides higher everywhere: the drop, the set, the drift and the scramble all hold it up by the right ear (`POCKET_HIGH`, a third of the way from the carriage to the throws' first lift), and the drop, set and drift stand a little taller (hips 0.83 m).

## Tall pocket rework (Tim's fourth pass, #704)
- The QB stays tall in the pocket: the skip drop and the set bend the knees only a little (hips about 0.89 m, forward lean 5 to 6 degrees).
- In the pocket clips the ball sits up by his right ear in both hands. The throwing hand holds it where the game hangs it (`Ball.carry_grip_m`, 5.5 cm along the hand), fingers up its back, and the off hand covers it from the front, so in game the hands really touch the ball.
- `qb_pocket_move` (20 frames, looping, made for 2.4 m/s): moving in the pocket without turbo. Tall, short steps under him with low foot lift, about 3 steps a second like the reference, ball at the ear. The game plays it at `pocket_move_speed_share` (0.3) of his speed, scaled 0.6x to 1.15x. Turbo plays the full `qb_scramble_run` at full speed.
- Throw on the run: the legs keep `qb_pocket_move` (or `qb_scramble_run` on turbo) under `qb_throw_on_run`. The hips turn at most `throw_on_run_body_turn_deg` (25) toward the target and the torso twist turns the chest the rest of the way. After the release he keeps the pocket pace for `pocket_move_after_throw_s` (0.45 s).
- The torso twist layer (#714) keeps his chest and eyes upfield while he moves in the pocket, and the match camera eases in lower and closer behind him while he holds the ball in the pocket.

## Pocket shuffle (`qb_pocket_shuffle_right`, `qb_pocket_shuffle_left`)

A side-on drift, as in Tim's references: the same skip steps as the drop (`skip_steps`), in the set stance's turn with the ball up by the ear, moving sideways. The foot on the side he moves to reaches first and the other skips up after it; they never cross. 12 frames (0.4 s) a loop, the same as the drop, made for 3 m/s of sideways travel at 1x. A left-hander plays the other clip mirrored, so he still moves the right way with the ball in his left hand.

## How they move

- **Dropback.** Crossover drop: hips turned 60 degrees right (front left shoulder upfield), head turned back upfield, knees bent (hips 0.77 to 0.81 m). The left foot always crosses over in front of the right. Two steps per 0.5 s loop, each 0.9 m of travel, so it is made for **3.6 m/s** of backwards speed at 1x. Each foot is on the turf 0.15 s of the 0.5 s cycle, with a short float between steps. The upper body works against the legs: the hips swing 10 degrees each way with the steps while the shoulders turn about 7 degrees the other way (up to 17 degrees of twist between them), the shoulders lean over each planted foot, and the chest pitches forward a little as each step lands. The head stays turned upfield and the face stays level, within 4 degrees.
- **Ball carriage.** The ball sits high at the right collarbone (its centre level with the shoulder joints, 24 cm in front of the chest), nose forward and a little up. The right hand rests on top of it with the fingers across the laces; the left hand cradles it from underneath, palm up, fingers pointing right. The ball and the elbows ride on the torso and trail its bob by about a frame (2 to 3 cm). Every throw and the pitch start from this carriage.
- **Bullet.** Starts on the dropback's carriage with the feet set side-on. Both hands lift the ball off the collarbone together; the left hand lets go at frame 2, as the ball reaches the ear, and points at the target and the left foot takes a short step (0.17 m). The hips open first, the shoulders follow, and the hand releases above and just ahead of the head. The arm finishes across the body by the left knee, wrist turned over, and the back foot pivots on its ball with the heel up.
- **Lob.** The same throw, bigger and slower: the weight sits back, both hands stay on the ball to frame 2, the cock is higher, the step is longer (0.25 m), and the arm comes over the top over frames 5 to 7 (the ball peaks at 22 m/s against the bullet's 32), releasing higher with the palm facing up and out. The eyes lift with the ball, about 10 degrees above level at release.
- **On the run.** Built for `UpperBodyLayer` (#549): in game only Spine and below plays, so all of the turn is in the spine, chest and upper chest (about 70 degrees of coil, released square, 30 degrees through). The hips and legs in the file are a 5 m/s scramble stride for the previews only; the game's run clips replace them.
- **Pitch.** Also upper-body friendly, over the same scramble legs. The right hand pushes the ball off the collarbone out to the right with the thumb turning down, the eyes go to the trailing back, and the left arm lets go and swings out for balance.
- Ball in the right hand in every clip. Left-handed QBs need #632's mirroring.
- Both arms move in every throw and the pitch: the throwing hand travels 0.49 to 0.58 m against the chest and the off hand 0.55 to 0.67 m.
- Checked on every frame: no part of the body mesh passes through another (arms against the torso, the legs and the head; legs against each other), and no joint goes below the turf. Planted feet do not slide: under 0.3 mm a frame in the throws, and in the stride clips the ball of each planted foot moves at exactly the ground speed (2 mm worst case at a touchdown).

## For wiring them into the game

- `qb_dropback` replaces the old square backpedal (0.8 s, 1.8 m/s). `backpedal_clip_base_mps` in `data/players/qb_drop_tuning.tres` is now 3.6 to match, so the clip plays at 1x at 3.6 m/s and the 2.5x cap is only reached at 9 m/s.
- The throws and the pitch begin on the dropback's upper body (same carriage, same hips turn, same head turn), so a cross-fade from the dropback is short and clean. The throws end in a follow-through, not a ready pose: blend out to idle or the dropback.
- The ball sits 0.11 m out from the right palm, along the palm's normal (`PALM_TO_BALL` in `clips_qb.py`), with its long axis pointing forward and slightly up at the carriage. Spawn the ball at the release frame above. A throw that is cancelled before its release frame should blend back to the dropback.
- `qb_throw_on_run` and `qb_pitch_lateral` are meant for `UpperBodyLayer.CLIPS`; the standing throws are full-body move clips.

## How the game plays them (`player_visual.gd`)

- **Which throw.** `throw_clip_for()` picks it when the ball's `throw_aimed` fires: a trick throw (Style held) stays drawn in code; at `throw_on_run_min_mps` (2 m/s) and up, not set in the pocket, `qb_throw_on_run` plays on the upper-body layer over the run clips; otherwise `qb_throw_lob` for a lob and `qb_throw_bullet` for the rest, as full-body move clips (mirrored for a left-hander). A left-hander on the run keeps the coded throw, since the layer clip is not mirrored.
- **Timing.** Each throw clip sits behind an `AnimationNodeTimeSeek` and is scrubbed every frame by `throw_clip_time()`: over the ball's windup (0.26 s set, 0.38 s otherwise) it reaches its release frame just as the ball leaves the hand, with the last 0.1 s before release at the clip's own speed and the lift before it slowed or sped up to fill the rest. After the release it plays on to its end. A cancelled throw drops the clip.
- **What the code still adds.** While a clip draws the throw, `ThrowMotion` rests and `throw_pose()` keeps only the turn toward the target; the clip has its own coil, lean and arm.
- **Pitch.** `qb_pitch_lateral` plays on the upper body when the ball's `lateraled` fires for this body (right-handers), starting two frames before its release frame because the ball is already gone.
- **Pocket movement (#704, Tim's third pass).** In the pocket the QB faces wherever he moves, left, right or upfield, and runs with `qb_pocket_move` without turbo or `qb_scramble_run` with it (the ball tucked in his right arm; see "Where things stand" for the stride and its speed range). Only a run within `pocket_back_window_deg` (30) of straight back, leaned `pocket_back_window_lean_deg` (10) toward his throwing hand and mirrored for a left-hander, keeps him square to the line for the skip drop (`qb_dropback`, at `speed / 3.6`, 0.5x to 2.5x). Turbo turns him to his run any way, back included. Once he faces his run he must come 5 degrees inside the window to square up again, and standing still for `pocket_scramble_hold_s` (0.25 s) squares him up into `qb_pocket_set`. The side-on shuffle clips stay in the files behind `pocket_shuffle_without_turbo`, which is now off. The 65-degree pocket stance turn stays out while the dropback plays, since the clip carries its own body turn.
- **Drop-to-throw plant (still open).** The dropback's feet are mid-stride at any moment and the throws start from a set, side-on stance, so the 0.2 s cross-fade into a standing throw can slide the feet a little. A short plant clip (`qb_drop_set`, about 0.2 s) would fix it if it shows in play.

## What still looks rough

- Hand-keyed, so stiffer than motion capture, with simple fingers.
- The dropback has a short float between steps so the long 0.9 m steps do not cross the thighs through each other; at full speed it reads as a bounding drop.
- The pitch is one-handed. A two-handed shovel or a basketball-style pitch would need its own clip.
- The trailing right foot of the dropback is on the turf only 0.1 s (frames 10 to 12): its leg is at full stretch behind the hips, so it reaches the turf a little after the stride timing asks. Moving its line forward to fix that brings back thigh overlaps; a hip drop on that step would be the next thing to try.
- The previews show a stand-in ball parented to the hand; it is not in the exported files.

## Scramble rework (animation pass, after Tim's playtest)

- `qb_scramble_run` (22 frames, looping, made for 6 m/s): once he leaves the pocket on turbo he is a runner. Long strides with a clear flight between them, a forward lean, the ball tucked low in the right arm at the ribs and the left arm pumping; the shoulders turn against the hips and the eyes stay a little upfield. This replaces the ball-by-the-ear run, which read as a fast pocket shuffle.
- The stride is slower: under 3 steps a second at the clip's speed, and `scramble_max_scale` drops from 1.35 to 1.15 so turbo no longer spins his feet.
- Built in Tim's live Blender through the Blender MCP (scene `QBThrows_704`), poses in `clips_qb.py` (`qb_scramble_run`, `TUCK_*`, `PUMP_*`). Hand-keyed; no library clip and no AI tool.

## Throw on the run rework (animation pass)

- `qb_throw_on_run` (16 frames, release at frame 8, was 12 and 5): he now gathers the ball into both hands at his chest, lifts it by the ear while the shoulders coil back and the off arm reaches at the target, then whips through and finishes across his body. The old clip went from carry to release in five frames, which read as a stiff sling.
- Still an upper-body clip for `UpperBodyLayer`: the legs in the file are the scramble stride for previews only. `THROW_CLIP_RELEASE_S` in `player_visual.gd` follows the new release frame, and the game still fits the frames before the release to the windup.

## Set and standing throws (animation pass)

- The throwing base is wider: the feet in `qb_pocket_set`, `qb_throw_bullet` and `qb_throw_lob` stand further apart (`SET_L_BALL`, `SET_R_BALL`) and the front foot steps further toward the target, so he throws off a planted, spread base.
- `qb_pocket_set` is less rigid: his weight rocks between the front and back foot once a loop and the shoulders answer the hips, on top of the light bounce.

## Throw plant (animation pass)

- `qb_throw_plant` (16 frames, release at frame 8): the legs under a throw on the run. Out of his stride the right foot lands and brakes as the hips sink and open, the left foot steps at the target and lands at frame 6, he throws over it, then the right leg swings through and he is running again. Its upper body is the throw on the run's (`throw_on_run_tracks()`), and in game `UpperBodyLayer` still plays `qb_throw_on_run` over it.
- Gameplay: `throw_plant_speed_share` (0.3) and `throw_plant_after_s` (0.12) in `data/players/movement_tuning.tres`. A thrower keeps that share of his speed through the windup and for that long after the release. A share of 1 turns the plant off and the legs go back to running through the throw.
- Exported with the headless Blender from `clips_qb.py` while the live session was down, then baked and exported again in Tim's live Blender through the Blender MCP (scene `AnimPass_717`): the keyframe data is identical, so the committed file was kept. Hand-keyed; no library clip and no AI tool.

## Tucked ball in the scramble (animation pass)

- Playtest bug, reported twice: in the scramble the ball was not in his hand or his arm, it floated at his hip. Three causes, found by capturing a real match (human QB, turbo scramble) instead of a clip preview:
  - The tuck pose was authored in the chest's rest frame and the run's forward lean swung the forearm down, so the wrist sat at hip height with the hand open in front.
  - The held ball was drawn on the hand once a physics tick while the pose changes every rendered frame.
  - The ball's model is a child of the `Ball` node, which is drawn between physics ticks, so a model placed against the tick's own transform is drawn up to a tick behind the hand (0.18 m at a full scramble).
- `Ball` now redraws the held ball every rendered frame from the interpolated body and places the model against its own interpolated transform (`_place_held_mesh`). This fixes every carrier, not only the QB.
- While `PlayerVisual.is_ball_tucked()` (the scramble run) the ball lies along the forearm, between the arm and the ribs (`carry_tuck_nose_in_m`, `carry_tuck_in_m` in `ball_tuning.gd`).
- `qb_scramble_run` tuck re-posed (`TUCK_R*`) in the live Blender session with a ball in view: forearm along the outside of the ball at the low ribs, elbow back, flat hand capping the nose.
- Known: the model's fingers are not skinned to the finger bones, so the hand stays flat whatever the finger keys say. Wrapping the fingers needs a model fix, not a clip.

## Where things stand (review fixes, PR 717)

**Two-hand hold (Tim's playtest note, with photos of a real quarterback's two-hand hold).** The drop, the set, the pocket move, the shuffles and the start of every throw now hold the ball the same way: at the upper chest just below the throwing shoulder, close to the body, nose up and a little forward, a flat palm on each side of the ball with the fingers up along it and both elbows bent and down. Before this the ball sat by the ear on the right hand's fingertips with the left hand under it, which read as carrying a tray.
- Clips: `CARRY_*` and `POCKET_*` in `clips_qb.py`. `wrist_for()` puts each wrist where its palm touches the ball.
- Game: `Ball` draws the held ball against the throwing hand's palm (`carry_palm_along_m`, `carry_palm_out_m`, `carry_hold_twist_deg` in `ball_tuning.gd`) while `PlayerVisual.is_ball_in_palms()`, turning with the hand, so it stays between the palms whatever the body does. A change of grip (palms, tuck, the plain carry) blends over `carry_grip_blend_s`.
- The model's fingers are still not skinned, so the hands are flat on the ball, not wrapped round it.

**Throw plant.** `qb_throw_plant` is re-timed to the game's real windup: a gather hop with no foot down for frames 0 to 3, the right foot lands toes-out at 4 and holds to 9, the left lands at 7 and holds to 14, release at 8, and the right swings through and lands at 14. Its feet are keyed for 3 m/s, the plant pace of a turbo run.
- `FootLock` (`scripts/player/foot_lock.gd`, `data/players/foot_lock_tuning.tres`) pins a planted foot to the turf while this clip plays: when a toe comes down under `contact_height_m` and he is slower than `max_lock_speed_mps`, the foot stays on that spot (a two-bone leg solve that keeps the clip's knee side) until the clip lifts it, then eases back to the clip. So the feet hold whatever speed he brakes from.
- `throw_plant_after_s` is 0.2 (was 0.12), so he keeps the plant pace until the front foot lifts.
- Measured in a captured match (human QB, throw from a full turbo run): before, the planted toes travelled 0.85 m (right) and 0.62 m (left) along the turf; now a locked foot moves 0 mm.

**Turbo scramble.** `qb_scramble_run` is the same 22-frame bounding stride made for 9 m/s (was 6): each foot is down for 0.1 s and 0.9 m, with a longer flight. `scramble_clip_base_mps` is 9 and `scramble_max_scale` 1.32 in `data/players/qb_drop_tuning.tres`, with `scramble_min_scale` 0.4, so the feet match the ground from 3.6 to 11.9 m/s, which covers every turbo speed and most of the run-up to it. Cadence at a 10.6 m/s run is 3.2 steps a second.

**Rebuilt.** Every QB clip was baked and exported again from `clips_qb.py` in the live session (scene `AnimPass_717`), so the files match the script: `qb_pitch_lateral` and the two shuffles had drifted (the shuffles are 12 frames, like the drop they share steps with).
