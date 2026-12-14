# Upper-body animation layer (#549)

An authored clip plays on the spine, arms and head while the run clips keep the hips and legs. Today it plays the catch hands (`assets/animations/catch_hands.glb`), the QB's throw on the run and his option pitch (#704, `assets/animations/moves_qb.md`). A time-seek node (`upper_seek`) sits between the one-shot and the clips: a throw clip is scrubbed to the ball's windup so its release frame lands as the ball leaves the hand; with no seek request a clip just plays. `play_upper_body(name, play_s)` takes an optional hold time for such a scrubbed clip.

## How it works
- `PlayerVisual._build_tree()` ends with a filtered `AnimationNodeOneShot` named `upper_body`. Input 0 is the run, stance and tackle result; input 1 is a clip selector (`upper_clip`) with one input per layer clip.
- The filter is the `root_bone` subtree from `data/players/upper_body_tuning.tres` (`Spine` and everything below it). Hips and legs are never in it, so they keep the locomotion clip at any speed. Works for 7v7 and 11v11 (nothing is per-team).
- Layer clips are retargeted at load time from `Skeleton3D:<Bone>` to the model's own skeleton path, like the stance clip.
- Code poses (`CarrierMotion`, `ThrowMotion`, stance and dropback poses) are written after the tree in `mixer_applied`, so they still win over the layer on the bones they touch.

## Catch hands
`PlayerVisual._step_upper_body` watches `controller.incoming_ball`. Once per pass, when the ball is within `catch_contact_s` of landing and lands within `catch_trigger_radius_m` of the body, it plays `catch_hands` so the hands meet the ball at the clip's contact moment. It does not start during a wall catch, a dive or a tackle clip. All three numbers are guesses, tuned by feel in `data/players/upper_body_tuning.tres`.

## Adding a clip (throw, stiff arm)
1. Put the armature-only `.glb` in `assets/animations/` (tracks on `Skeleton3D:<Bone>`), as the batch-2 clips are.
2. Add an entry to `UpperBodyLayer.CLIPS` (layer clip name, file, the clip's name inside it).
3. Call `PlayerVisual.play_upper_body(&"name")` at the moment the move starts, from the existing hook (`_on_throw_started`, the stiff-arm start in `CarrierMotion`, ...). Put its trigger numbers in `UpperBodyTuning`.
4. Read `PlayerVisual.upper_body.active_clip()` to know whether the arms are busy. The catch reach IK (#553, `docs/catch-reach-ik.md`) reads it to know when the arms are free.

A clip that owns the whole body (a juke or spin) is not a layer clip; it goes in the main tree.
