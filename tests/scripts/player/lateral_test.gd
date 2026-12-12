# Tests for scripts/player/lateral.gd and data/rules/lateral_tuning.tres (#31).
extends GdUnitTestSuite

const OFFENSE := 0
const DEFENSE := 1

var _t: LateralTuning
var _nodes: Array[Node] = []


func before_test() -> void:
	_t = load("res://data/rules/lateral_tuning.tres")


func after_test() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()


func _c(team: int, pos: Vector3, catching := 50) -> BallCatcher:
	var c := BallCatcher.new()
	c.team = team
	c.catching = catching
	add_child(c)
	c.global_position = pos
	_nodes.append(c)
	return c


func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r


func test_tuning_loads_valid() -> void:
	assert_array(Array(_t.validate())).is_empty()
	var bad: LateralTuning = _t.duplicate()
	bad.pitch_speed_mps = 0.0
	bad.loose_bounce = 1.5
	bad.catch_base = 0.9
	bad.catch_rating_weight = 0.3
	bad.level_tolerance_m = 2.0
	assert_int(bad.validate().size()).is_equal(4)


func test_loose_damping_and_cutoffs_reject_negatives() -> void:
	for key: String in ["loose_linear_damp", "loose_angular_damp", "loose_rest_speed_mps", "loose_bounce_gate_mps"]:
		var bad: LateralTuning = _t.duplicate()
		bad.set(key, -0.1)
		assert_int(bad.validate().size()).is_equal(1)
		bad.set(key, 0.0)
		assert_array(Array(bad.validate())).is_empty()


func test_picks_nearest_trailing_teammate() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	var far := _c(OFFENSE, Vector3(0, 0, 2))
	var near := _c(OFFENSE, Vector3(3, 0, 7))
	assert_object(Lateral.pick_target(carrier, [carrier, far, near], 1, _t)).is_same(near)


func test_level_teammate_is_allowed() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	var level := _c(OFFENSE, Vector3(5, 0, 10))
	assert_object(Lateral.pick_target(carrier, [level], 1, _t)).is_same(level)


func test_no_forward_pitches() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	var ahead := _c(OFFENSE, Vector3(1, 0, 10.4))
	assert_object(Lateral.pick_target(carrier, [ahead], 1, _t)).is_null()
	# A little ahead counts as level only when the tuning allows it.
	var loose: LateralTuning = _t.duplicate()
	loose.level_tolerance_m = LateralTuning.MAX_LEVEL_TOLERANCE_M
	assert_object(Lateral.pick_target(carrier, [ahead], 1, loose)).is_same(ahead)


func test_out_of_range_and_opponents_are_ignored() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	var far := _c(OFFENSE, Vector3(0, 0, 10 - _t.max_range_m - 1))
	var opp := _c(DEFENSE, Vector3(0, 0, 8))
	assert_object(Lateral.pick_target(carrier, [far, opp], 1, _t)).is_null()


func test_direction_flips_for_the_other_way() -> void:
	var carrier := _c(DEFENSE, Vector3(0, 0, 10))
	var toward_minus := _c(DEFENSE, Vector3(0, 0, 13))
	var toward_plus := _c(DEFENSE, Vector3(0, 0, 8))
	# Attacking -Z, "behind" is +Z.
	assert_object(Lateral.pick_target(carrier, [toward_minus, toward_plus], -1, _t)).is_same(toward_minus)


func test_catch_chance_follows_the_rating() -> void:
	var poor := _c(OFFENSE, Vector3.ZERO, 0)
	var good := _c(OFFENSE, Vector3.ZERO, 100)
	assert_float(Lateral.catch_chance(poor, _t)).is_equal_approx(_t.catch_base, 0.0001)
	assert_float(Lateral.catch_chance(good, _t)).is_equal_approx(_t.catch_base + _t.catch_rating_weight, 0.0001)


func test_scatter_is_seeded_and_grows_with_distance_and_pressure() -> void:
	var short_aim := Vector3(0, 1.5, -_t.max_range_m * 0.5)
	var long_aim := Vector3(0, 1.5, -_t.max_range_m)
	var short := Lateral.pitch_target(Vector3.ZERO, short_aim, 1, false, _t, _rng(9))
	var long := Lateral.pitch_target(Vector3.ZERO, long_aim, 1, false, _t, _rng(9))
	var pressured := Lateral.pitch_target(Vector3.ZERO, long_aim, 1, true, _t, _rng(9))
	var long_error := long.distance_to(long_aim)
	assert_vector(pressured).is_equal(Lateral.pitch_target(Vector3.ZERO, long_aim, 1, true, _t, _rng(9)))
	assert_float(long_error).is_greater(0.0)
	assert_float(short.distance_to(short_aim)).is_equal_approx(long_error * 0.5, 0.0001)
	assert_float(pressured.distance_to(long_aim)).is_equal_approx(long_error * _t.pitch_pressure_multiplier, 0.0001)
	assert_float(pressured.distance_to(long_aim)).is_less_equal(_t.pitch_scatter_m * _t.pitch_pressure_multiplier)


func test_level_pitches_stay_legal_in_both_directions_under_scatter() -> void:
	var from := Vector3(0, 1.5, 5)
	var aim := from + Vector3.RIGHT * _t.max_range_m
	for direction: int in [-1, 1]:
		for seed_value in 30:
			var forward_edge := aim + Vector3.BACK * LateralTuning.MAX_LEVEL_TOLERANCE_M * direction
			var landing := Lateral.pitch_target(from, forward_edge, direction, true, _t, _rng(seed_value))
			assert_float((landing.z - from.z) * direction).is_less_equal(0.001)
			assert_float(landing.distance_to(aim)).is_less_equal(_t.pitch_scatter_m * _t.pitch_pressure_multiplier)


func test_tuning_rejects_invalid_pitch_risk_values() -> void:
	var bad := _t.duplicate() as LateralTuning
	bad.pitch_min_rise_m = -1.0
	bad.pitch_scatter_m = INF
	bad.pitch_pressure_multiplier = 0.5
	assert_int(bad.validate().size()).is_equal(3)


func test_ai_pitches_only_when_threatened_with_a_target() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	var mate := _c(OFFENSE, Vector3(3, 0, 7))
	var always: LateralTuning = _t.duplicate()
	always.ai_lateral_chance = 1.0
	# Nobody near: no pitch.
	assert_bool(Lateral.ai_wants_lateral(carrier, [carrier, mate], 1, always, _rng(1))).is_false()
	var tackler := _c(DEFENSE, Vector3(0, 0, 10 + always.ai_threat_radius_m - 0.5))
	assert_bool(Lateral.ai_wants_lateral(carrier, [carrier, mate, tackler], 1, always, _rng(1))).is_true()
	# Threatened but nobody to pitch to.
	assert_bool(Lateral.ai_wants_lateral(carrier, [carrier, tackler], 1, always, _rng(1))).is_false()


func test_ai_odds_match_the_tuning() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	var mate := _c(OFFENSE, Vector3(3, 0, 7))
	var tackler := _c(DEFENSE, Vector3(1, 0, 11))
	var r := _rng(5)
	var yes := 0
	for i in 2000:
		if Lateral.ai_wants_lateral(carrier, [carrier, mate, tackler], 1, _t, r):
			yes += 1
	assert_float(yes / 2000.0).is_equal_approx(_t.ai_lateral_chance, 0.03)
