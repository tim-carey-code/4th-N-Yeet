# Command-line entry for the headless AI-vs-AI sim (issue #26). A scene, not a
# -s script, so the autoloads exist:
#   godot --headless --path . res://scenes/tools/ai_sim.tscn -- --games 500 --seed 1
# Options (after "--"):
#   --config res://data/sim/sim_7v7.tres   which SimConfig to run
#   --games N                              override the config's game count
#   --seed N                               override the config's seed
#   --out reports/ai_sim                   folder for the report (project-relative)
# Writes <out>/<config>_seed<seed>_n<games>.md and .json (e.g. sim_7v7_seed1_n500), prints the
# headline, and quits with 0, or 1 on bad options, errors, timeouts or stuck games.
extends Node

const DEFAULT_CONFIG := "res://data/sim/sim_7v7.tres"
const DEFAULT_OUT := "reports/ai_sim"


func _ready() -> void:
	# Only as the main scene: tests add this node to call run_from_args() themselves.
	if get_tree().current_scene != self:
		return
	get_tree().quit.call_deferred(run_from_args(OS.get_cmdline_user_args()))


## Runs the sim the args ask for and writes the report. Returns the exit code.
func run_from_args(args: PackedStringArray) -> int:
	var opts := parse_args(args)
	if opts.has("error"):
		printerr("ai_sim: %s" % opts["error"])
		return 1
	var config := load(opts["config"]) as SimConfig
	if config == null:
		printerr("ai_sim: no SimConfig at %s" % opts["config"])
		return 1
	config = config.duplicate()
	if opts.has("games"):
		config.games = opts["games"]
	if opts.has("seed"):
		config.seed_value = opts["seed"]
	var runner := SimRunner.new()
	add_child(runner)
	var started := Time.get_ticks_msec()
	var result := runner.run(config)
	runner.queue_free()
	if result == null:
		return 1
	var paths := write_report(result, config, opts["out"], String(opts["config"]).get_file().get_basename())
	if paths.size() != 2:
		printerr("ai_sim: could not write the report to %s" % opts["out"])
		return 1
	var s := result.summary()
	print("ai_sim: %d games, %d plays in %.1f s" % [s["games"], s["plays"], (Time.get_ticks_msec() - started) / 1000.0])
	print("ai_sim: completion %.1f%%, %.2f yd/play, %.2f points per team per game, %d errors" % [
		float(s["completion_rate"]) * 100.0, s["yards_per_play"], s["points_per_team_game"], s["errors"]])
	print("ai_sim: wrote %s" % ", ".join(paths))
	return 0 if result.error_count() == 0 else 1


static func parse_args(args: PackedStringArray) -> Dictionary:
	var opts := {"config": DEFAULT_CONFIG, "out": DEFAULT_OUT}
	var i := 0
	while i < args.size():
		var key := args[i]
		if not key in ["--config", "--games", "--seed", "--out"] or i + 1 >= args.size():
			return {"error": "unknown or incomplete option %s" % key}
		var value := args[i + 1]
		match key:
			"--games", "--seed":
				if not value.is_valid_int() or (key == "--games" and value.to_int() <= 0):
					return {"error": "%s needs a whole number" % key}
				opts[key.trim_prefix("--")] = value.to_int()
			_:
				opts[key.trim_prefix("--")] = value
		i += 2
	return opts


## Writes the markdown and JSON reports. out_dir is relative to the project
## (or absolute). Returns the absolute paths written.
static func write_report(result: SimResult, config: SimConfig, out_dir: String,
		config_name: String = "custom") -> Array[String]:
	var dir := out_dir if out_dir.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(out_dir)
	DirAccess.make_dir_recursive_absolute(dir)
	var stem := "%s_seed%d_n%d" % [config_name, config.seed_value, config.games]
	var written: Array[String] = []
	for pair in [[".md", result.to_markdown()], [".json", result.to_json()]]:
		var path := dir.path_join(stem + pair[0])
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			continue
		f.store_string(pair[1])
		f.close()
		written.append(path)
	return written
