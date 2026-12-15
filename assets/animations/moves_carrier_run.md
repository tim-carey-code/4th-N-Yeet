# Move clips, batch 7: ball carrier run and turn in place (issue #752)

Hand-keyed on `base_player.glb`'s skeleton with `tools/blender/moves/clips_carrier_run.py`. Built headless with Blender 5.3.0 Flatpak (`--sheet --strict`, zero `motion_qa` issues). No library clip and no AI tool was used, so there is nothing to log in `art/prompts/`.

Rebuild:

```
blender --background --python tools/blender/moves/build.py -- \
  assets/characters/base_player.glb /tmp/moves_out \
  --clips carrier_idle,carrier_jog,carrier_sprint,turn_in_place_left_90,turn_in_place_right_90 --sheet --strict
```

| File | Action | Length | Loop | What happens |
| --- | --- | --- | --- | --- |
| `carrier_idle.glb` | `CarrierIdle` | 1.5 s | yes | athletic ready stance, ball tucked high and tight in the right arm, staggered planted feet |
| `carrier_jog.glb` | `CarrierJog` | 22 f | yes | full-body jog at `jog_speed_mps`, moderate forward lean, ball tucked in the right arm, left arm swinging from the shoulder (`JOG_FREE_ARM`, #762) |
| `carrier_sprint.glb` | `CarrierSprint` | 20 f | yes | full-body sprint at `sprint_speed_mps`, deeper forward lean, driving stride, ball pinned high and tight, free arm driving from chest height in front to past the hip behind, elbow bent near 90 degrees (`SPRINT_FREE_ARM`, #762) |
| `turn_in_place_left_90.glb` | `TurnInPlaceLeft90` | 12 f | no | in-place left pivot step while slower than `RUN_START_FROM_MPS` |
| `turn_in_place_right_90.glb` | `TurnInPlaceRight90` | 12 f | no | in-place right pivot step keeping the right-arm ball tuck and `carrier_idle` stance |

## Wired in

- `CarrierRunClips` (`scripts/player/carrier_run_clips.gd`) tracks the carrier locomotion blend and turn-in-place state; `PlayerVisual` drives it.
- `PlayerVisual._build_tree()` adds a second `AnimationNodeBlendSpace1D` (`carrier_locomotion`) at the same speed points as `locomotion`, blended with `locomotion` through `locomotion_blend` by `held_ball() != null` eased over `0.12` s so catches and handoffs do not pop.
- `time_scale` sits downstream of `locomotion_blend` so stride-matched playback rate applies equally to both blend spaces, and `_step_anim_events()` resolves gait clip lengths from the carrier clips while carrying the ball.
- `turn_in_place_left_90` and `turn_in_place_right_90` trigger from `_yaw_rate()` while slower than `RUN_START_FROM_MPS`, scaled to the turn rate.
- Left-handed carriers mirror the carrier clips at runtime via `ball_hand = true`; missing carrier clips fall back cleanly to the plain locomotion clips.

## Free arm (#762)

Tim's playtest (2026-12-15): the off-ball arm looked silly. The old swing (`clips_qb.PUMP_*`) reached the hand 0.44 m from the shoulder, almost straight out in front at chest height, and hung it by the side at the back, so the arm punched forward each stride. The jog and sprint now swing it from the shoulder with the elbow held near 90 degrees: the hand comes up in front of the chest close to the body and goes back past the hip with the elbow up behind. Numbers in `clips_carrier_run.py` (`JOG_FREE_ARM`, `SPRINT_FREE_ARM`). Left-handed carriers get it on the right arm through the runtime mirror.

The rebuild for #762 also picks up `sprint_speed_mps` 6.6 (changed from 5.8 by #759 / PR 776), so `carrier_sprint`'s planted feet now sweep at 6.6 m/s, the speed of its blend point in the carrier run blend space.
