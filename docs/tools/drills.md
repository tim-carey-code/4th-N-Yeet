# Drills and the telemetry logger (issue #616)

Scripted drills that run headless and write the same numbers the F3 panel
shows (both read through `TelemetrySampler`). No gameplay code changes.

## Run it

One command runs every drill on both arenas at three rating levels:

```
godot --headless --path . --fixed-fps 60 res://scenes/tools/drills.tscn -- --suite all --arena both --out reports/drills
```

`--fixed-fps 60` makes every frame exactly 1/60 s and runs as fast as the
machine allows, so numbers do not depend on machine speed. The full suite takes
about 16 seconds. Options after `--`:

| Option | Meaning |
| --- | --- |
| `--suite all` | every drill (default) |
| `--drill cut_90` | one drill |
| `--arena 7v7\|11v11\|both` | which field (default both) |
| `--preset low\|mid\|high\|all` | rating level (default all) |
| `--reps N` | reps per arena and preset (default 3) |
| `--seed N` | base seed (default 1); rep r uses seed + r - 1 |
| `--trace` | also write `<drill>_trace.csv`, one row per frame |
| `--out <folder>` | project-relative or absolute (default `reports/drills`, ignored by git) |

Exit code 0 on success, 1 on bad options or a drill that never reached its end
condition. The same args give byte-identical files. If the scripts fail to
parse, Godot prints the errors and the run does not finish: check the log.

How it works: for each rep the runner builds a fresh field from the arena,
spawns the drill's bodies with `human_controlled = false`, and sets their
command fields (`move_command`, `turbo_command`, ...) on the frames the drill
timeline says, the same door the AI uses. Everything happens in real physics
frames; never step a body by hand in a loop (`move_and_slide()` uses the
engine's own frame step).

## Drills so far

All 17 v1 drills. Each is a `DrillDefinition` in `data/drills/`. A
command's `move` value is the stick heading in degrees about the up axis (0 is
downfield, +90 is toward +x); `strength` 0 releases the stick.

| Group | Drills | How they run |
|---|---|---|
| Locomotion | `top_speed`, `stop`, `cut_45`, `cut_90`, `cut_180` | One body runs straight, then turns, stops or presses turbo. |
| Carrier moves | `juke`, `spin`, `stiff_arm` | Run to top speed, then press the move every 2 frames (`repeat_every`) so the second start gives the cooldown. Juke is measured with the right juke only. |
| Jump and dive | `hurdle`, `dive` | Run to top speed, press once. A drill ends when the move and the landing are done (`end_when_move_finished`). |
| Wall | `wall_run`, `wall_jump` | The body starts a few metres in from the +x wall (`anchor_right_wall`, so any arena width works), runs at 20 degrees to it and jumps once it is within 1.3 m (`when_wall_within_m`). `wall_jump` presses jump again 15 frames into the run (`from_wall_run_start`). |
| Ball | `wall_catch` | A receiver runs the wall (anchored, so any arena width works) with `incoming_ball` set; on the lob frame the runner solves an overhead lob to his predicted spot (`lob_frame`, `lob_height_m`) and launches it through `Ball.launch_solved_pass` (#669). The receiver plants and leaps on the controller's own AI. The ball runs fixture catch tuning (`data/drills/fixtures/wall_catch_ball_tuning.tres`) so every seed catches. A rep ends when `Ball.wall_caught` fired for the receiver and he landed (`end_when_wall_caught`). |
| Tackle | `tackle_front`, `tackle_side`, `tackle_back` | A tackler chases the carrier with turbo held (`chase_target`); at 1.6 m the runner calls `Tackle.attempt_tackle` once (WRAP) and records 30 frames more. Side chases with the CPU pursuit aim (`chase_lead`). |
| Pursuit | `pursuit_angle` | The same chase with the lead aim, no tackle. Reads `Pursuit.intercept_point` and the default defense AI tuning, read only. `intercept_distance` is the pursuing defender's path through contact, or through the timeout on a miss (#670 cleanup; it used to measure the carrier's path — refresh any baseline before comparing). |

Things worth knowing when reading the numbers:

- Speeds are the body's run speed (`PlayerMovement.get_speed()`). Juke, spin
  and stiff arm add their motion on top of it, so their exit speed equals the
  entry speed.
- Tackle `closing_speed` and `contact_angle` are the runner's own measurement
  just before the call. `hit_tier` and `outcome` are what Tackle rolled. Since
  #669 Tackle measures the hit's closing speed and angle before
  `tackle_resolved` fires (the paired slide then gives both bodies the same
  planar velocity), so the tier reads the real closing speed: a slow wrap stays
  LIGHT and a fast one reaches the wrap cap.
- `dive` `recover_frames` reads 0: the controller clears the dive recovery the
  moment the dive lands (the play ends there in a live match).
- `knockback` is the distance the carrier moves in the 30 frames after contact.
- Plant metrics read `PlayerMovement.is_planting()`. A 90 degree cut at today's
  tuning does not plant and a 180 reverses by braking, so those rows read -1
  ("never happened").
- `wall_catch` numbers: `catch_window_frames` runs from the leap start through
  the catch resolution, `airtime_frames` are the off-floor frames through the
  leap, and `landing_speed` is the speed of the first grounded sample after it.
  A rep succeeds only after `Ball.wall_caught` fired for the receiver and the
  receiver landed; a rep that never catches fails its end condition.

To add a drill: add its metrics to `data/drills/drill_metrics.tres`, a
`DrillDefinition` file with the same id, and a case in `DrillMeasure.measure()`
with a test.

## The shared metric list

`data/drills/drill_metrics.tres` (a `DrillMetricCatalog`) lists every drill
and every number each one records, with its unit. The logger (#616), QA
captures (#617) and the feel-diff tool (#618) all read this one file, so a
name cannot drift. Names are generic movement words, never reference titles
(`docs/decisions/0018-reference-feel-clean-room.md`).

Times are 60 Hz physics frames, so a one-frame tolerance reads directly.

v1 drills: `top_speed`, `stop`, `cut_45`, `cut_90`, `cut_180`, `juke`, `spin`,
`stiff_arm`, `hurdle`, `dive`, `wall_run`, `wall_jump`, `wall_catch`,
`tackle_front`, `tackle_side`, `tackle_back`, `pursuit_angle`. More drills wait
for the specs (#607, #608).

## Rating presets

Every drill runs at three rating levels so phase 4's rating-driven speeds are
measured without new drills: `low` 40, `mid` 70, `high` 99
(`data/drills/presets/`). These are `PlayerData.RATING_MIN`, the midpoint and
`RATING_MAX`, which are the 0%, 50% and 100% points of `RatingMapping`. A
preset sets `speed`, `agility` and the tackle ratings (`break_tackle`,
`tackling`, `strength`, `hit_power`), and the tackle drills build their
contest inputs from those ratings through
`RatingMapping.tackle_participant_for()` (#670 cleanup).

## Metrics CSV

Long format, one row per measured number, so #618 can join on `drill,metric`:

```csv
drill,arena,preset,rep,seed,metric,value,unit
cut_90,7v7,mid,1,1,frames_to_heading,14,frames
```

The values above are placeholders. Same rows give byte-identical text: fixed
columns, whole numbers without a decimal point, other numbers to 4 places with
trailing zeros trimmed, `\n` line ends, no timestamp.

## Code

- `scripts/tools/drills/drill_definition.gd`: one drill (bodies, command
  timeline, end conditions); `validate()` checks it against the catalog.
- `drill_metrics.gd`: node-free maths over per-frame arrays (frames to a
  fraction of top speed, stop time, heading, windows, distances).
- `drill_csv.gd`: the CSV writer.

To compare these CSVs against a reference or a baseline run, see [feel_diff.md](feel_diff.md).
