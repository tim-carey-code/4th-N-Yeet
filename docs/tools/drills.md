# Drills and the telemetry logger (issue #616)

Scripted drills that run headless and write the same numbers the F3 panel
shows. This page covers the data and the CSV format (PR 1). The runner, its
command and the per-drill files arrive in later PRs of #616 and extend this
page.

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
