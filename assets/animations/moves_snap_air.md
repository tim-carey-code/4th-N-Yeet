# Move clips, batch 4: snap and air (issue #739)

Hand-keyed on `base_player.glb`'s skeleton with the batch 2 pipeline (see `moves_batch2.md`). Poses are numbers in `tools/blender/moves/clips_snap_air.py`. Built headless with Blender 5.3.1. No library clip and no AI tool was used, so there is nothing to log in `art/prompts/`.

Rebuild:

```
blender --background --python tools/blender/moves/build.py -- \
  assets/characters/base_player.glb /tmp/moves_out \
  --clips center_stance,center_snap,qb_shotgun_stance,qb_catch_snap,jump_air,swat_leap,land_run,land_stand --sheet --strict
```

| File | Action | Length | Loop | What happens |
| --- | --- | --- | --- | --- |
| `center_stance.glb` | `CenterStance` | 1.5 s | yes | square over the ball, right hand on it, left forearm over the left thigh |
| `center_snap.glb` | `CenterSnap` | 10 f | no | ball leaves the hand on frame 3, both feet step, ends on the pass-block pose |
| `qb_shotgun_stance.glb` | `QBShotgunStance` | 1.5 s | yes | feet under the hips, hands out as a target |
| `qb_catch_snap.glb` | `QBCatchSnap` | 15 f | no | upper body only: hands reach, catch on frame 9, ball to the ready hold |
| `jump_air.glb` | `JumpAir` | one standing jump | no | knees come up and drop again for the landing |
| `swat_leap.glb` | `SwatLeap` | one standing jump | no | both arms up, the right one swats down on frame 7 |
| `land_run.glb` | `LandRun` | 8 f | no | the left foot plants and sweeps back at sprint speed, the right comes through |
| `land_stand.glb` | `LandStand` | 9 f | no | both feet absorb and the body rises |

## Wired in

- `SnapAirClips` (`scripts/player/snap_air_clips.gd`) picks the clip and its speed; `PlayerVisual` plays it.
- The center (`C`) takes `center_stance` and the QB `qb_shotgun_stance` (`stance_tuning.tres`). The under-center stance stays in the game for later.
- At the snap the center cuts to `center_snap`. The QB plays `qb_catch_snap` over his legs, at the speed that closes his hands as the ball arrives (`ball_tuning.tres` snap values).
- The ball is drawn on the turf, in the center's hand to frame 3, then in a low spiral to the QB's palm. This is looks only: the QB holds the ball in the rules from the line-up, as before. A handoff, throw or pitch ends the drawing at once.
- The CPU toss timer starts at the catch.
- `jump_air` and `swat_leap` are scrubbed so they end on touchdown (0.5x to 2x). Off a wall, `jump_air` starts at its apex after the kick-off clip.
- Landing: `land_run` at `land_stand_max_mps` (1.5 m/s) and faster, else `land_stand`. The stick drops either after 60% of it. A hurdle, dive or tackle lands its own way.
- Left-handed: the QB catch clip is right-handed, so a left-handed QB gets the ball flight without it.

## Where it differs from the plan

- `center_snap`'s steps end back on the pass-block base, because the clip has to end on the lockup pose.
- `land_run` ends left foot forward, because the planted foot has to sweep back.
- `land_stand` keeps the feet planted rather than moving them to the athletic stance.

## What to look at when playing

- A handoff can happen before the snap reaches the QB (shotgun and pistol runs), and then the ball jumps from the turf to the back.
- The QB's chest during the catch over the drop-back legs.
