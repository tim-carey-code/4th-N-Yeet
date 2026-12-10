# Tests for FranchiseChemistry and FranchiseChemistryTuning (issue #343).
extends GdUnitTestSuite

var _tuning: FranchiseChemistryTuning
var _chem: FranchiseChemistry


func before_test() -> void:
	_tuning = (load("res://data/franchise/chemistry_tuning.tres") as FranchiseChemistryTuning).duplicate()
	_chem = FranchiseChemistry.new(_tuning)


func test_shipped_tuning_is_valid_and_bad_values_are_caught() -> void:
	assert_array(Array(_tuning.validate())).is_empty()
	var bad := _tuning.duplicate() as FranchiseChemistryTuning
	bad.max_morale = 0
	bad.cold_threshold = 2
	bad.on_fire_threshold = bad.hot_threshold
	assert_int(bad.validate().size()).is_greater_equal(3)


func test_wins_and_touchdowns_heat_up_starters_while_benching_cools_players() -> void:
	var starters: Array[int] = [7, 12]
	var bench: Array[int] = [99]
	for i in 3:
		_chem.record_game(true, false, starters, bench, {7: 1})
	assert_int(_chem.team_streak).is_equal(3)
	assert_int(_chem.form_of(7)).is_equal(FranchiseChemistry.Form.ON_FIRE)
	assert_int(_chem.match_rating_shift(7)).is_equal(
		_tuning.on_fire_rating_shift + _tuning.team_streak_rating_shift)
	assert_int(_chem.form_of(12)).is_equal(FranchiseChemistry.Form.HOT)
	assert_int(_chem.get_morale(99)).is_equal(-3)


func test_losses_cool_starters_into_cold_form() -> void:
	var starters: Array[int] = [7]
	var empty: Array[int] = []
	for i in 3:
		_chem.record_game(false, false, starters, empty)
	assert_int(_chem.team_streak).is_equal(-3)
	assert_int(_chem.form_of(7)).is_equal(FranchiseChemistry.Form.COLD)
	assert_int(_chem.match_rating_shift(7)).is_equal(
		_tuning.cold_rating_shift - _tuning.team_streak_rating_shift)
	# Tie leaves team_streak untouched.
	_chem.record_game(false, true, starters, empty)
	assert_int(_chem.team_streak).is_equal(-3)


func test_offseason_builds_tenure_chemistry_and_prunes_departed_players() -> void:
	var starters: Array[int] = [7, 12]
	var empty: Array[int] = []
	_chem.record_game(true, false, starters, empty, {7: 2})
	_chem.advance_offseason([7])
	_chem.advance_offseason([7])
	assert_int(_chem.get_tenure(7)).is_equal(2)
	assert_int(_chem.get_tenure(12)).is_equal(0)
	assert_int(_chem.get_morale(12)).is_equal(0)
	# 2 seasons of tenure -> +1 chemistry bonus even at neutral morale.
	assert_int(_chem.match_rating_shift(7)).is_greater_equal(1)
	# ±1 morale decays all the way to 0 on offseason.
	_chem.morale[7] = 1
	_chem.morale[99] = -1
	_chem.advance_offseason([7, 99])
	assert_int(_chem.get_morale(7)).is_equal(0)
	assert_int(_chem.get_morale(99)).is_equal(0)


func test_json_round_trip_preserves_state() -> void:
	_chem.record_game(true, false, [7], [99], {7: 2})
	_chem.advance_offseason([7, 99])
	_chem.record_game(true, false, [7], [99])
	var raw := JSON.stringify(_chem.to_dict())
	var restored := FranchiseChemistry.from_dict(JSON.parse_string(raw), _tuning)
	assert_int(restored.team_streak).is_equal(_chem.team_streak)
	assert_int(restored.get_morale(7)).is_equal(_chem.get_morale(7))
	assert_int(restored.get_tenure(7)).is_equal(_chem.get_tenure(7))
	assert_int(restored.get_morale(99)).is_equal(_chem.get_morale(99))
