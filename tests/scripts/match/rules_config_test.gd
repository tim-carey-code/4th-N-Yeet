# Tests for scripts/match/rules_config.gd and data/rules/default_rules.tres.
extends GdUnitTestSuite


func test_default_rules_match_gdd() -> void:
	var rules: RulesConfig = load("res://data/rules/default_rules.tres")
	assert_object(rules).is_not_null()
	assert_int(rules.downs_per_series).is_equal(4)
	assert_float(rules.drive_start_yd).is_equal(10.0)
	assert_int(rules.touchdown_points).is_equal(6)
	assert_int(rules.safety_points).is_equal(2)
	assert_float(rules.safety_restart_yd).is_equal(10.0)
	assert_float(rules.run_try_spot_yd).is_equal(5.0)
	assert_float(rules.pass_try_spot_yd).is_equal(10.0)
	assert_int(rules.run_try_points).is_equal(1)
	assert_int(rules.pass_try_points).is_equal(2)
	assert_int(rules.defensive_return_points).is_equal(2)
	assert_int(rules.quarters_per_game).is_equal(4)
	assert_float(rules.quarter_length_sec).is_equal(180.0)
	assert_float(rules.runoff_sec).is_equal(5.0)
	assert_float(rules.runoff_exempt_final_sec).is_equal(60.0)
	assert_int(rules.timeouts_per_half).is_equal(2)
	assert_float(rules.play_clock_sec).is_equal(40.0)
	assert_float(rules.play_clock_after_auto_pick_sec).is_equal(5.0)  # Tim signed off on #117
