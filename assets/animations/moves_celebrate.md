# Move clips, batch 3: touchdown celebrations and open-field taunts (issue #738)

Hand-keyed on `base_player.glb`'s skeleton with the batch 2 pipeline (`docs/tools/animation-workflow.md`). Poses are numbers in `tools/blender/moves/clips_celebrate.py`. Built headless with Blender 5.3.1 (`build.py --strict --sheet`); this batch was checked on the frame sheets (`docs/tools/clip-critique.md`) instead of a live Blender pass -- no Blender MCP was available to this agent, so Tim should scrub the `Sheet_*` scenes before merge (see the PR). No library clip and no AI tool was used, so there is nothing to log in `art/prompts/`.

Every timing the game also uses is read from data with `tuning.py`, never copied: `celebration_s`, `spike_pitch_deg`, `spike_drop_m`, `spike_release_s` (added to `FlairTuning`, 0.9 -- ball.gd reads the same number in Phase B), `backflip_hop_m` + `gravity_mps2` (air time 0.6 s), `high_step_bob_m`, `chest_thump_pitch_deg`, `ball_spin_turns`, `arcade_pose_lean_deg` / `roll_deg`, `taunt_duration_s`, `top_speed_mps` x (1 - `taunt_speed_cost`) = 6.8 m/s for the high step's foot sweep.

```
blender --background --python tools/blender/moves/build.py -- \
  assets/characters/base_player.glb /tmp/anim3 \
  --clips celebrate_spike,celebrate_backflip,celebrate_arcade_pose,taunt_high_step,taunt_chest_thump,taunt_ball_spin \
  --strict --sheet
```

| File | Action | Length | Loop | Layer | Key frames (30 fps, from 0) |
| --- | --- | --- | --- | --- | --- |
| `celebrate_spike.glb` | `CelebrateSpike` | 2.0 s | no | full | step lands 12, windup 21, release 27 (= `spike_release_s`), follow-through 30, flex 48, holds to 60 |
| `celebrate_backflip.glb` | `CelebrateBackflip` | 2.0 s | no | full | takeoff 12, peak 21, land 30, arms up 47, holds to 60 |
| `celebrate_arcade_pose.glb` | `CelebrateArcadePose` | 2.0 s | no | full | hit 12, breath 30, release 48, stand 60 |
| `taunt_high_step.glb` | `TauntHighStep` | 0.4 s | yes | full | left contact 0, right contact 6, 12 = 0 (exact loop seam) |
| `taunt_chest_thump.glb` | `TauntChestThump` | 0.6 s | no | upper | thump 1 at 5, thump 2 at 14, ends in the run carry |
| `taunt_ball_spin.glb` | `TauntBallSpin` | 0.6 s | no | upper | palm out 5, back 15, ends in the run carry |

## How they move

- Spike: the left foot steps forward (heel rolls up on the spot first, so the ball of the foot never slides), the ball arm cocks out to the side and up (never through the shoulder -- the IK cannot solve through it), then the slam resamples a bowed arc by arc length into even keys: the whip is real but no single frame swings the arm more than motion QA allows. The back heel rises on the spot through the lunge (`foot()` pivots about the ball) and comes back down for the flex. The ball leaves the open hand at the release mark (`r_fingers` 0.3); possession never changes -- Phase B draws the bounce, `ball.gd` reads the same `spike_release_s`. The left arm is the balance arm: it is authored in the body's frame and rides the torso through the slam.
- Backflip: dip, takeoff on the spot (heels up via the same ball pivot), a full tuck flip -- hips pitch down 45 degrees per air key, never wrapped -- landing on the takeoff spot, soak, rise, arms up. Air time is `2 * sqrt(2 * backflip_hop_m / gravity_mps2)` from data. The foot aim tracks the flip (`foot_rot` 50 + 45 * i, one continuous run that lands flat at 360 degrees), which is what keeps the tucked knees folding forwards. The left arm throws in a windmill arc about the shoulder and the pull into the tuck has its own halfway key (plus a quarter key after the takeoff, so the toes do not jump half a metre in one frame). The open legs hang 0.55 m straight below the hips in world space (authored in the body frame), so they pike down under the body instead of trailing behind it, and the descent to the landing spot stays vertical (no skid). The rise routes the ball hand out to the side of the head.
- Arcade pose: both feet hop into the wide stance while the ball arm snaps straight up; the lean back is `arcade_pose_lean_deg` split over hips and chest, the roll is `arcade_pose_roll_deg`. A small breath (+0.01 m at frame 30), then back to a stand. The feet reposition through the air only.
- High step: two steps per 0.4 s loop, the knee punching up to hip height with the shin hanging so the foot sits under the knee, toes pointed down-forward (the strut, not a butt kick -- the independent review's must-fix), the planted foot sweeping back at exactly 6.8 m/s with linear easing (motion QA measures the speed change, not the distance), hips bobbing `high_step_bob_m` per flight. The ball hand is authored in the body frame so it rides the bob: the fist stays at least 0.43 m from the head on every frame, with a visible elbow bend. Frame 12 equals frame 0, so the seam is exact. The game plays 1.5 loops for `taunt_duration_s` and time-scales it by `speed / 6.8` in Phase B.
- Chest thump (upper layer): two lean-back beats (`chest_thump_pitch_deg` split over chest and upper, never `hips_rot` -- the hips belong to the legs layer), the left fist pulling out to (0.26, -0.34, 1.38) over three frames with halfway keys and a half-frame cock pause, banging the pec over two, ball arm in the run carry the whole clip, ending back in the run carry so the upper layer fades out cleanly. The elbow pole points straight out to the side on every key, so the bend plane never rotates.
- Ball spin (upper layer): the ball rolls out of the carry onto an open, upturned palm at chest height; the hand makes small circles while the game turns the ball `ball_spin_turns` times about the vertical (Phase B, `ball.gd`). The palm rolls through palm-in on the way out and back -- `hand_aim` is set on every key, so the wrist never flips upside down. Ends in the run carry.

## QA notes

- `build.py --strict` passes for all six: no foot slide, no pops, no joint limits, exact loop seam on the high step, no new `known_issues`, nothing added to `joint_limit_exempt`.
- Lowest joint stays above the turf in every clip (0.017 to 0.04 m).
- The spike's windup arm reads straight (the target is at the edge of reach); it reads as a thrown-back windup on the sheet. If Tim wants it folded, the windup hand drops about 0.15 m.
- The chest thump's fist-to-pec contact is not checked by motion QA (only two-hand holds are); checked on the front and three-quarter sheets -- the fist sits on the pec, not through it. Worth a closer look in Tim's scrub.

## For wiring them into the game (Phase B, after #737 merges; gameplay-programmer)

- The three celebrations and `taunt_high_step` go into `PlayerVisual.MOVE_CLIPS` with `"ball_hand": true` (`taunt_high_step` also `"loop": true`); the two upper taunts into `UpperBodyLayer.CLIPS` and #737's upper-layer mirroring. The coded `FlairPose` poses stay as the fallback when a clip file is missing.
- Spike ball at the release mark: drawn only, `Ball.holder`/`Ball.state` unchanged, resets on `give_to()` or the next play; the bounce numbers go in `data/`, not code. Teammates without the ball never pick the spike. Ball spin turns the palm-grip ball by `TAU * ball_spin_turns * smoothstep(progress)`.
- `celebration_s` (these clips, 2.0) and `MatchSetup.touchdown_celebration_s` (the match hold) are separate numbers; the match hold was not touched here.
- GIFs of all six for `demos/` come with the Phase B wiring (they need the ball mesh and the in-game layering).

## What still looks rough

- Hand-keyed, so stiffer than motion capture; wrists and fingers are simple poses.
- There is no ball mesh in the previews, so the tuck and the palm are judged from the arm/hand only; the grip fix from #734 will change the carry when these are rebuilt.
- The upper taunts are previewed over rest legs here; in game they play over the running legs (Phase B).
