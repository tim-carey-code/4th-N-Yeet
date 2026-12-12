# Feel-diff report (issue #618)

Compares the CSVs the [drill runner](drills.md) writes against a reference
(numbers captured in #617) or against another of our own runs, and says which
metrics are within tolerance. Headless, no physics, about a second for a full
report.

## Run it

```
# 1. run the drills (see drills.md)
godot --headless --path . --fixed-fps 60 res://scenes/tools/drills.tscn -- --suite all --out reports/drills

# 2. compare
godot --headless --path . res://scenes/tools/feel_diff.tscn -- --ours reports/drills --against _local_ref/reference.csv
```

It writes `feel_diff.md` and `feel_diff.csv` to `--out` (default
`reports/feel_diff`), prints one summary line and exits with:

| Code | Meaning |
|---|---|
| 0 | No FAIL and no ERROR (with `--strict`, also no MISSING) |
| 1 | Bad options, unreadable or invalid file, unknown drill or metric, a path the guard refuses |
| 2 | At least one FAIL |

| Option | Meaning |
|---|---|
| `--ours <folder or csv>` | Our drill CSVs (default `reports/drills`) |
| `--against <folder or csv>` | A reference CSV, or a folder or file of our own drill CSVs (baseline). Told apart by the header |
| `--tolerances <res path>` | Tolerance file (default `res://data/drills/feel_diff_tolerances.tres`) |
| `--exact` | Every tolerance is zero and enums must match. For baseline runs: the drill runner is byte-deterministic |
| `--drill`, `--arena`, `--preset` | Filters, same values as the drill runner |
| `--strict` | A reference row with none of our rows fails instead of warning |
| `--show-reference` | Put reference values in the markdown. Local notes only |
| `--label <text>` | Free text in the report header, such as a branch name. No timestamp, so output stays byte-identical |
| `--out <folder>` | Where the reports go |
| `--write-template <path>` | Write the empty reference CSV and quit |

## Keeping reference numbers out of the repo

The repo is public and the reference numbers are shared only with
implementers ([decision 0018](../decisions/0018-reference-feel-clean-room.md)).

- A path inside the project folder is accepted for `--against`, `--out` and
  `--write-template` only under `reports/` or `_local_ref/`. Both are ignored
  by git. Any other tracked folder is refused with exit 1. Paths outside the
  project (a private notes repo) are fine. Symlinks are not followed by the
  check, so do not link a tracked folder into one of those.
- The markdown hides reference values by default. It shows our value, the
  status, which way we are off and a bucket (within 2x, 2 to 5x, over 5x the
  tolerance). Baseline mode shows everything, since both sides are ours.
- `feel_diff.csv` holds every reference number. It stays local and is never
  pasted.
- The tolerance file holds allowed differences only, never a target value.
  Reviewers: reject any override that reads like an absolute band.
- Tests use invented numbers, and no CI step reads a reference.

## Reference CSV

One row per number, already in our units (metres, m/s, degrees, 60 Hz frames).
Get an empty one with `--write-template`: every drill and metric in
`data/drills/drill_metrics.tres`, so names cannot drift.

| Column | Required | Meaning |
|---|---|---|
| `drill`, `metric` | yes | Names from the metric list |
| `mean` | yes | The reference value. Blank means not captured yet and the row is skipped. `-1` on a frames metric means "never happens". Enum metrics use names such as `SOLID` or `WRAP` |
| `arena` | no | `7v7`, `11v11` or `*` (default) |
| `preset` | no | `low`, `mid`, `high` or `*` (default) |
| `spread` | no | Max minus min of the captures |
| `n` | no | How many captures |
| `unit` | no | If given, must equal the metric list's unit |

Any other column is ignored. `#` comment lines, blank lines, CRLF and a BOM are
fine. When several rows match one of our groups the most specific wins: exact
arena and preset, then exact preset, then exact arena, then `*` and `*`. Two
rows for the same drill, metric, arena and preset are an error.

## Statuses

| Status | When |
|---|---|
| PASS | Within tolerance, or both sides "never happens" |
| FAIL | Outside tolerance; one side never happens and the other does; our reps disagree on whether it happens |
| MISSING | The reference has a number and we have no rows. A warning, a fail with `--strict` |
| NO_REF | We have rows and the reference has none. Info only |
| SKIP | The tolerance says skip. Info only |

Our reps are averaged and compared with the reference mean. A -1 on a frames
metric is counted as "never" and left out of the average. Enums compare the
most common value (ties go to the lower number). Flags compare the share of
reps that read 1. A gap equal to the tolerance passes. In baseline mode min and
max are compared too, so two changes that cancel in the mean still show.

## Tolerances

`data/drills/feel_diff_tolerances.tres` has a default per unit and optional
overrides per drill and metric. Modes: `delta` (gap at most the larger of
`abs_tol` and `pct_tol` percent of the reference), `match` (enums) and `skip`
(listed but not compared, with a note). A test validates the file against the
metric list, so a new metric cannot land without a tolerance.

Starting defaults: frames 1; m/s and m 5% with a 0.05 floor; deg 3; pct 3
points; count and flag exact; enum match. Only the frames and m/s ones come
from the issue; the rest are starting guesses.

## Code

`scripts/tools/feel_diff/`: `feel_diff_main.gd` (entry), `feel_diff_options.gd`,
`feel_diff_paths.gd` (path guard), `csv_table_reader.gd`, `feel_diff_loader.gd`,
`feel_diff_compare.gd` (pure maths), `feel_diff_report.gd`,
`feel_diff_template.gd`, `feel_diff_tolerance*.gd`. Tests in
`tests/scripts/tools/feel_diff/`.
