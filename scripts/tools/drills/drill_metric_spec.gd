# One measured number of a drill (issue #616): which drill, what the number is
# called, and its unit. The names are the contract between the drill logger
# (#616), the QA captures (#617) and the feel-diff tool (#618): all three read
# data/drills/drill_metrics.tres, so a name cannot drift between them.
#
# Names are generic movement words (frames_to_90pct, exit_speed), never a
# reference title (docs/decisions/0018-reference-feel-clean-room.md).
class_name DrillMetricSpec
extends Resource

## Units a metric may use. Times are 60 Hz frames so a one-frame tolerance
## reads directly.
const UNITS: Array[StringName] = [&"frames", &"m", &"m/s", &"deg", &"pct", &"count", &"flag", &"enum"]

@export var drill: StringName = &""
@export var metric: StringName = &""
@export var unit: StringName = &""
## One line on what is measured, for docs/tools/drills.md.
@export var description: String = ""


## The key #618 joins on: "drill/metric".
func key() -> String:
	return "%s/%s" % [drill, metric]
