# gdUnit4 tests for the Crush the Carrier CPU decisions.
extends GdUnitTestSuite

const HALF := Vector2(14.0, 30.0)


func test_hunters_lead_the_carrier() -> void:
	var p := CrushCarrierBrain.chase_point(Vector3(1.0, 0.0, 2.0), Vector3(4.0, 0.0, 0.0), 0.5)
	assert_vector(p).is_equal_approx(Vector3(3.0, 0.0, 2.0), Vector3.ONE * 0.001)


func test_carrier_runs_away_from_the_closest_hunter() -> void:
	var hunters: Array[Vector3] = [Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, -10.0)]
	var dir := CrushCarrierBrain.flee_direction(Vector3.ZERO, hunters, HALF, 4.0)
	assert_float(dir.length()).is_equal_approx(1.0, 0.001)
	# The near hunter is at +z, so he runs toward -z.
	assert_float(dir.z).is_less(-0.9)


func test_carrier_bends_off_a_wall() -> void:
	# Hunter chases him straight into the +x wall: the push turns him back inside.
	var hunters: Array[Vector3] = [Vector3(9.0, 0.0, 0.0)]
	var dir := CrushCarrierBrain.flee_direction(Vector3(13.5, 0.0, 0.0), hunters, HALF, 4.0)
	assert_float(dir.x).is_less(0.0)


func test_no_hunters_far_from_walls_stands_still() -> void:
	var dir := CrushCarrierBrain.flee_direction(Vector3.ZERO, [] as Array[Vector3], HALF, 4.0)
	assert_vector(dir).is_equal(Vector3.ZERO)


func test_nearest_hunter() -> void:
	var hunters: Array[Vector3] = [Vector3(5.0, 0.0, 0.0), Vector3(0.0, 0.0, 2.0)]
	var n := CrushCarrierBrain.nearest(Vector3.ZERO, hunters)
	assert_int(n["index"]).is_equal(1)
	assert_float(n["distance"]).is_equal_approx(2.0, 0.001)
	assert_int(CrushCarrierBrain.nearest(Vector3.ZERO, [] as Array[Vector3])["index"]).is_equal(-1)


func test_moves_fit_the_threat() -> void:
	var run := Vector3(0.0, 0.0, -6.0)  # running toward -z
	var Move := CrushCarrierBrain.Move
	# A diver: hurdle him.
	assert_int(CrushCarrierBrain.pick_move(Vector3.ZERO, run, Vector3(0.0, 0.0, -2.0), true, 0.1)).is_equal(Move.HURDLE)
	# Head on: stiff arm or spin.
	assert_int(CrushCarrierBrain.pick_move(Vector3.ZERO, run, Vector3(0.0, 0.0, -2.0), false, 0.1)).is_equal(Move.STIFF_ARM)
	assert_int(CrushCarrierBrain.pick_move(Vector3.ZERO, run, Vector3(0.0, 0.0, -2.0), false, 0.9)).is_equal(Move.SPIN)
	# From his right (+x when facing -z): juke left, and the other way round.
	assert_int(CrushCarrierBrain.pick_move(Vector3.ZERO, run, Vector3(2.0, 0.0, 0.0), false, 0.5)).is_equal(Move.JUKE_LEFT)
	assert_int(CrushCarrierBrain.pick_move(Vector3.ZERO, run, Vector3(-2.0, 0.0, 0.0), false, 0.5)).is_equal(Move.JUKE_RIGHT)
	# Standing still: spin.
	assert_int(CrushCarrierBrain.pick_move(Vector3.ZERO, Vector3.ZERO, Vector3(2.0, 0.0, 0.0), false, 0.5)).is_equal(Move.SPIN)


func test_lunge_reach_is_short_behind_a_runner_and_long_head_on() -> void:
	var hunter := Vector3.ZERO
	var carrier := Vector3(0.0, 0.0, -3.0)
	var away := CrushCarrierBrain.lunge_reach(hunter, carrier, Vector3(0.0, 0.0, -10.0), 11.0, 0.35, 1.6)
	var at_me := CrushCarrierBrain.lunge_reach(hunter, carrier, Vector3(0.0, 0.0, 10.0), 11.0, 0.35, 1.6)
	assert_float(away).is_less(2.0)
	assert_float(at_me).is_greater(8.0)


func test_hunters_fan_out_far_away_and_close_straight_in() -> void:
	var run := Vector3(0.0, 0.0, -8.0)
	var p := Vector3(0.0, 0.0, -10.0)
	var far := CrushCarrierBrain.flank_point(p, run, Vector3.ZERO, 1.0, 4.0, 12.0, 4.0)
	assert_float(far.x).is_equal_approx(4.0, 0.001)  # right of a -z run is +x
	var near := CrushCarrierBrain.flank_point(p, run, Vector3.ZERO, 1.0, 4.0, 3.0, 4.0)
	assert_vector(near).is_equal_approx(p, Vector3.ONE * 0.001)
	assert_float(CrushCarrierBrain.lead_for(5.0, 0.08, 1.0)).is_equal_approx(0.4, 0.001)
	assert_float(CrushCarrierBrain.lead_for(50.0, 0.08, 1.0)).is_equal_approx(1.0, 0.001)
