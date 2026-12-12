# Every drill and every metric each one records (issue #616): the shared list
# that the logger, #617 captures and #618 comparisons all read. One file,
# data/drills/drill_metrics.tres. Drill order is the suite order.
class_name DrillMetricCatalog
extends Resource

@export var metrics: Array[DrillMetricSpec] = []


## Drill ids in first-seen order.
func drill_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for spec in metrics:
		if spec != null and not ids.has(spec.drill):
			ids.append(spec.drill)
	return ids


## The metrics of one drill, in file order.
func metrics_for(drill_id: StringName) -> Array[DrillMetricSpec]:
	var out: Array[DrillMetricSpec] = []
	for spec in metrics:
		if spec != null and spec.drill == drill_id:
			out.append(spec)
	return out


func find(drill_id: StringName, metric: StringName) -> DrillMetricSpec:
	for spec in metrics:
		if spec != null and spec.drill == drill_id and spec.metric == metric:
			return spec
	return null


func has_drill(drill_id: StringName) -> bool:
	return drill_ids().has(drill_id)


## Problems with the list, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	var seen := {}
	for spec in metrics:
		if spec == null:
			errors.append("a metric entry is null")
			continue
		if spec.drill == &"" or spec.metric == &"":
			errors.append("a metric has an empty drill or name")
			continue
		if not DrillMetricSpec.UNITS.has(spec.unit):
			errors.append("%s has unknown unit '%s'" % [spec.key(), spec.unit])
		if spec.unit == &"enum" and spec.enum_labels.is_empty():
			errors.append("%s is an enum with no enum_labels" % spec.key())
		if spec.unit != &"enum" and not spec.enum_labels.is_empty():
			errors.append("%s has enum_labels but unit '%s'" % [spec.key(), spec.unit])
		if seen.has(spec.key()):
			errors.append("%s is listed twice" % spec.key())
		seen[spec.key()] = true
	return errors
