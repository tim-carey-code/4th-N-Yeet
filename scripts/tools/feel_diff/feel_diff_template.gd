# Writes the empty reference CSV (issue #618): one blank row per metric in the
# catalog, so a reference file's drill and metric names cannot drift from
# data/drills/drill_metrics.tres. Only the names, units and descriptions are
# written, never a number.
class_name FeelDiffTemplate
extends RefCounted

const COLUMNS: PackedStringArray = [
	"drill", "metric", "arena", "preset", "mean", "spread", "n", "unit", "description",
]


static func text(catalog: DrillMetricCatalog) -> String:
	var csv := DrillCsv.new(COLUMNS)
	for spec in catalog.metrics:
		var desc := spec.description
		if spec.unit == &"enum" and not spec.enum_labels.is_empty():
			desc += " (" + ", ".join(spec.enum_labels) + ")"
		csv.add_fields(PackedStringArray([
			String(spec.drill), String(spec.metric), "*", "*", "", "", "",
			String(spec.unit), desc,
		]))
	return csv.to_text()
