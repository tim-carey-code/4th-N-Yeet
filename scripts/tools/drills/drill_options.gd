# Command-line options of the headless drill runner (issue #616), parsed from
# the args after "--". Static and node-free so tests can check good and bad
# options without running a drill.
class_name DrillOptions
extends RefCounted

const ARENAS: Array[String] = ["7v7", "11v11"]
const PRESETS: Array[StringName] = [&"low", &"mid", &"high"]
const DEFAULT_OUT := "reports/drills"
const DEFAULT_REPS := 3
const DEFAULT_SEED := 1

var drills: Array[StringName] = []
var arenas: Array[String] = ["7v7", "11v11"]
var presets: Array[StringName] = [&"low", &"mid", &"high"]
var reps: int = DEFAULT_REPS
var seed_value: int = DEFAULT_SEED
var trace: bool = false
var out: String = DEFAULT_OUT
## Set by parse() when the args are bad. Empty means they are fine.
var error: String = ""


## Parses `args`. `all_drills` is the suite order, used for "--suite all" and
## to check "--drill". Never throws: look at .error.
static func parse(args: PackedStringArray, all_drills: Array[StringName]) -> DrillOptions:
	var o := DrillOptions.new()
	o.drills = all_drills.duplicate()
	var i := 0
	while i < args.size():
		var key := args[i]
		if key == "--trace":
			o.trace = true
			i += 1
			continue
		if not key in ["--suite", "--drill", "--arena", "--preset", "--reps", "--seed", "--out"] \
				or i + 1 >= args.size():
			o.error = "unknown or incomplete option %s" % key
			return o
		var value := args[i + 1]
		match key:
			"--suite":
				if value != "all":
					o.error = "--suite only knows 'all'"
					return o
				o.drills = all_drills.duplicate()
			"--drill":
				if not all_drills.has(StringName(value)):
					o.error = "unknown drill '%s'" % value
					return o
				o.drills = [StringName(value)]
			"--arena":
				if value == "both":
					o.arenas = ["7v7", "11v11"]
				elif ARENAS.has(value):
					o.arenas = [value]
				else:
					o.error = "--arena must be 7v7, 11v11 or both"
					return o
			"--preset":
				if value == "all":
					o.presets = PRESETS.duplicate()
				elif PRESETS.has(StringName(value)):
					o.presets = [StringName(value)]
				else:
					o.error = "--preset must be low, mid, high or all"
					return o
			"--reps", "--seed":
				if not value.is_valid_int() or (key == "--reps" and value.to_int() <= 0):
					o.error = "%s needs a whole number" % key
					return o
				if key == "--reps":
					o.reps = value.to_int()
				else:
					o.seed_value = value.to_int()
			"--out":
				o.out = value
		i += 2
	return o
