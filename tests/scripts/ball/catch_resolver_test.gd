# Tests for scripts/ball/catch_resolver.gd: who gets the ball when a pass arrives.
extends GdUnitTestSuite

const TUNING := "res://data/rules/ball_tuning.tres"
const OFFENSE := 0
const DEFENSE := 1

var _tuning: BallTuning
var _nodes: Array[Node] = []


func before_test() -> void:
	_tuning = load(TUNING)


func after_test() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()


func _catcher(team: int, pos: Vector3, catching := 50) -> BallCatcher:
	var c := BallCatcher.new()
	c.team = team
	c.catching = catching
	add_child(c)
	c.global_position = pos
	_nodes.append(c)
	return c


func _rng(seed_value: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r


func _rate(result: int, ball: Vector3, catchers: Array, rolls := 2000) -> float:
	var r := _rng(7)
	var hits := 0
	for i in rolls:
		if CatchResolver.resolve(ball, OFFENSE, catchers, _tuning, r)["result"] == result:
			hits += 1
	return float(hits) / rolls


func test_tuning_loads_valid() -> void:
	assert_array(Array(_tuning.validate())).is_empty()
	assert_float(_tuning.hold_threshold_s).is_greater(0.0)


func test_nobody_near_is_incomplete() -> void:
	var far := _catcher(OFFENSE, Vector3(10, 0, 10))
	var out := CatchResolver.resolve(Vector3(0, 1.5, 0), OFFENSE, [far], _tuning, _rng(1))
	assert_int(out["result"]).is_equal(CatchResolver.Result.INCOMPLETE)
	assert_object(out["catcher"]).is_null()


func test_ball_over_the_hands_is_out_of_reach() -> void:
	var c := _catcher(OFFENSE, Vector3.ZERO, 100)
	assert_object(CatchResolver.nearest_eligible(Vector3(0, c.reach_m + 0.1, 0), [c], _tuning, OFFENSE, true)).is_null()
	assert_object(CatchResolver.nearest_eligible(Vector3(0, c.reach_m - 0.1, 0), [c], _tuning, OFFENSE, true)).is_same(c)
	# Just outside the catch radius, flat distance.
	assert_object(CatchResolver.nearest_eligible(Vector3(_tuning.catch_radius_m + 0.05, 1.5, 0), [c], _tuning, OFFENSE, true)).is_null()


func test_open_receiver_catches_at_the_rated_chance() -> void:
	var good := _catcher(OFFENSE, Vector3.ZERO, 100)
	var expected := CatchResolver.catch_chance(good, false, _tuning)
	assert_float(expected).is_equal_approx(_tuning.catch_base + _tuning.catch_rating_weight, 0.0001)
	# Off the numbers (outside the sure-hands radius), the rating decides.
	assert_float(_rate(CatchResolver.Result.CATCH, Vector3(1.2, 1.5, 0), [good])).is_equal_approx(expected, 0.03)


func test_better_hands_catch_more() -> void:
	var poor := _catcher(OFFENSE, Vector3.ZERO, 10)
	var poor_rate := _rate(CatchResolver.Result.CATCH, Vector3(1.2, 1.5, 0), [poor])
	poor.catching = 95
	var good_rate := _rate(CatchResolver.Result.CATCH, Vector3(1.2, 1.5, 0), [poor])
	assert_float(good_rate).is_greater(poor_rate + 0.2)


func test_lone_defender_can_intercept() -> void:
	var d := _catcher(DEFENSE, Vector3.ZERO, 80)
	var rate := _rate(CatchResolver.Result.INTERCEPTION, Vector3(0, 1.5, 0), [d])
	assert_float(rate).is_equal_approx(CatchResolver.interception_chance(d, false, _tuning), 0.03)
	assert_float(rate).is_greater(0.0)


func test_contested_balls_are_caught_less_and_can_be_picked() -> void:
	var r := _catcher(OFFENSE, Vector3.ZERO, 80)
	var open_rate := _rate(CatchResolver.Result.CATCH, Vector3(0, 1.5, 0), [r])
	var d := _catcher(DEFENSE, Vector3(0.5, 0, 0), 80)
	var contested_rate := _rate(CatchResolver.Result.CATCH, Vector3(0, 1.5, 0), [r, d])
	var pick_rate := _rate(CatchResolver.Result.INTERCEPTION, Vector3(0, 1.5, 0), [r, d])
	assert_float(contested_rate).is_less(open_rate - 0.1)
	assert_float(pick_rate).is_greater(0.0)
	assert_float(pick_rate).is_less(_rate(CatchResolver.Result.INTERCEPTION, Vector3(0, 1.5, 0), [d]))


func test_nearest_receiver_gets_the_ball() -> void:
	var near := _catcher(OFFENSE, Vector3(0.3, 0, 0), 100)
	var far := _catcher(OFFENSE, Vector3(1.2, 0, 0), 100)
	assert_object(CatchResolver.nearest_eligible(Vector3(0, 1.5, 0), [far, near], _tuning, OFFENSE, true)).is_same(near)


func test_same_seed_same_result() -> void:
	var c := _catcher(OFFENSE, Vector3.ZERO, 50)
	var a := CatchResolver.resolve(Vector3(0, 1.5, 0), OFFENSE, [c], _tuning, _rng(42))
	var b := CatchResolver.resolve(Vector3(0, 1.5, 0), OFFENSE, [c], _tuning, _rng(42))
	assert_int(a["result"]).is_equal(b["result"])


func test_freed_and_foreign_entries_are_skipped() -> void:
	var gone := _catcher(OFFENSE, Vector3.ZERO)
	_nodes.erase(gone)
	gone.get_parent().remove_child(gone)
	gone.free()
	var ok := _catcher(OFFENSE, Vector3(0.2, 0, 0))
	var picked := CatchResolver.nearest_eligible(Vector3(0, 1.5, 0), [gone, null, 5, auto_free(Node3D.new()), ok], _tuning, OFFENSE, true)
	assert_object(picked).is_same(ok)


# --- Proximity decides contested balls (#264) ---

func _contested_rate(result: int, receiver_frac: float, defender_frac: float, rolls := 4000) -> float:
	var r := _rng(11)
	var hits := 0
	for i in rolls:
		if CatchResolver.roll(50.0, 50.0, _tuning, r, receiver_frac, defender_frac) == result:
			hits += 1
	return float(hits) / rolls


func test_defender_on_the_ball_picks_it_far_more_than_one_at_the_edge() -> void:
	var near := _contested_rate(CatchResolver.Result.INTERCEPTION, 1.0, 0.0)
	var far := _contested_rate(CatchResolver.Result.INTERCEPTION, 0.0, 1.0)
	assert_float(near).is_greater(far + 0.3)
	var catch_near := _contested_rate(CatchResolver.Result.CATCH, 0.0, 1.0)
	var catch_far := _contested_rate(CatchResolver.Result.CATCH, 1.0, 0.0)
	assert_float(catch_near).is_greater(catch_far + 0.2)


func test_equal_distances_match_the_old_odds() -> void:
	var r1 := _rng(5)
	var r2 := _rng(5)
	for i in 200:
		assert_int(CatchResolver.roll(60.0, 40.0, _tuning, r1, 0.6, 0.6)) \
			.is_equal(CatchResolver.roll(60.0, 40.0, _tuning, r2))


func test_uncontested_rolls_ignore_distance_off_the_numbers() -> void:
	# Outside the sure-hands radius, how far off the ball is does not matter.
	var a := _rng(3)
	var b := _rng(3)
	var off := (_tuning.clean_catch_radius_m + 0.05) / _tuning.catch_radius_m
	for i in 200:
		assert_int(CatchResolver.roll(60.0, -1.0, _tuning, a, 1.0, 0.0)) \
			.is_equal(CatchResolver.roll(60.0, -1.0, _tuning, b, off, 1.0))


func test_chances_stay_between_zero_and_one() -> void:
	for edge: float in [-1.0, 0.0, 1.0]:
		for rating: float in [0.0, 100.0]:
			assert_float(CatchResolver.catch_chance_for(rating, true, _tuning, edge)).is_between(0.0, 1.0)
			assert_float(CatchResolver.interception_chance_for(rating, true, _tuning, edge)).is_between(0.0, 1.0)


func test_resolve_favors_the_catcher_standing_closer_to_the_ball() -> void:
	var ball := Vector3(0, 1.5, 0)
	var r_near := _catcher(OFFENSE, Vector3(0.1, 0, 0))
	var d_far := _catcher(DEFENSE, Vector3(1.4, 0, 0))
	var catch_a := _rate(CatchResolver.Result.CATCH, ball, [r_near, d_far])
	r_near.global_position = Vector3(1.4, 0, 0)
	d_far.global_position = Vector3(0.1, 0, 0)
	var catch_b := _rate(CatchResolver.Result.CATCH, ball, [r_near, d_far])
	assert_float(catch_a).is_greater(catch_b + 0.2)


## Weather (#378): catch_scale multiplies the receiver's catch chance.
func test_catch_scale_lowers_the_catch_rate_and_one_changes_nothing() -> void:
	var good := _catcher(OFFENSE, Vector3.ZERO, 100)
	var spot := Vector3(0, 1.5, 0)
	var plain := _rate(CatchResolver.Result.CATCH, spot, [good])
	var r1 := _rng(7)
	var same := 0
	var r2 := _rng(7)
	for i in 500:
		var a: int = CatchResolver.resolve(spot, OFFENSE, [good], _tuning, r1)["result"]
		var b: int = CatchResolver.resolve(spot, OFFENSE, [good], _tuning, r2, 1.0)["result"]
		if a == b:
			same += 1
	assert_int(same).is_equal(500)
	var r3 := _rng(7)
	var wet := 0
	for i in 2000:
		if CatchResolver.resolve(spot, OFFENSE, [good], _tuning, r3, 0.5)["result"] == CatchResolver.Result.CATCH:
			wet += 1
	assert_float(float(wet) / 2000.0).is_equal_approx(plain * 0.5, 0.04)


# --- Multi-coverage breakups (#417) ---

func test_ball_tuning_rejects_invalid_multi_coverage_values() -> void:
	for key: String in ["extra_defender_catch_penalty", "extra_defender_int_bonus",
			"min_contested_catch_chance"]:
		var bad_neg := _tuning.duplicate() as BallTuning
		bad_neg.set(key, -0.05)
		assert_array(Array(bad_neg.validate())).is_not_empty()
		var bad_high := _tuning.duplicate() as BallTuning
		bad_high.set(key, 1.05)
		assert_array(Array(bad_high.validate())).is_not_empty()


func test_eligible_count_counts_only_eligible_defenders_in_radius() -> void:
	var ball := Vector3(0, 1.5, 0)
	var r := _catcher(OFFENSE, Vector3.ZERO, 80)
	var d1 := _catcher(DEFENSE, Vector3(0.3, 0, 0), 60)
	var d2 := _catcher(DEFENSE, Vector3(-0.6, 0, 0), 60)
	var d_far := _catcher(DEFENSE, Vector3(_tuning.catch_radius_m + 0.2, 0, 0), 60)
	var d_short := _catcher(DEFENSE, Vector3(0, 0, 0.4), 60)
	d_short.reach_m = 1.0
	var catchers := [r, d1, d2, d_far, d_short]
	assert_int(CatchResolver.eligible_count(ball, catchers, _tuning, OFFENSE, false)).is_equal(2)
	assert_int(CatchResolver.eligible_count(ball, catchers, _tuning, OFFENSE, true)).is_equal(1)


func test_double_and_triple_coverage_lower_catch_rate_and_boost_ints() -> void:
	var ball := Vector3(0, 1.5, 0)
	var r := _catcher(OFFENSE, Vector3.ZERO, 85)
	var d1 := _catcher(DEFENSE, Vector3(0.4, 0, 0), 60)
	var d2 := _catcher(DEFENSE, Vector3(-0.4, 0, 0), 60)
	var d3 := _catcher(DEFENSE, Vector3(0, 0, 0.4), 60)

	var single_catch := _rate(CatchResolver.Result.CATCH, ball, [r, d1])
	var double_catch := _rate(CatchResolver.Result.CATCH, ball, [r, d1, d2])
	var triple_catch := _rate(CatchResolver.Result.CATCH, ball, [r, d1, d2, d3])

	var single_int := _rate(CatchResolver.Result.INTERCEPTION, ball, [r, d1])
	var double_int := _rate(CatchResolver.Result.INTERCEPTION, ball, [r, d1, d2])
	var triple_int := _rate(CatchResolver.Result.INTERCEPTION, ball, [r, d1, d2, d3])

	assert_float(double_catch).is_less(single_catch - 0.1)
	assert_float(triple_catch).is_less(double_catch - 0.05)
	assert_float(double_int).is_greater(single_int + 0.03)
	assert_float(triple_int).is_greater(double_int + 0.03)


func test_triple_coverage_still_allows_rare_catches_via_floor() -> void:
	assert_float(CatchResolver.catch_chance_for(0.0, true, _tuning, 0.0, 2)) \
		.is_equal_approx(_tuning.min_contested_catch_chance, 0.0001)


func test_extra_defenders_never_raise_low_base_catch_chance() -> void:
	var low := _tuning.duplicate() as BallTuning
	low.catch_base = low.contested_catch_penalty + 0.02
	low.catch_rating_weight = 0.0
	low.min_contested_catch_chance = 0.10
	var single := CatchResolver.catch_chance_for(0.0, true, low, 0.0, 0)
	var doubled := CatchResolver.catch_chance_for(0.0, true, low, 0.0, 1)
	assert_float(single).is_equal_approx(0.02, 0.0001)
	assert_float(doubled).is_less_equal(single)
	var ball := Vector3(0, 1.5, 0)
	var r := _catcher(OFFENSE, Vector3(0.5, 0, 0), 40)
	var d1 := _catcher(DEFENSE, Vector3(0.1, 0, 0), 50)
	var d2 := _catcher(DEFENSE, Vector3(-0.2, 0, 0), 50)
	var d3 := _catcher(DEFENSE, Vector3(0, 0, 0.2), 50)
	var triple_catch := _rate(CatchResolver.Result.CATCH, ball, [r, d1, d2, d3], 4000)
	assert_float(triple_catch).is_greater(0.01)
	assert_float(triple_catch).is_less(0.25)


func test_open_on_target_ball_is_a_sure_catch_whatever_the_rating() -> void:
	var stone := _catcher(OFFENSE, Vector3.ZERO, 0)
	assert_float(_tuning.clean_catch_chance).is_greater_equal(0.9)
	var rate := _rate(CatchResolver.Result.CATCH, Vector3(0.3, 1.5, 0), [stone])
	assert_float(rate).is_greater_equal(_tuning.clean_catch_chance - 0.02)
	# Off the numbers, the same receiver drops plenty.
	assert_float(_rate(CatchResolver.Result.CATCH, Vector3(1.2, 1.5, 0), [stone])).is_less(0.7)


func test_sure_hands_never_apply_to_a_contested_ball() -> void:
	var wr := _catcher(OFFENSE, Vector3.ZERO, 0)
	var db := _catcher(DEFENSE, Vector3(1.0, 0, 0), 0)
	var rate := _rate(CatchResolver.Result.CATCH, Vector3(0.3, 1.5, 0), [wr, db])
	assert_float(rate).is_less(_tuning.clean_catch_chance - 0.1)


func test_sure_hands_off_when_the_radius_is_zero() -> void:
	_tuning = _tuning.duplicate()
	_tuning.clean_catch_radius_m = 0.0
	var stone := _catcher(OFFENSE, Vector3.ZERO, 0)
	assert_float(_rate(CatchResolver.Result.CATCH, Vector3(0.3, 1.5, 0), [stone])).is_equal_approx(_tuning.catch_base, 0.03)


func test_contested_catch_chance_never_exceeds_open_catch_chance() -> void:
	for rating: float in [40.0, 60.0, 80.0, 99.0]:
		var open_chance := CatchResolver.catch_chance_for(rating, false, _tuning)
		for edge: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var contested := CatchResolver.catch_chance_for(rating, true, _tuning, edge)
			assert_float(contested).is_less_equal(open_chance + 0.0001)
	assert_float(CatchResolver.catch_chance_for(60.0, true, _tuning, 0.0)) \
			.is_equal_approx(CatchResolver.catch_chance_for(60.0, false, _tuning) - _tuning.contested_catch_penalty, 0.0001)
	assert_float(CatchResolver.catch_chance_for(60.0, true, _tuning, -1.0)) \
			.is_greater(CatchResolver.catch_chance_for(60.0, true, _tuning, 1.0))
