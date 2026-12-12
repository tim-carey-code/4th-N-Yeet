# Tests for scripts/match/wall_hotspot_tuning.gd (issue #516).
extends GdUnitTestSuite


func test_the_shipped_tuning_is_valid_with_an_open_window() -> void:
	var tuning: WallHotspotTuning = load("res://data/rules/wall_hotspot_tuning.tres")
	assert_array(Array(tuning.validate())).is_empty()
	assert_float(tuning.hotspot_combo_s).is_greater(0.0)


func test_the_script_default_keeps_the_combo_off() -> void:
	# Decision 0009: neutral script defaults, values live in the .tres.
	var defaults := WallHotspotTuning.new()
	assert_array(Array(defaults.validate())).is_empty()
	assert_float(defaults.hotspot_combo_s).is_equal(0.0)


func test_a_negative_window_is_reported() -> void:
	# Duplicate first: mutating the loaded resource would leak into every other
	# suite running beside this one (gdUnit4 shares the resource cache).
	var tuning := (load("res://data/rules/wall_hotspot_tuning.tres") as WallHotspotTuning).duplicate()
	tuning.hotspot_combo_s = -1.0
	assert_array(Array(tuning.validate())).is_not_empty()
