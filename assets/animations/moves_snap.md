# Every-snap clips (issue #730)

Hand-keyed on the base_player rig by `tools/blender/moves/clips_snap.py`. No mocap or library clips.

| File | Clip | Length | Loops | Plays |
| --- | --- | --- | --- | --- |
| `stance_two_point.glb` | `StanceTwoPoint` | 1.5 s | yes | WR, DB, LB, RB before the snap |
| `stance_under_center.glb` | `StanceUnderCenter` | 1.5 s | yes | the QB before the snap |
| `stance_start_three_point.glb` | `StanceStartThreePoint` | 0.4 s | no | first two steps out of the three-point stance |
| `stance_start_two_point.glb` | `StanceStartTwoPoint` | 0.4 s | no | first two steps out of the two-point stance |
| `qb_drop_set.glb` | `QBDropSet` | 0.2 s | no | the plant at the end of the drop, into the pocket set |

- The starts begin on their stance's own first pose and are cut to without a blend, so the front foot does not slide. A backpedal takes the ordinary run start.
- The coded two-point and under-center poses (`StanceMotion`) stay as the fallback for a model without the clips.
- Blocker hands are not a clip change: `BlockHands` re-aims the blocker's arms onto the defender's chest at whatever distance the two stand. Numbers: `lockup_hand_*` in `data/players/player_visual_tuning.tres`.
- The QB under center still shows in shotgun too, as the coded pose did. A shotgun stance comes with the snap work (#716).
