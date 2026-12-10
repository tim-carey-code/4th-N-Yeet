# Tests for MomentumTracker and MomentumTuning (issue #359).
extends GdUnitTestSuite

var _tuning: MomentumTuning
var _mom: MomentumTracker


func before_test() -> void:
	_tuning = (load("res://data/match/momentum_tuning.tres") as MomentumTuning).duplicate()
	_mom = MomentumTracker.new(_tuning)


func test_shipped_tuning_is_valid_and_bad_values_fail() -> void:
	assert_array(Array(_tuning.validate())).is_empty()
	var bad := _tuning.duplicate() as MomentumTuning
	bad.touchdown_swing = -0.1
	bad.electric_threshold = bad.warming_threshold
	assert_int(bad.validate().size()).is_equal(2)


func test_events_swing_momentum_and_hype_tiers_progress() -> void:
	assert_int(_mom.leading_team()).is_equal(-1)
	assert_int(_mom.hype_tier()).is_equal(MomentumTracker.Hype.QUIET)
	_mom.record_event(0, MomentumTracker.Event.TOUCHDOWN)
	assert_int(_mom.leading_team()).is_equal(0)
	assert_int(_mom.hype_tier()).is_equal(MomentumTracker.Hype.WARMING)
	_mom.record_event(0, MomentumTracker.Event.TURNOVER)
	_mom.record_event(0, MomentumTracker.Event.SACK)
	assert_int(_mom.hype_tier()).is_equal(MomentumTracker.Hype.DEAFENING)
	assert_float(_mom.value).is_less_equal(1.0)


func test_opposite_team_and_decay_pull_momentum_back_toward_zero() -> void:
	_mom.record_event(1, MomentumTracker.Event.TURNOVER)
	assert_int(_mom.leading_team()).is_equal(1)
	var before := _mom.value
	_mom.decay_play()
	assert_float(absf(_mom.value)).is_less(absf(before))
	_mom.reset()
	assert_float(_mom.value).is_equal(0.0)


func test_hype_swell_db_is_valid_and_grows_with_the_tier() -> void:
	var t := load("res://data/match/momentum_tuning.tres") as MomentumTuning
	assert_array(Array(t.validate())).is_empty()
	for i in 3:
		assert_float(t.hype_swell_db[i + 1]).is_greater(t.hype_swell_db[i])
	var bad := t.duplicate() as MomentumTuning
	bad.hype_swell_db = PackedFloat32Array([0.0, 1.0])
	assert_int(bad.validate().size()).is_greater_equal(1)
