# Move clips, batch 8: carrier moves and trucked fall (issue #753)

Hand-keyed on `base_player.glb`'s skeleton with `tools/blender/moves/clips_carrier_moves.py`. Built headless with Blender 5.3.0 Flatpak (`--sheet --strict`, zero `motion_qa` issues). No library clip and no AI tool was used, so there is nothing to log in `art/prompts/`.

Rebuild:

```
blender --background --python tools/blender/moves/build.py -- \
  assets/characters/base_player.glb /tmp/moves_out \
  --clips truck_shoulder,juke_hop_left,juke_hop_right,head_fake_left,head_fake_right,trucked_fall --sheet --strict
```

| File | Action | Length | Loop | What happens |
| --- | --- | --- | --- | --- |
| `truck_shoulder.glb` | `TruckShoulder` | `truck_duration_s` (0.45 s) | no | carrier drops pads low and drives the lead shoulder through contact, ball tucked right |
| `juke_hop_left.glb` | `JukeHopLeft` | `juke_hop_s` (0.32 s) | no | quick crouch and tucked lateral hop left without baked vertical hip lift, ball tucked right |
| `juke_hop_right.glb` | `JukeHopRight` | `juke_hop_s` (0.32 s) | no | quick crouch and tucked lateral hop right without baked vertical hip lift, ball tucked right |
| `head_fake_left.glb` | `HeadFakeLeft` | `head_fake_s` (0.42 s) | no | jab and head/shoulder sell right (`head_fake_share`) then snap cut left, ball tucked right |
| `head_fake_right.glb` | `HeadFakeRight` | `head_fake_s` (0.42 s) | no | jab and head/shoulder sell left (`head_fake_share`) then snap cut right, ball tucked right |
| `trucked_fall.glb` | `TruckedFall` | 18 f (0.6 s) | no | defender blasted backward onto his back, ending on `get_up` frame 0 (`down_pose`) |

## Wired in

- `CarrierMoveClips` (`scripts/player/carrier_move_clips.gd`) selects the juke clip by `JukeVariant` (`SIDE_STEP`, `SIDE_HOP`, `HEAD_FAKE`) and tracks the `trucked_fall` -> `get_up` knockdown lifecycle.
- `PlayerVisual` plays `truck_shoulder` for `CarrierMoves.State.TRUCK`, `juke_hop_*` / `head_fake_*` for `CarrierMoves.State.JUKE`, and `trucked_fall` -> `get_up` when `Tackle.move_beat_tackle` fires with `CarrierMoves.State.TRUCK`.
- During `juke_hop_left` / `juke_hop_right`, `PlayerVisual._write_transform()` preserves `CarrierMotion`'s vertical `juke_hop_lift_m` shift while suppressing the coded bone pose.
- Juke feet (#762): the game slides the body sideways at 6.4 m/s for `juke_duration_s` while the hop and head fake play, so their feet come from `foot_track.py` and sweep under the body instead of standing still in the clip. Before, a planted foot skated 0.25 m (hop) to 2.6 m (head fake). The hop now pushes off both feet at frame 1, stays up through the side-step and lands at 8; the head fake jabs the fake-side foot at 1 and pushes off it, bounds the cut foot out at 5, and runs on.
- Left-handed carriers mirror `truck_shoulder`, `juke_hop_*`, and `head_fake_*` via `ball_hand = true` (and `opposite` for L/R). Missing clips fall back cleanly to the coded poses / `big_hit_react`.
