# Tests for the drill runner's command-line options (issue #616).
extends GdUnitTestSuite

const DRILLS: Array[StringName] = [&"top_speed", &"stop", &"cut_90"]


func _parse(args: Array) -> DrillOptions:
	return DrillOptions.parse(PackedStringArray(args), DRILLS)


func test_defaults_run_everything_on_both_arenas_and_all_presets() -> void:
	var o := _parse([])
	assert_str(o.error).is_empty()
	assert_array(o.drills).is_equal(DRILLS)
	assert_array(o.arenas).is_equal(["7v7", "11v11"])
	assert_array(o.presets).is_equal([&"low", &"mid", &"high"])
	assert_int(o.reps).is_equal(3)
	assert_int(o.seed_value).is_equal(1)
	assert_bool(o.trace).is_false()
	assert_str(o.out).is_equal("reports/drills")


func test_good_options() -> void:
	var o := _parse(["--drill", "cut_90", "--arena", "7v7", "--preset", "high",
			"--reps", "2", "--seed", "9", "--trace", "--out", "/tmp/x"])
	assert_str(o.error).is_empty()
	assert_array(o.drills).is_equal([&"cut_90"])
	assert_array(o.arenas).is_equal(["7v7"])
	assert_array(o.presets).is_equal([&"high"])
	assert_int(o.reps).is_equal(2)
	assert_int(o.seed_value).is_equal(9)
	assert_bool(o.trace).is_true()
	assert_str(o.out).is_equal("/tmp/x")


func test_suite_all_and_arena_both() -> void:
	var o := _parse(["--suite", "all", "--arena", "both", "--preset", "all"])
	assert_str(o.error).is_empty()
	assert_array(o.drills).is_equal(DRILLS)


func test_bad_options_set_an_error() -> void:
	for args: Array in [
		["--drill", "nope"], ["--arena", "5v5"], ["--preset", "ultra"], ["--reps", "0"],
		["--reps", "x"], ["--seed", "1.5"], ["--suite", "some"], ["--bogus", "1"], ["--reps"],
	]:
		assert_str(_parse(args).error).is_not_empty()
