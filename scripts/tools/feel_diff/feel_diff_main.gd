# Command-line entry for the feel-diff tool (issue #618). A scene so the
# project loads like the drill runner; it needs no physics, so a full report
# takes about a second:
#   godot --headless --path . res://scenes/tools/feel_diff.tscn -- \
#       --ours reports/drills --against _local_ref/reference.csv
# Options (after "--"): see docs/tools/feel_diff.md. Writes feel_diff.md and
# feel_diff.csv to --out, prints one summary line and quits with 0 (no FAIL),
# 1 (bad input or an ERROR) or 2 (at least one FAIL).
extends Node

const CATALOG_PATH := "res://data/drills/drill_metrics.tres"


func _ready() -> void:
	# Only as the main scene: tests add this node and call run_from_args().
	if get_tree().current_scene != self:
		return
	get_tree().quit(run_from_args(OS.get_cmdline_user_args()))


## Runs the comparison the args ask for. Returns the exit code.
func run_from_args(args: PackedStringArray) -> int:
	var catalog := load(CATALOG_PATH) as DrillMetricCatalog
	if catalog == null:
		return _fail(["no metric list at %s" % CATALOG_PATH])
	var catalog_errors := catalog.validate()
	if not catalog_errors.is_empty():
		return _fail(catalog_errors)
	var opts := FeelDiffOptions.parse(args, catalog.drill_ids())
	if opts.error != "":
		return _fail([opts.error])
	var root := ProjectSettings.globalize_path("res://")

	if not opts.write_template.is_empty():
		var guard := FeelDiffPaths.guard_error(opts.write_template, root, "--write-template")
		if guard != "":
			return _fail([guard])
		var template_path := FeelDiffPaths.resolve(opts.write_template, root)
		var err := _write(template_path, FeelDiffTemplate.text(catalog))
		if err != OK:
			return _fail(["could not write %s" % template_path])
		print("feel-diff: wrote the empty reference template -> %s" % template_path)
		return 0

	for pair in [["--against", opts.against], ["--out", opts.out]]:
		var guard := FeelDiffPaths.guard_error(pair[1], root, pair[0])
		if guard != "":
			return _fail([guard])

	var table: FeelDiffToleranceTable
	if opts.exact:
		table = FeelDiffToleranceTable.exact()
	else:
		table = load(opts.tolerances) as FeelDiffToleranceTable
		if table == null:
			return _fail(["no tolerance file at %s" % opts.tolerances])
	var table_errors := table.validate(catalog)
	if not table_errors.is_empty():
		return _fail(table_errors)

	var errors := PackedStringArray()
	var ours := _load_ours_path(FeelDiffPaths.resolve(opts.ours, root), catalog, errors)
	var against_path := FeelDiffPaths.resolve(opts.against, root)
	var mode := "baseline"
	var ref_rows: Array[Dictionary] = []
	if DirAccess.dir_exists_absolute(against_path):
		ref_rows = FeelDiffLoader.rows_from_groups(_load_ours_path(against_path, catalog, errors))
	else:
		var read := CsvTableReader.read_file(against_path)
		if read["error"] != "":
			return _fail([read["error"]])
		var header := CsvTableReader.parse(read["text"])
		if header.is_empty():
			return _fail(["%s is empty" % against_path])
		var kind := FeelDiffLoader.detect_kind(header[0])
		if kind == "reference":
			mode = "reference"
			var loaded := FeelDiffLoader.load_reference(read["text"], catalog)
			errors.append_array(loaded["errors"])
			ref_rows = loaded["rows"]
		elif kind == "ours":
			var loaded := FeelDiffLoader.load_ours(read["text"], catalog)
			errors.append_array(loaded["errors"])
			ref_rows = FeelDiffLoader.rows_from_groups(loaded["groups"])
		else:
			return _fail(["%s is neither a drill CSV nor a reference CSV" % against_path])
	if not errors.is_empty():
		return _fail(errors)
	if ours.is_empty():
		return _fail(["no drill rows found in %s" % FeelDiffPaths.resolve(opts.ours, root)])

	ours = _filter_groups(ours, opts)
	ref_rows = _filter_groups(ref_rows, opts)
	if ours.is_empty():
		return _fail(["--drill, --arena and --preset leave none of our rows to compare"])
	var results := FeelDiffCompare.compare_all(ours, ref_rows, catalog, table, opts.strict)
	var out_dir := FeelDiffPaths.resolve(opts.out, root)
	var md := FeelDiffReport.markdown(results, catalog, mode, opts.show_reference, opts.label, opts.strict)
	var csv := FeelDiffReport.csv_text(results)
	if _write(out_dir.path_join("feel_diff.md"), md) != OK \
			or _write(out_dir.path_join("feel_diff.csv"), csv) != OK:
		return _fail(["could not write to %s" % out_dir])
	print(FeelDiffReport.summary_line(results, out_dir.path_join("feel_diff.md")))
	return FeelDiffCompare.exit_code(results, opts.strict)


## Our drill CSVs from one file or every *.csv in a folder (not the *_trace.csv files).
func _load_ours_path(path: String, catalog: DrillMetricCatalog, errors: PackedStringArray) -> Array[Dictionary]:
	var files := PackedStringArray()
	if DirAccess.dir_exists_absolute(path):
		var names := Array(DirAccess.get_files_at(path))
		names.sort()
		for f: String in names:
			if f.ends_with(".csv") and not f.ends_with("_trace.csv"):
				files.append(path.path_join(f))
	else:
		files.append(path)
	var groups: Array[Dictionary] = []
	for file in files:
		var read := CsvTableReader.read_file(file)
		if read["error"] != "":
			errors.append(read["error"])
			continue
		var loaded := FeelDiffLoader.load_ours(read["text"], catalog)
		for e in loaded["errors"]:
			errors.append("%s: %s" % [file.get_file(), e])
		FeelDiffLoader.merge_groups(groups, loaded["groups"], errors)
	return groups


## Keeps what --drill, --arena and --preset ask for. A "*" reference row stays.
static func _filter_groups(rows: Array[Dictionary], opts: FeelDiffOptions) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in rows:
		if opts.drill != &"" and r["drill"] != opts.drill:
			continue
		if not opts.arena.is_empty() and r["arena"] != opts.arena and r["arena"] != "*":
			continue
		if not opts.preset.is_empty() and r["preset"] != opts.preset and r["preset"] != "*":
			continue
		out.append(r)
	return out


static func _write(path: String, text: String) -> Error:
	var dir := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		var made := DirAccess.make_dir_recursive_absolute(dir)
		if made != OK:
			return made
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	file.close()
	return OK


static func _fail(lines: PackedStringArray) -> int:
	for line in lines:
		printerr("feel-diff: %s" % line)
	return 1
