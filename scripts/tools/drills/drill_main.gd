# Command-line entry for the headless drill runner (issue #616). A scene, not a
# -s script, so the autoloads exist. One command runs the whole suite:
#   godot --headless --path . --fixed-fps 60 res://scenes/tools/drills.tscn -- \
#       --suite all --arena both --out reports/drills
# Options (after "--"):
#   --suite all              every drill (the default)
#   --drill cut_90           one drill
#   --arena 7v7|11v11|both   which field (default both)
#   --preset low|mid|high|all   rating level (default all)
#   --reps N                 reps per arena and preset (default 3)
#   --seed N                 base seed (default 1); rep r uses seed + r
#   --trace                  also write <drill>_trace.csv, one row per frame
#   --out <folder>           project-relative or absolute (default reports/drills)
# Writes <out>/<drill>.csv per drill and quits with 0, or 1 on bad options or a
# drill that never reached its end condition. See docs/tools/drills.md.
extends Node

const CATALOG_PATH := "res://data/drills/drill_metrics.tres"
const DEFINITION_DIR := "res://data/drills/"
const PRESET_DIR := "res://data/drills/presets/"
const ARENA_PATHS := {
	"7v7": "res://data/arenas/capsule_7v7.tres",
	"11v11": "res://data/arenas/standard_11v11.tres",
}


func _ready() -> void:
	# Only as the main scene: tests add this node and call run_from_args().
	if get_tree().current_scene != self:
		return
	var code: int = await run_from_args(OS.get_cmdline_user_args())
	get_tree().quit(code)


## Runs the drills the args ask for and writes the CSVs. Returns the exit code.
func run_from_args(args: PackedStringArray) -> int:
	var catalog := load(CATALOG_PATH) as DrillMetricCatalog
	if catalog == null:
		printerr("drills: no metric list at %s" % CATALOG_PATH)
		return 1
	var defs := load_definitions(catalog)
	var ids: Array[StringName] = []
	for id in catalog.drill_ids():
		if defs.has(id):
			ids.append(id)
	var opts := DrillOptions.parse(args, ids)
	if opts.error != "":
		printerr("drills: %s" % opts.error)
		return 1
	if Engine.physics_ticks_per_second != 60:
		printerr("drills: physics must run at 60 ticks per second, not %d" % Engine.physics_ticks_per_second)
		return 1
	var failed := 0
	var runner := DrillRunner.new()
	add_child(runner)
	for id in opts.drills:
		var def: DrillDefinition = defs[id]
		var csv := DrillCsv.new()
		var trace_csv := DrillCsv.new(DrillCsv.TRACE_COLUMNS) if opts.trace else null
		for arena_key in opts.arenas:
			var arena := load(ARENA_PATHS[arena_key]) as ArenaData
			for preset_id in opts.presets:
				var preset := load(PRESET_DIR + String(preset_id) + ".tres") as DrillRatingPreset
				for rep in range(1, opts.reps + 1):
					var seed_value := opts.seed_value + rep - 1
					var result: Dictionary = await runner.run(def, arena, preset, seed_value)
					if result["ended"] == "error":
						printerr("drills: %s %s %s rep %d did not reach its end condition" % [id, arena_key, preset_id, rep])
						failed += 1
					add_rows(csv, catalog, id, arena_key, preset_id, rep, seed_value, result["metrics"])
					if trace_csv != null:
						add_trace_rows(trace_csv, id, arena_key, preset_id, rep, seed_value, result["trace"])
		var dir := opts.out if opts.out.is_absolute_path() \
				else ProjectSettings.globalize_path("res://").path_join(opts.out)
		var err := csv.save(dir.path_join("%s.csv" % id))
		if err == OK and trace_csv != null:
			err = trace_csv.save(dir.path_join("%s_trace.csv" % id))
		if err != OK:
			printerr("drills: could not write to %s" % dir)
			failed += 1
		print("drills: %s: %d rows -> %s" % [id, csv.row_count(), dir.path_join("%s.csv" % id)])
	runner.queue_free()
	return 0 if failed == 0 else 1


## Every DrillDefinition in data/drills/, by drill id.
func load_definitions(catalog: DrillMetricCatalog) -> Dictionary:
	var out := {}
	for file in DirAccess.get_files_at(DEFINITION_DIR):
		if not file.ends_with(".tres") or file == "drill_metrics.tres":
			continue
		var def := load(DEFINITION_DIR + file) as DrillDefinition
		if def != null:
			out[def.id] = def
	return out


## Adds one row per metric the catalog lists for the drill, in catalog order.
static func add_rows(csv: DrillCsv, catalog: DrillMetricCatalog, drill_id: StringName,
		arena_key: String, preset_id: StringName, rep: int, seed_value: int,
		metrics: Dictionary) -> void:
	for spec in catalog.metrics_for(drill_id):
		if metrics.has(spec.metric):
			csv.add_row(drill_id, arena_key, preset_id, rep, seed_value, spec.metric,
					float(metrics[spec.metric]), spec.unit)


## Per-frame debug rows for --trace: speed, heading and flat position.
static func add_trace_rows(csv: DrillCsv, drill_id: StringName, arena_key: String,
		preset_id: StringName, rep: int, seed_value: int, trace: DrillTrace) -> void:
	for i in trace.size():
		csv.add_fields(PackedStringArray([String(drill_id), arena_key, String(preset_id),
				str(rep), str(seed_value), str(i), DrillCsv.format_value(trace.speeds[i]),
				DrillCsv.format_value(trace.headings_deg[i]),
				DrillCsv.format_value(trace.positions[i].x),
				DrillCsv.format_value(trace.positions[i].z)]))
