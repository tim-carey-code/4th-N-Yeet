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

`top_speed`, `stop`, `cut_45`, `cut_90`, `cut_180` (locomotion). Each is a
`DrillDefinition` in `data/drills/`. A drill's command `move` value is the
stick heading in degrees about the up axis (0 is downfield, +90 is toward +x),
`strength` 0 releases the stick. Cuts and stops start at the straight run's
frame 150 or 180, long enough to be at top speed.

Plant metrics read `PlayerMovement.is_planting()`. A 90 degree cut at today's
tuning does not plant and a 180 reverses by braking, so those rows read -1
("never happened"); a cut between the plant angle and the reversal angle does.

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
preset sets `speed` and `agility`.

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
