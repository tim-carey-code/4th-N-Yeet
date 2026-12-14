# End-to-end tests for the headless drill runner (issue #616): the shipped
# drill files load and validate, a real drill runs on the real field and writes
# a CSV with the right header and plausible numbers, and the same run twice
# gives byte-identical files. Runs in real physics frames, so they are kept
# short; the full suite stays a local command.
extends GdUnitTestSuite

const CATALOG_PATH := "res://data/drills/drill_metrics.tres"

var _main: Node
var _out := ""


func before_test() -> void:
	_out = ProjectSettings.globalize_path("user://drill_run_test_%d" % Time.get_ticks_usec())
	_main = preload("res://scenes/tools/drills.tscn").instantiate()
	add_child(_main)


func after_test() -> void:
	remove_child(_main)
	_main.free()
	for file in DirAccess.get_files_at(_out):
		DirAccess.remove_absolute(_out.path_join(file))
	DirAccess.remove_absolute(_out)


func test_shipped_drills_load_and_validate() -> void:
	var catalog := load(CATALOG_PATH) as DrillMetricCatalog
	var defs: Dictionary = _main.load_definitions(catalog)
	for id in catalog.drill_ids():
		assert_bool(defs.has(id)).is_true()
		assert_array((defs[id] as DrillDefinition).validate(catalog)).is_empty()


func test_bad_options_exit_one() -> void:
	assert_int(await _main.run_from_args(PackedStringArray(["--drill", "nope"]))).is_equal(1)


func test_cut_90_end_to_end_writes_a_csv_with_plausible_numbers() -> void:
	var code: int = await _main.run_from_args(PackedStringArray([
		"--drill", "cut_90", "--arena", "7v7", "--preset", "mid", "--reps", "1", "--out", _out]))
	assert_int(code).is_equal(0)
	var lines := FileAccess.get_file_as_string(_out.path_join("cut_90.csv")).split("\n", false)
	assert_str(lines[0]).is_equal("drill,arena,preset,rep,seed,metric,value,unit")
	var catalog := load(CATALOG_PATH) as DrillMetricCatalog
	assert_int(lines.size() - 1).is_equal(catalog.metrics_for(&"cut_90").size())
	var kept := _value(lines, "speed_kept")
	assert_float(kept).is_between(10.0, 100.0)
	var to_heading := _value(lines, "frames_to_heading")
	assert_float(to_heading).is_between(1.0, 60.0)


func test_top_speed_peak_matches_the_tuned_top_speed() -> void:
	var code: int = await _main.run_from_args(PackedStringArray([
		"--drill", "top_speed", "--arena", "7v7", "--preset", "mid", "--reps", "1", "--out", _out]))
	assert_int(code).is_equal(0)
	var lines := FileAccess.get_file_as_string(_out.path_join("top_speed.csv")).split("\n", false)
	var preset := load("res://data/drills/presets/mid.tres") as DrillRatingPreset
	var data := PlayerData.new()
	preset.apply_to(data)
	var base := load("res://data/players/movement_tuning.tres") as MovementTuning
	var top := (load("res://data/players/rating_mapping.tres") as RatingMapping) \
			.movement_tuning_for(base, data).top_speed_mps
	# The drill body counts as the carrier, so the carrier speed cap applies.
	var cap := (load("res://data/players/movement_mode_tuning.tres") as MovementModeTuning).carrier_speed_cap
	top *= cap
	assert_float(_value(lines, "peak_speed")).is_equal_approx(top, top * 0.02)


func test_juke_records_a_move_window_and_cooldown() -> void:
	var lines := await _run_one("juke")
	assert_float(_value(lines, "move_frames")).is_between(5.0, 60.0)
	assert_float(_value(lines, "cooldown_frames")).is_greater(_value(lines, "move_frames") - 1.0)
	assert_float(_value(lines, "entry_speed")).is_greater(5.0)


func test_wall_run_starts_on_the_wall() -> void:
	var lines := await _run_one("wall_run")
	assert_float(_value(lines, "run_frames")).is_between(10.0, 120.0)


func test_tackle_front_makes_contact() -> void:
	var lines := await _run_one("tackle_front")
	assert_float(_value(lines, "frames_to_contact")).is_greater(0.0)
	assert_float(_value(lines, "closing_speed")).is_greater(5.0)
	assert_float(_value(lines, "outcome")).is_greater(0.0)
	# The head-on meeting closes well past the SOLID edge, and since #669 the
	# tier reads the real closing speed (the wrap cap is SOLID).
	assert_float(_value(lines, "hit_tier")).is_greater_equal(1.0)


func test_pursuit_catches_the_carrier() -> void:
	var lines := await _run_one("pursuit_angle")
	assert_float(_value(lines, "missed")).is_equal(0.0)
	assert_float(_value(lines, "frames_to_intercept")).is_greater(0.0)


func test_wall_catch_leaps_catches_and_lands() -> void:
	var lines := await _run_one("wall_catch")
	assert_float(_value(lines, "catch_window_frames")).is_greater(0.0)
	assert_float(_value(lines, "airtime_frames")).is_between(1.0, 120.0)
	assert_float(_value(lines, "landing_speed")).is_greater(0.0)


func test_same_run_twice_is_byte_identical() -> void:
	var args := PackedStringArray(["--drill", "cut_45", "--arena", "7v7", "--preset", "high",
			"--reps", "1", "--trace"])
	var a := _out + "_a"
	var b := _out + "_b"
	await _main.run_from_args(args + PackedStringArray(["--out", a]))
	await _main.run_from_args(args + PackedStringArray(["--out", b]))
	for file in ["cut_45.csv", "cut_45_trace.csv"]:
		var text_a := FileAccess.get_file_as_string(a.path_join(file))
		assert_str(text_a).is_not_empty()
		assert_str(text_a).is_equal(FileAccess.get_file_as_string(b.path_join(file)))
	for dir in [a, b]:
		for file in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(file))
		DirAccess.remove_absolute(dir)


func _run_one(drill: String) -> PackedStringArray:
	var code: int = await _main.run_from_args(PackedStringArray([
		"--drill", drill, "--arena", "7v7", "--preset", "mid", "--reps", "1", "--out", _out]))
	assert_int(code).is_equal(0)
	return FileAccess.get_file_as_string(_out.path_join(drill + ".csv")).split("\n", false)


func _value(lines: PackedStringArray, metric: String) -> float:
	for line in lines:
		var f := line.split(",")
		if f.size() == 8 and f[5] == metric:
			return float(f[6])
	return NAN
