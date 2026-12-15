# Move clips, batch 11: wall and fence bounce reactions (issue #756)

Hand-keyed on `base_player.glb`'s skeleton with `tools/blender/moves/clips_wall_react.py`
(Blender 5.3.1 headless, `build.py --strict --sheet`, zero `motion_qa` issues). No
library clip and no AI tool was used, so there is nothing to log in `art/prompts/`.

Rebuild:

```
blender --background --python tools/blender/moves/build.py -- \
  assets/characters/base_player.glb /tmp/moves_out \
  --clips wall_bounce_react,wall_bounce_react_right,fence_bounce_react,fence_bounce_react_right --sheet --strict
```

| File | Action | Length | Loop | What happens |
| --- | --- | --- | --- | --- |
| `wall_bounce_react.glb` | `WallBounceReact` | `wall_react_tuning.duration_s` (0.45 s, 14 f) | no | hard-wall hit from the left: pads fold into the wall, knees give, free left hand braces, ball tucked right, push back to the ready stance |
| `wall_bounce_react_right.glb` | `WallBounceReactRight` | same | no | the same fold for a wall on the right, ball still tucked right (wall-side) |
| `fence_bounce_react.glb` | `FenceBounceReact` | same | no | chain-link hit from the left: a short give, then the torso whips away and the free arm flies out, ball tucked right |
| `fence_bounce_react_right.glb` | `FenceBounceReactRight` | same | no | the same whip for a fence on the right, ball still tucked right |

Every clip starts and ends on the same planted ready stance. Both feet stay flat on
the turf for the whole clip, so there is no swing foot to fold toward the shin and no
planted-foot slide (motion QA `foot_slide` passes). The ball stays clamped in the
right arm in the authored clips.

## Side and hand choice

The authored clips are for a wall on the character's **left** (body +X, the
front-left hit); `_right` is the mirror-side body action. `WallBounceClip.clip_for()`
picks the source side and `PlayerVisual` mirrors every `ball_hand` clip for a
left-handed carrier. Because the full-clip mirror swaps **both** the wall side and
the ball arm, a left-handed carrier starts from the opposite authored side:

| Carrier | Wall on left | Wall on right |
| --- | --- | --- |
| right-handed | `wall_bounce_react` (ball right) | `wall_bounce_react_right` (ball right) |
| left-handed | `wall_bounce_react_right` mirrored (ball left) | `wall_bounce_react` mirrored (ball left) |

## Wired in

`PlayerVisual` registers all four clips as `MOVE_CLIPS` one-shots with
`ball_hand = true` and plays the chosen clip from `_on_wall_impact()` for
`wall_impact` at or above `min_impact_mps`. Playback is fitted to
`wall_react.duration_s`, and the coded `WallReactPose` stays as the fallback when
a clip is missing (and for impacts below `min_impact_mps`). Wall run, wall
kick-off and wall catch code are unchanged.

The clip plays only while the body is nearly stopped: the body's real planar
speed (`Vector2(velocity.x, velocity.z).length()`, not `get_speed()`, which stays
high while pushing into a wall) must be at or below
`wall_react_tuning.clip_max_speed_mps` (1.5 m/s), checked at the impact and every
frame. Above it the body is still moving and the planted feet would skate, so the
coded pose draws the reaction instead.
