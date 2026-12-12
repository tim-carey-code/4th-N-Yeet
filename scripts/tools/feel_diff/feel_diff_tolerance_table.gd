# The feel-diff tolerance file (issue #618): a default per unit and overrides per
# drill and metric. data/drills/feel_diff_tolerances.tres is the real one.
# resolve() picks the override, else the unit default. validate() runs in a
# test, so a new metric can't land without a tolerance.
class_name FeelDiffToleranceTable
extends Resource

@export var unit_defaults: Array[FeelDiffTolerance] = []
@export var overrides: Array[FeelDiffTolerance] = []


## The tolerance for one metric, or null when its unit has no default.
func resolve(spec: DrillMetricSpec) -> FeelDiffTolerance:
	for t in overrides:
		if t != null and t.drill == spec.drill and t.metric == spec.metric:
			return t
	for t in unit_defaults:
		if t != null and t.unit == spec.unit:
			return t
	return null


## Problems with the table, one line each. Empty means valid. Every unit in
## DrillMetricSpec.UNITS needs a default; every override must name a metric
## in `catalog`.
func validate(catalog: DrillMetricCatalog) -> PackedStringArray:
	var errors := PackedStringArray()
	var seen := {}
	for t in unit_defaults:
		if t == null:
			errors.append("a unit default is null")
			continue
		if not t.is_unit_default():
			errors.append("unit default %s names a drill or metric" % t.key())
		if not DrillMetricSpec.UNITS.has(t.unit):
			errors.append("unit default has unknown unit '%s'" % t.unit)
		_check_entry(t, t.unit, seen, errors)
	for unit in DrillMetricSpec.UNITS:
		if not seen.has("unit:%s" % unit):
			errors.append("no default for unit '%s'" % unit)
	for t in overrides:
		if t == null:
			errors.append("an override is null")
			continue
		if t.is_unit_default() or t.drill == &"" or t.metric == &"":
			errors.append("override %s needs both a drill and a metric" % t.key())
			continue
		var spec := catalog.find(t.drill, t.metric) if catalog != null else null
		if spec == null:
			errors.append("override %s is not in the metric list" % t.key())
			continue
		if t.unit != &"" and t.unit != spec.unit:
			errors.append("override %s says unit '%s', the metric list says '%s'" % [t.key(), t.unit, spec.unit])
		_check_entry(t, spec.unit, seen, errors)
	return errors


## A table where every unit must match exactly: delta 0, enums by match. For
## comparing two of our own runs (the drill runner is byte-deterministic).
static func exact() -> FeelDiffToleranceTable:
	var table := FeelDiffToleranceTable.new()
	for unit in DrillMetricSpec.UNITS:
		var t := FeelDiffTolerance.new()
		t.unit = unit
		t.mode = "match" if unit == &"enum" else "delta"
		t.note = "exact"
		table.unit_defaults.append(t)
	return table


static func _check_entry(t: FeelDiffTolerance, unit: StringName, seen: Dictionary,
		errors: PackedStringArray) -> void:
	if seen.has(t.key()):
		errors.append("%s is listed twice" % t.key())
	seen[t.key()] = true
	if not FeelDiffTolerance.MODES.has(StringName(t.mode)):
		errors.append("%s has unknown mode '%s'" % [t.key(), t.mode])
	if t.abs_tol < 0.0 or t.pct_tol < 0.0:
		errors.append("%s has a negative tolerance" % t.key())
	if t.mode == "match" and unit != &"enum":
		errors.append("%s uses match on unit '%s'; match is for enums" % [t.key(), unit])
	if t.mode == "delta" and unit == &"enum":
		errors.append("%s uses delta on an enum; use match or skip" % t.key())
