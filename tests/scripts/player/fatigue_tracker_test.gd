# Tests for FatigueTracker and FatigueTuning (issue #354, GDD 05).
extends GdUnitTestSuite

var _tuning: FatigueTuning
var _tracker: FatigueTracker


func before_test() -> void:
	_tuning = (load("res://data/players/fatigue_tuning.tres") as FatigueTuning).duplicate()
	_tracker = FatigueTracker.new(10, _tuning)


func test_shipped_tuning_is_valid_and_bad_values_fail() -> void:
	assert_array(Array(_tuning.validate())).is_empty()
	var bad := _tuning.duplicate() as FatigueTuning
	bad.turbo_fatigue_per_s = -0.1
	bad.min_speed_scale = 0.2
	bad.auto_sub_threshold = 1.5
	assert_int(bad.validate().size()).is_equal(3)


func test_turbo_drain_lowers_energy_and_applies_speed_and_refill_penalties() -> void:
	assert_float(_tracker.speed_scale(0)).is_equal(1.0)
	assert_float(_tracker.turbo_refill_scale(0)).is_equal(1.0)
	# Drain player 0 all the way to 0.0 energy.
	_tracker.drain_turbo(0, 30.0, 50.0)
	assert_float(_tracker.get_energy(0)).is_equal(0.0)
	assert_float(_tracker.speed_scale(0)).is_equal_approx(_tuning.min_speed_scale, 0.0001)
	assert_float(_tracker.turbo_refill_scale(0)).is_equal_approx(_tuning.min_turbo_refill_scale, 0.0001)
	# High stamina drains slower than average stamina.
	_tracker.drain_turbo(1, 5.0, 90.0)
	_tracker.drain_turbo(2, 5.0, 50.0)
	assert_float(_tracker.get_energy(1)).is_greater(_tracker.get_energy(2))


func test_bench_players_recover_rapidly_between_plays() -> void:
	_tracker.drain_turbo(7, 20.0, 50.0)
	var low := _tracker.get_energy(7)
	assert_float(low).is_less(0.3)
	_tracker.end_play([0, 1, 2], [7])
	assert_float(_tracker.get_energy(7)).is_equal_approx(low + _tuning.bench_recovery_per_play, 0.001)
	_tracker.end_play([0, 1, 2], [7])
	_tracker.end_play([0, 1, 2], [7])
	assert_float(_tracker.get_energy(7)).is_equal(1.0)


func test_auto_sub_recommends_swapping_below_forty_percent() -> void:
	# Starter 0 drops below 40%; starter 1 stays fresh; bench 7 is at 100%.
	_tracker.drain_turbo(0, 16.0, 50.0)
	assert_float(_tracker.get_energy(0)).is_less(_tuning.auto_sub_threshold)
	var swaps := _tracker.recommend_auto_subs([0, 1, 2], [7, 8])
	assert_int(swaps.size()).is_equal(1)
	assert_int(int(swaps[0]["out"])).is_equal(0)
	assert_int(int(swaps[0]["in"])).is_equal(7)
	# No swap if bench player is also exhausted.
	_tracker.drain_turbo(7, 25.0, 50.0)
	_tracker.drain_turbo(8, 25.0, 50.0)
	assert_array(_tracker.recommend_auto_subs([0, 1, 2], [7, 8])).is_empty()
