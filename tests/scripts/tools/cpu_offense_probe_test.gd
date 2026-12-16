# Tests for the CPU offense probe's summary math (issue #872). The probe itself
# plays a live match and is run by hand.
extends GdUnitTestSuite

const Probe := preload("res://scripts/tools/cpu_offense/cpu_offense_probe.gd")


func _play(category: int, result: StringName, throw_s: float, open_s: float, pass_result: StringName,
		yards: float) -> Dictionary:
	return {"name": "x", "category": category, "result": result, "throw_s": throw_s, "open_s": open_s,
			"first_open_s": 0.1, "scramble_s": -1.0, "len_s": 2.0, "pass": pass_result, "yards": yards,
			"los_team_yd": 20.0}


func test_summary_counts_pass_results_and_skips_runs() -> void:
	var plays: Array[Dictionary] = [
		_play(Play.Category.SHORT, &"throw", 0.9, 0.5, &"caught", 10.0),
		_play(Play.Category.SHORT, &"throw", 1.1, 0.2, &"intercepted", -99.0),
		_play(Play.Category.SHORT, &"sack", -1.0, 1.5, &"", -6.0),
		_play(Play.Category.TRICK, &"throw", 1.3, 0.0, &"incomplete", 0.0),
		_play(Play.Category.RUN, &"other", -1.0, 0.0, &"", 4.0),
	]
	var none: Array[Dictionary] = []
	var s := Probe.summarize(plays, none)
	assert_int(s["pass_plays"]).is_equal(4)
	assert_float(s["sack_rate"]).is_equal_approx(0.25, 0.001)
	assert_float(s["throw_rate"]).is_equal_approx(0.75, 0.001)
	assert_float(s["completion_rate"]).is_equal_approx(0.333, 0.001)
	assert_float(s["interception_rate"]).is_equal_approx(0.333, 0.001)
	assert_float(s["median_throw_s"]).is_equal_approx(1.1, 0.001)
	# The sack held an open receiver 1.5 s without a throw.
	assert_float(s["open_1s_not_thrown_rate"]).is_equal_approx(0.25, 0.001)
	# A pick (-99) is left out of the yards.
	assert_float(s["yards_per_pass_play"]).is_equal_approx(4.0 / 3.0, 0.1)
	assert_float(s["yards_per_run_play"]).is_equal_approx(4.0, 0.001)


func test_summary_counts_moves_only_on_contested_carries() -> void:
	var carries: Array[Dictionary] = [
		{"threat": true, &"juke": 1, &"style": 1},
		{"threat": true},
		{"threat": false, &"spin": 3},
	]
	var none: Array[Dictionary] = []
	var s := Probe.summarize(none, carries)
	assert_int(s["threatened_carries"]).is_equal(2)
	assert_float(s["carries_with_move_rate"]).is_equal_approx(0.5, 0.001)
	assert_int(s["moves"]["juke"]).is_equal(1)
	assert_int(s["moves"]["spin"]).is_equal(0)
	assert_int(s["moves"]["style"]).is_equal(1)
