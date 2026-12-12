# Loads our drill CSVs and a reference CSV into comparable groups (issue #618).
# Every name and unit is checked against the metric catalog, so a typo is an
# error and never a silent miss.
#
# A "group" is one drill, arena, preset and metric with its reps combined:
#   {drill, arena, preset, metric, unit, n, mean, min, max, never, mode, mode_n}
# A "reference row" is one number to compare against:
#   {drill, metric, arena, preset, unit, mean, spread, n, never, min, max, line}
# `min` and `max` are only set for baseline rows, which come from our own runs.
class_name FeelDiffLoader
extends RefCounted

const OURS_REQUIRED: PackedStringArray = ["drill", "arena", "preset", "metric", "value", "unit"]
const REF_REQUIRED: PackedStringArray = ["drill", "metric", "mean"]
const ARENAS: Array[String] = ["7v7", "11v11"]
const PRESETS: Array[String] = ["low", "mid", "high"]
## Frames metrics write this when the event never happened.
const NEVER := -1.0


## "ours" for a drill CSV, "reference" for a reference CSV, "" for neither.
static func detect_kind(header: PackedStringArray) -> String:
	if header.has("value") and header.has("rep"):
		return "ours"
	if header.has("mean"):
		return "reference"
	return ""


## Reads our drill CSV text. Returns {"groups": Array[Dictionary], "errors": PackedStringArray}.
## Calling it once per file and merging with merge_groups() is the folder case.
static func load_ours(text: String, catalog: DrillMetricCatalog) -> Dictionary:
	var table := CsvTableReader.to_table(CsvTableReader.parse(text), OURS_REQUIRED)
	var errors: PackedStringArray = table["errors"]
	var raw := {}
	for row: Dictionary in table["rows"]:
		var spec := catalog.find(StringName(row["drill"]), StringName(row["metric"]))
		if spec == null:
			errors.append("line %d: unknown metric %s/%s" % [row["_line"], row["drill"], row["metric"]])
			continue
		if StringName(row["unit"]) != spec.unit:
			errors.append("line %d: %s has unit '%s', the catalog says '%s'" % [row["_line"], spec.key(), row["unit"], spec.unit])
			continue
		if not String(row["value"]).is_valid_float():
			errors.append("line %d: %s has an unreadable value '%s'" % [row["_line"], spec.key(), row["value"]])
			continue
		var key := "%s|%s|%s|%s" % [row["drill"], row["arena"], row["preset"], row["metric"]]
		if not raw.has(key):
			raw[key] = {"drill": spec.drill, "arena": row["arena"], "preset": row["preset"],
				"metric": spec.metric, "unit": spec.unit, "values": PackedFloat64Array()}
		raw[key]["values"].append(float(row["value"]))
	var groups: Array[Dictionary] = []
	for key in raw:
		groups.append(aggregate(raw[key]))
	return {"groups": groups, "errors": errors}


## Combines the reps of one raw group into its statistics. The -1 "never
## happened" value of a frames metric is counted apart and never averaged in.
static func aggregate(raw: Dictionary) -> Dictionary:
	var values: PackedFloat64Array = raw["values"]
	var is_frames: bool = raw["unit"] == &"frames"
	var real := PackedFloat64Array()
	var never := 0
	for v in values:
		if is_frames and v == NEVER:
			never += 1
		else:
			real.append(v)
	var g := {"drill": raw["drill"], "arena": raw["arena"], "preset": raw["preset"],
		"metric": raw["metric"], "unit": raw["unit"], "n": values.size(), "never": never,
		"mean": NEVER, "min": NEVER, "max": NEVER, "mode": 0, "mode_n": 0}
	if not real.is_empty():
		var total := 0.0
		var lo := real[0]
		var hi := real[0]
		for v in real:
			total += v
			lo = minf(lo, v)
			hi = maxf(hi, v)
		g["mean"] = total / real.size()
		g["min"] = lo
		g["max"] = hi
	if raw["unit"] == &"enum":
		var counts := {}
		for v in values:
			counts[int(v)] = int(counts.get(int(v), 0)) + 1
		var best := -1
		for k in counts:
			if best == -1 or counts[k] > counts[best] or (counts[k] == counts[best] and k < best):
				best = k
		g["mode"] = best
		g["mode_n"] = counts.get(best, 0)
	return g


## Several files of our own drill CSVs: the same group in two files is an error.
static func merge_groups(into: Array[Dictionary], more: Array[Dictionary], errors: PackedStringArray) -> void:
	var seen := {}
	for g in into:
		seen[group_key(g)] = true
	for g in more:
		if seen.has(group_key(g)):
			errors.append("%s is in two files" % group_key(g))
			continue
		seen[group_key(g)] = true
		into.append(g)


static func group_key(g: Dictionary) -> String:
	return "%s/%s [%s %s]" % [g["drill"], g["metric"], g["arena"], g["preset"]]


## Reads reference CSV text. Returns {"rows": Array[Dictionary], "errors": PackedStringArray}.
## A blank `mean` means "not captured yet" and the row is left out.
static func load_reference(text: String, catalog: DrillMetricCatalog) -> Dictionary:
	var table := CsvTableReader.to_table(CsvTableReader.parse(text), REF_REQUIRED)
	var errors: PackedStringArray = table["errors"]
	var rows: Array[Dictionary] = []
	var seen := {}
	for row: Dictionary in table["rows"]:
		var spec := catalog.find(StringName(row["drill"]), StringName(row["metric"]))
		var line: int = row["_line"]
		if spec == null:
			errors.append("line %d: unknown metric %s/%s" % [line, row["drill"], row["metric"]])
			continue
		var arena: String = row.get("arena", "")
		var preset: String = row.get("preset", "")
		arena = "*" if arena.is_empty() else arena
		preset = "*" if preset.is_empty() else preset
		if arena != "*" and not ARENAS.has(arena):
			errors.append("line %d: arena '%s' is not 7v7, 11v11 or *" % [line, arena])
			continue
		if preset != "*" and not PRESETS.has(preset):
			errors.append("line %d: preset '%s' is not low, mid, high or *" % [line, preset])
			continue
		var unit_col: String = row.get("unit", "")
		if not unit_col.is_empty() and StringName(unit_col) != spec.unit:
			errors.append("line %d: %s has unit '%s', the catalog says '%s'" % [line, spec.key(), unit_col, spec.unit])
			continue
		var mean_text: String = row["mean"]
		if mean_text.is_empty():
			continue
		var mean := 0.0
		if spec.unit == &"enum":
			var idx := spec.value_of(mean_text)
			if idx < 0:
				errors.append("line %d: %s has unknown enum name '%s'" % [line, spec.key(), mean_text])
				continue
			mean = float(idx)
		elif mean_text.is_valid_float():
			mean = float(mean_text)
		else:
			errors.append("line %d: %s has an unreadable mean '%s'" % [line, spec.key(), mean_text])
			continue
		var dup_key := "%s|%s|%s" % [spec.key(), arena, preset]
		if seen.has(dup_key):
			errors.append("line %d: %s [%s %s] is listed twice" % [line, spec.key(), arena, preset])
			continue
		seen[dup_key] = true
		var spread_text: String = row.get("spread", "")
		var n_text: String = row.get("n", "")
		rows.append({"drill": spec.drill, "metric": spec.metric, "arena": arena, "preset": preset,
			"unit": spec.unit, "mean": mean,
			"spread": float(spread_text) if spread_text.is_valid_float() else NAN,
			"n": int(n_text) if n_text.is_valid_int() else 0,
			"never": spec.unit == &"frames" and mean == NEVER,
			"min": NAN, "max": NAN, "line": line})
	return {"rows": rows, "errors": errors}


## Baseline mode: turns groups of one of our own runs into reference rows that
## match on exact arena and preset and also carry min and max.
static func rows_from_groups(groups: Array[Dictionary]) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for g in groups:
		rows.append({"drill": g["drill"], "metric": g["metric"], "arena": g["arena"],
			"preset": g["preset"], "unit": g["unit"],
			"mean": float(g["mode"]) if g["unit"] == &"enum" else g["mean"],
			"spread": NAN, "n": g["n"],
			"never": g["unit"] == &"frames" and g["never"] == g["n"],
			"never_n": g["never"], "min": g["min"], "max": g["max"], "line": 0})
	return rows
