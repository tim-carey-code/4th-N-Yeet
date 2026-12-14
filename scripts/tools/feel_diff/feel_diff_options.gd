# Command-line options of the feel-diff tool (issue #618), parsed from the args
# after "--". Static and node-free, like DrillOptions, so tests can check good
# and bad options without running anything.
class_name FeelDiffOptions
extends RefCounted

const DEFAULT_OURS := "reports/drills"
const DEFAULT_OUT := "reports/feel_diff"
const DEFAULT_TOLERANCES := "res://data/drills/feel_diff_tolerances.tres"

var ours: String = DEFAULT_OURS
## A reference CSV, or a folder of our own drill CSVs. Empty is fine only with write_template.
var against: String = ""
var tolerances: String = DEFAULT_TOLERANCES
var exact: bool = false
var strict: bool = false
var show_reference: bool = false
var drill: StringName = &""
var arena: String = ""
var preset: String = ""
var label: String = ""
var out: String = DEFAULT_OUT
## When set, write the empty reference CSV here and quit.
var write_template: String = ""
## Set by parse() when the args are bad. Empty means they are fine.
var error: String = ""


## Parses `args`. `drills` are the catalog's drill ids, used to check --drill.
## Never throws: look at .error.
static func parse(args: PackedStringArray, drills: Array[StringName]) -> FeelDiffOptions:
	var o := FeelDiffOptions.new()
	var i := 0
	while i < args.size():
		var key := args[i]
		match key:
			"--exact":
				o.exact = true
				i += 1
				continue
			"--strict":
				o.strict = true
				i += 1
				continue
			"--show-reference":
				o.show_reference = true
				i += 1
				continue
		if not key in ["--ours", "--against", "--tolerances", "--drill", "--arena", "--preset",
				"--label", "--out", "--write-template"] or i + 1 >= args.size():
			o.error = "unknown or incomplete option %s" % key
			return o
		var value := args[i + 1]
		match key:
			"--ours":
				o.ours = value
			"--against":
				o.against = value
			"--tolerances":
				o.tolerances = value
			"--drill":
				if not drills.has(StringName(value)):
					o.error = "unknown drill '%s'" % value
					return o
				o.drill = StringName(value)
			"--arena":
				if not FeelDiffLoader.ARENAS.has(value):
					o.error = "--arena must be 7v7 or 11v11"
					return o
				o.arena = value
			"--preset":
				if not FeelDiffLoader.PRESETS.has(value):
					o.error = "--preset must be low, mid or high"
					return o
				o.preset = value
			"--label":
				o.label = value
			"--out":
				o.out = value
			"--write-template":
				o.write_template = value
		i += 2
	if o.write_template.is_empty() and o.against.is_empty():
		o.error = "--against <reference csv or folder> is required (or --write-template <path>)"
	return o
