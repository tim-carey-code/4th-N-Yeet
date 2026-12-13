# Tackle, dive and reaction clips (issue #634)

Hand-keyed on `base_player.glb`'s skeleton with the move clip pipeline (see `moves_batch2.md`). Poses are numbers in `tools/blender/moves/clips_tackles.py`. No library clip and no AI tool was used, so there is nothing to log in `art/prompts/`. Built and exported with Blender 5.3.1 through the Blender MCP.

```
blender --background --python tools/blender/moves/build.py -- \
  assets/characters/base_player.glb /tmp/moves_out \
  --clips tackle_dive_air,tackle_whiff_land,tackle_big_hit_defender,tackle_big_hit_carrier,broken_tackle_stumble [--render]
```

| File | Action | Length | Loop | Key frames (30 fps, from 0) |
| --- | --- | --- | --- | --- |
| `tackle_dive_air.glb` | `TackleDiveAir` | 0.3 s (9 f) | yes | arms claw alternately, left furthest 2, right furthest 7 |
| `tackle_whiff_land.glb` | `TackleWhiffLand` | 0.5 s (15 f) | no | chest hits 4, rebound 5, slide stops 7, hands planted 9, arms straight 11, foot under 13, ready 15 |
| `tackle_big_hit_defender.glb` | `TackleBigHitDefender` | 0.6 s (18 f) | no | gather 3, contact 5, drive through 8, follow through 11, flex 15 |
| `tackle_big_hit_carrier.glb` | `TackleBigHitCarrier` | 0.6 s (18 f) | no | brace 3, contact 5, off his feet 8, back hits 13, settled 18 |
| `broken_tackle_stumble.glb` | `BrokenTackleStumble` | 0.4 s (12 f) | no | left plant 0, shoulder lowest 5, right plant 6, upright 12 |

## For wiring them into the game

- Ball in the right hand in the two carrier clips. Left-handed carriers need #632's mirroring. The defender's hands are empty.
- Big hit: start both clips on the same tick. The defender stands 0.75 m in front of the carrier, facing him (`tackle_anchor_distance_m`), and leads with the right shoulder. Contact is frame 5.
- `tackle_big_hit_carrier` ends on the pose `get_up` starts from. The defender stays on his feet, so the procedural `tackler_big_hit_down` slide should not play over it.
- `tackle_whiff_land` starts on `tackle_dive_air`'s first pose and ends on his feet. The dive loop can be cut at any frame, so blend into the landing over a few frames.
- Both dive clips carry their own lean and height. Skip the procedural `dive_pitch_deg` / `dive_drop_m` pose while they play.
- `broken_tackle_stumble` starts and ends on the same run pose. Its feet churn in place, two steps in 0.4 s.

## What still looks rough

- Hand-keyed, so stiffer than motion capture, with simple wrists and fingers.
- Big hit: checked at the 0.75 m gap, the bodies do not overlap before contact on frame 5. They press into each other by a few centimetres on frames 5, 6 and 10.
- Carrier upper arms and some fingers roll quickly between frames; watch for it at 60 fps once wired in.
- There is no ball mesh in the previews, so the ball arm is judged from the arm only.
