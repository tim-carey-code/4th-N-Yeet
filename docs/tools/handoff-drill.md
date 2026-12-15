# Handoff drill (issue #759)

Motion QA (`build.py --strict`) checks each clip alone. This drill checks the handoffs between clips in game, at real speeds, and the planted foot at every locomotion speed.

```
godot --headless --path . --fixed-fps 60 res://scenes/tools/handoff_drill.tscn -- \
    [--only run_to_reverse] [--out reports/handoff] [--frames] [--strict]
```

One body on a real field is steered with the commands a CPU body gets. The skeleton is sampled on the AnimationTree's `mixer_applied` signal, after every code pose, so the numbers are what is drawn. `reports/` is ignored by git.

**Handoffs** (`HANDOFFS` in `scripts/tools/handoff/handoff_drill.gd`): idle to run start, run and sprint to stop, 45 and 90 degree cuts, reversal, stop then restart, jog to sprint, sprint to jog. Add one by adding a row of phases.

**Columns of `handoff_summary.csv`**
- `pop_deg`: the biggest one-frame turn of any body bone within 8 frames of the handoff. `base_deg`: the same outside it. `pop_ratio` is their quotient. A handoff is flagged when it turns 12 degrees or more and the ratio is above 2.5.
- `slide_mps`: median ground speed of a toe joint under 3 cm. `steady_stick_*` rows run the body at one stick strength for 4 s and measure the last 2 s; their `bone` column holds the signed value (positive = the foot skates ahead of the body, negative = it treadmills back). Flagged above 0.9 m/s.

Cloud setup: Godot 4.7.2, `git lfs pull`, then `godot --headless --path . --import` once.

## What it found (2026-12-15)

| Finding | Before | After |
| --- | --- | --- |
| Foot skating ahead at 5.0 m/s (the jog and sprint legs blended half and half, out of step) | 2.03 m/s | 0.20 m/s |
| Sprint foot treadmill at 7.8 m/s (the sprint clip's real stride is ~6.6 m/s, not 5.8) | 0.89 m/s | 0.60 m/s |
| Reversal: speed falls 1.6 m/s a frame, so the legs jumped from sprint to jog in one frame | 86 deg, 2.1x | 57 deg, 1.2x |
| 90 degree cut from a jog | 51 deg | 25 deg |

While a stop or cut clip is fading in (0.08 s) the locomotion blend is held, then goes straight to the speed: otherwise a hard stop swapped the sprint legs for jog legs in one frame under the stop clip and doubled the stop pop (review of PR 776). Stop pop over five stride phases: 21 to 27 deg, as on `main`.

Fixes: `sprint_speed_mps` 5.8 to 6.6, `gait_blend_width_mps` 0.3 (new), `blend_slew_mps2` 45 (new), all in `data/players/player_visual_tuning.tres`, all guesses until a playtest.

**Not fixed** (no clip to fix it with): below about 2 m/s the idle and jog legs blend and the foot skates ahead about 1 m/s. A walk clip would fix it. The `slide_mps` of cut and stop rows reads the clip's own body motion, not foot skate: ignore it.
