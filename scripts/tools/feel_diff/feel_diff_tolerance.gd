# How far one number may be from the reference (issue #618). A unit default
# leaves drill and metric empty and names a unit; an override names a drill and
# a metric. Holds allowed differences only, never a target value: this repo is
# public and reference numbers stay outside it
# (docs/decisions/0018-reference-feel-clean-room.md).
class_name FeelDiffTolerance
extends Resource

const MODES: Array[StringName] = [&"delta", &"match", &"skip"]

## Empty in a unit default.
@export var drill: StringName = &""
## Empty in a unit default.
@export var metric: StringName = &""
## Set in a unit default only.
@export var unit: StringName = &""
## delta: pass when |ours - reference| <= band(). match: pass when our most
## common value equals the reference (enums). skip: not compared.
@export_enum("delta", "match", "skip") var mode: String = "delta"
## Allowed gap in the metric's unit.
@export var abs_tol: float = 0.0
## Allowed gap as a percent of the reference value.
@export var pct_tol: float = 0.0
## One line: why, or which spec the number came from.
@export var note: String = ""


func is_unit_default() -> bool:
	return drill == &"" and metric == &""


## "drill/metric" for an override, "unit:<unit>" for a unit default.
func key() -> String:
	if is_unit_default():
		return "unit:%s" % unit
	return "%s/%s" % [drill, metric]


## The allowed gap around `reference`: the larger of abs_tol and pct_tol percent
## of the reference, so setting both gives a percentage with a floor.
func band(reference: float) -> float:
	return maxf(abs_tol, pct_tol / 100.0 * absf(reference))


## Short text for reports, such as "1 frames", "5% (min 0.05 m/s)", "match".
func describe(metric_unit: StringName) -> String:
	match mode:
		"match":
			return "match"
		"skip":
			return "skip"
	if pct_tol > 0.0 and abs_tol > 0.0:
		return "%s%% (min %s %s)" % [DrillCsv.format_value(pct_tol), DrillCsv.format_value(abs_tol), metric_unit]
	if pct_tol > 0.0:
		return "%s%%" % DrillCsv.format_value(pct_tol)
	return "%s %s" % [DrillCsv.format_value(abs_tol), metric_unit]
