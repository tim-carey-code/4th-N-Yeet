# Move clips, batch 10: ball plays (issue #755)

Hand-keyed on `base_player.glb`'s skeleton with `tools/blender/moves/clips_ball_plays.py`. Built headless with Blender 5.3.1 (`--sheet --strict`, zero `motion_qa` issues). No library clip and no AI tool was used, so there is nothing to log in `art/prompts/`.

Rebuild:

```
blender --background --python tools/blender/moves/build.py -- \
  assets/characters/base_player.glb /tmp/moves_out \
  --clips qb_handoff,rb_take_handoff,qb_pump_fake,catch_over_shoulder,catch_high,drop_react,recover_scoop,recover_fall_on --sheet --strict
```

| File | Action | Length | Layer | What happens |
| --- | --- | --- | --- | --- |
| `qb_handoff.glb` | `QBHandoff` | 12 f | upper | gathers at the belt, gives to the back (release f4), hands come back |
| `rb_take_handoff.glb` | `RBTakeHandoff` | 12 f | upper | pocket at the belly, clamps the ball (f4), brings it to the tuck |
| `qb_pump_fake.glb` | `QBPumpFake` | `pump_fake_s` | upper | arm comes over the top, stops short, back to the pocket |
| `catch_over_shoulder.glb` | `CatchOverShoulder` | 0.45 s | upper | looks back and takes the ball over the shoulder (f6), tucks |
| `catch_high.glb` | `CatchHigh` | 0.45 s | upper | both arms up, takes it above the head (f6), pulls it down |
| `drop_react.glb` | `DropReact` | 15 f | upper | hands spring apart, looks down, hands to helmet |
| `recover_scoop.glb` | `RecoverScoop` | 12 f | full body | drops on the run, sweeps the ball up (f5), tucks |
| `recover_fall_on.glb` | `RecoverFallOn` | 24 f | full body | falls on the ball (f10), curls around it, ends prone for `get_up_prone` |

## Wired in

- `BallPlayClips` (`scripts/player/ball_play_clips.gd`) holds the decisions: which catch clip, scoop or fall-on, and the recovery timeline. Numbers are in `data/players/ball_play_tuning.tres` (all GUESS).
- `Ball.hand_off` plays the give and the take and moves the ball across at the release frame. `LiveBallPort.hand_to` uses it, so a shotgun or pistol run hands off only after the QB has the snap.
- `Ball.pump_fake` plays `qb_pump_fake`. A real windup cuts it off.
- A catch uses `catch_over_shoulder` when the receiver is in stride under the ball, `catch_high` when the ball is at `high_catch_height_m` or above, and `catch_hands` otherwise.
- An incomplete pass the target reached for plays `drop_react`.
- A fumble recovery plays `recover_scoop` above `scoop_min_speed_mps`, else `recover_fall_on` then `get_up_prone`. It is visual only and is cancelled by a tackle, a dive or running faster than `recover_cancel_speed_mps`.
- Left-handed players get mirrored copies (`ball_hand`). Missing clips fall back to what played before.
