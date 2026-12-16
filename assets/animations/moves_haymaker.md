# Move clips, batch 14: Haymaker (grab fight, toss, swat, press)

Hand-keyed on `base_player.glb`'s skeleton with `tools/blender/moves/clips_haymaker.py`. Built headless with Blender 5.3.1 (`--sheet --strict`, zero `motion_qa` issues; `thrown_player_carrier` is joint-limit exempt like the other airborne falls). No library clip and no AI tool was used, so there is nothing to log in `art/prompts/`.

Rebuild:

```
blender --background --python tools/blender/moves/build.py -- \
  assets/characters/base_player.glb /tmp/moves_out --sheet --strict --clips \
  grab_struggle_carrier,grab_hold_defender,break_free_carrier,break_free_defender,pitch_lateral_grabbed,pitch_lateral_grabbed_left,catch_lateral,catch_juggle,throw_player_defender,thrown_player_carrier,swat_one_hand,press_jam_defender,press_jam_receiver
```

Pairs are authored with each player at his own origin facing -Y, the defender `tackle_anchor_distance_m` (0.75 m) in front of the carrier. "Layer" is the animation layer the game plays it on.

| File | Action | Length | Loop | Layer | What happens |
| --- | --- | --- | --- | --- | --- |
| `grab_struggle_carrier.glb` | `GrabStruggleCarrier` | 0.533 s | yes | full | held from the front: hunched, ball clamped, free arm shoving, hips snapping, feet chopping. Plays while the mash window is open |
| `grab_hold_defender.glb` | `GrabHoldDefender` | 0.533 s | yes | full | the tackler's side: arms locked round the waist, grip squeezing on each heave |
| `break_free_carrier.glb` | `BreakFreeCarrier` | 0.4 s | no | full | coils then bursts out, free arm sweeping wide (frame 6), ends on a run lean |
| `break_free_defender.glb` | `BreakFreeDefender` | 0.5 s | no | full | grip ripped open, knocked back (frame 6), staggers, hand to the turf, gathers |
| `pitch_lateral_grabbed.glb` | `PitchLateralGrabbed` | 0.6 s | no | upper | underhand flick of the ball hand to the right while held, release on frame 9 |
| `pitch_lateral_grabbed_left.glb` | `PitchLateralGrabbedLeft` | 0.6 s | no | upper | the same, mirrored, for a pitch to the left |
| `catch_lateral.glb` | `CatchLateral` | 0.6 s | no | upper | low cupped catch on the move, ball contact on frame 10, tucked on 18 |
| `catch_juggle.glb` | `CatchJuggle` | 0.867 s | no | upper | a deflected ball: tips off the fingers (5), claws after it (10), second slap (18), clamped (26) |
| `throw_player_defender.glb` | `ThrowPlayerDefender` | 0.833 s | no | full | sinks, hoists the carrier overhead (9), winds up (12), heaves (16), release on frame 18, flexes |
| `thrown_player_carrier.glb` | `ThrownPlayerCarrier` | 1.133 s | no | full | hoisted flat (9), released (18), a full back flip, lands on his back (32); ends on the get_up start pose |
| `swat_one_hand.glb` | `SwatOneHand` | 0.4 s | no | full | sets, hops, right arm slaps across the lane (frame 6), lands. Mirror it for a left-hand swat |
| `press_jam_defender.glb` | `PressJamDefender` | 0.5 s | no | full | staggered press stance, both hands jam the chest (frame 5), drives, resets |
| `press_jam_receiver.glb` | `PressJamReceiver` | 0.533 s | no | full | jolted back and head snapped (5), skids (8), swims the right arm over (11), drives off the line |

Pair sync: `throw_player_defender` release (frame 18) and `thrown_player_carrier` release (frame 18) line up; start both together. `grab_struggle_carrier` and `grab_hold_defender` loop together. Reused as they are (nothing new needed): `tackle_wrap_*`, `recover_scoop` (loose ball), `swat_leap` (jumping swat), `qb_pitch_lateral` (free pitch).

Not wired in yet: these are animation files only. The gameplay threads pick the clips up.
