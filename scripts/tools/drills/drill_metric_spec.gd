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
## Enum metrics only: the name of each value, index = the number the drill
## writes (issue #618). Reference files give enums by name, so a reordered
## enum can't silently change what a reference row means.
@export var enum_labels: PackedStringArray = []


## The key #618 joins on: "drill/metric".
func key() -> String:
	return "%s/%s" % [drill, metric]


## The name of an enum value, or the number itself when it has no name
## (a drill writes -1 when the event never happened).
func label_of(value: int) -> String:
	if value >= 0 and value < enum_labels.size():
		return enum_labels[value]
	return str(value)


## The number of an enum name, or -1 when the name is unknown.
func value_of(label: String) -> int:
	return enum_labels.find(label)
