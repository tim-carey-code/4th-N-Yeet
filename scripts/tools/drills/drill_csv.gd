# Writes drill results as CSV (issue #616). The metrics file is long format,
# one row per measured number, so #618 can join on "drill,metric" without
# knowing every column:
#
#   drill,arena,preset,rep,seed,metric,value,unit
#
# Same rows in give byte-identical text out: fixed column order, fixed number
# format, "\n" line ends and no timestamp. The writer never sorts: rows come
# out in the order the runner adds them.
class_name DrillCsv
extends RefCounted

const COLUMNS: PackedStringArray = [
	"drill", "arena", "preset", "rep", "seed", "metric", "value", "unit",
]
## Decimal places for a float value. Whole numbers print with none.
const DECIMALS := 4

## Columns of the per-frame trace file (--trace).
const TRACE_COLUMNS: PackedStringArray = [
	"drill", "arena", "preset", "rep", "seed", "frame", "speed", "heading_deg", "x", "z",
]

var _lines: PackedStringArray = []


## `columns` is the header; COLUMNS for the metrics file, TRACE_COLUMNS for the trace.
func _init(columns: PackedStringArray = COLUMNS) -> void:
	_lines.append(",".join(columns))


## Adds one raw row (already-formatted fields, escaped here).
func add_fields(fields: PackedStringArray) -> void:
	var out := PackedStringArray()
	for f in fields:
		out.append(escape(f))
	_lines.append(",".join(out))


## Adds one measured number. `value` may be an int or a float.
func add_row(drill: StringName, arena: String, preset: StringName, rep: int,
		seed_value: int, metric: StringName, value: float, unit: StringName) -> void:
	_lines.append(",".join(PackedStringArray([
		escape(String(drill)), escape(arena), escape(String(preset)),
		str(rep), str(seed_value), escape(String(metric)),
		format_value(value), escape(String(unit)),
	])))


## Rows added so far, not counting the header.
func row_count() -> int:
	return _lines.size() - 1


func to_text() -> String:
	return "\n".join(_lines) + "\n"


## Writes the file, making the folder if needed. Returns OK or an Error.
func save(path: String) -> Error:
	var dir := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		var made := DirAccess.make_dir_recursive_absolute(dir)
		if made != OK:
			return made
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(to_text())
	file.close()
	return OK


## Whole numbers without a decimal point, other values to DECIMALS places with
## trailing zeros trimmed, so the same number always prints the same way.
static func format_value(value: float) -> String:
	if is_nan(value) or is_inf(value):
		return ""
	if is_equal_approx(value, roundf(value)) and absf(value) < 1.0e9:
		return str(int(roundf(value)))
	return String.num(value, DECIMALS)


## Quotes a field only when it has a comma, quote or line break.
static func escape(field: String) -> String:
	if field.contains(",") or field.contains("\"") or field.contains("\n"):
		return "\"%s\"" % field.replace("\"", "\"\"")
	return field
