# Tests for FranchiseInjuryTracker and FranchiseInjuryTuning (issue #360).
extends GdUnitTestSuite

var _tuning: FranchiseInjuryTuning
var _tracker: FranchiseInjuryTracker


func before_test() -> void:
	_tuning = (load("res://data/franchise/injury_tuning.tres") as FranchiseInjuryTuning).duplicate()
	_tracker = FranchiseInjuryTracker.new(_tuning)


func test_shipped_tuning_is_valid_and_bad_values_fail() -> void:
	assert_array(Array(_tuning.validate())).is_empty()
	var bad := _tuning.duplicate() as FranchiseInjuryTuning
	bad.base_injury_chance_per_game = 0.9
	bad.minor_weeks_out = 0
	bad.bruised_rating_penalty = 2
	assert_int(bad.validate().size()).is_equal(3)


func test_injuries_affect_availability_penalty_and_heal_over_weeks() -> void:
	_tracker.injure(7, FranchiseInjuryTracker.Status.OUT, 2, "Hamstring")
	_tracker.injure(12, FranchiseInjuryTracker.Status.BRUISED, 1, "Ribs")
	assert_bool(_tracker.is_available(7)).is_false()
	assert_bool(_tracker.is_available(12)).is_true()
	assert_int(_tracker.rating_penalty(12)).is_equal(_tuning.bruised_rating_penalty)
	var rec1 := _tracker.advance_week()
	assert_array(rec1).contains([12])
	assert_int(_tracker.status_of(12)).is_equal(FranchiseInjuryTracker.Status.HEALTHY)
	assert_int(_tracker.weeks_left(7)).is_equal(1)
	var rec2 := _tracker.advance_week()
	assert_array(rec2).contains([7])
	assert_bool(_tracker.is_available(7)).is_true()


func test_json_round_trip_preserves_entries() -> void:
	_tracker.injure(21, FranchiseInjuryTracker.Status.OUT, 3, "Shoulder")
	var raw := JSON.stringify(_tracker.to_dict())
	var restored := FranchiseInjuryTracker.from_dict(JSON.parse_string(raw), _tuning)
	assert_int(restored.status_of(21)).is_equal(FranchiseInjuryTracker.Status.OUT)
	assert_int(restored.weeks_left(21)).is_equal(3)
