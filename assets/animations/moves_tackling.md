# Move clips, batch 9: tackling and pump fake bite (issue #754)

Hand-keyed on `base_player.glb`'s skeleton with `tools/blender/moves/clips_tackling.py`. Built headless with Blender 5.3.0 Flatpak (`--sheet --strict`, zero `motion_qa` issues). No library clip and no AI tool was used, so there is nothing to log in `art/prompts/`.

Rebuild:

```
blender --background --python tools/blender/moves/build.py -- \
  assets/characters/base_player.glb /tmp/moves_out \
  --clips tackle_lunge_wrap,tackle_lunge_big_hit,tackle_whiff_stumble,tackle_wrap_behind_defender,tackle_wrap_behind_carrier,pump_fake_bite --sheet --strict
```

| File | Action | Length | Loop | What happens |
| --- | --- | --- | --- | --- |
| `tackle_lunge_wrap.glb` | `TackleLungeWrap` | `tackle_lunge_s` (0.32 s) | no | defender gathers low and drives forward with arms opening wide to wrap |
| `tackle_lunge_big_hit.glb` | `TackleLungeBigHit` | `tackle_lunge_s` (0.32 s) | no | defender coils low and enters `tackle_big_hit_defender` frame 0 |
| `tackle_whiff_stumble.glb` | `TackleWhiffStumble` | `missed_tackle_recover_s` (0.45 s) | no | defender over-extends past a missed lunge, catches balance, and recovers |
| `tackle_wrap_behind_defender.glb` | `TackleWrapBehindDefender` | `wrap_clip_s` (1.0833 s) | no | defender wraps around carrier's waist from behind and drives him forward down |
| `tackle_wrap_behind_carrier.glb` | `TackleWrapBehindCarrier` | `wrap_clip_s` (1.0833 s) | no | carrier grabbed from behind, keeps ball tucked right, stumbles forward to turf |
| `pump_fake_bite.glb` | `PumpFakeBite` | `pump_fake_bite_s` (0.5 s) | no | defender bites toward the pump fake and snaps back to ready coverage |

## Wired in

- `TacklingClips` (`scripts/player/tackling_clips.gd`) selects the lunge/whiff clip by `Tackle.Attempt` + `PlayerController.LungePhase`, determines wrap-from-behind by `wrap_behind_dot` (`tackle_motion_tuning.tres`), and tracks `pump_fake_bite` playback.
- `TackleMotion` switches between the front wrap pair and `tackle_wrap_behind_defender` / `tackle_wrap_behind_carrier` at `tackle_resolved` (wall pin keeps the front pair).
- `AIDefenseDriver` emits `defender_bit_pump_fake` and triggers `PlayerVisual.play_pump_fake_bite()` when a defender's `bite_s` increases on a pump fake (no AI/RNG change).
- `PlayerVisual` suppresses the coded `tackle_pose()` (`Action.TACKLE` / `Action.BIG_HIT`) while `tackle_lunge_wrap` or `tackle_lunge_big_hit` plays, keeping the coded pose as fallback if a clip is missing.
