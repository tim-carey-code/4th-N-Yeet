# Tests for scripts/ball/pass_solver.gd and pass_tuning.gd.
extends GdUnitTestSuite

const TOLERANCE_M := 0.05
const QB := Vector3(0, 1.8, 0)


func _tuning() -> PassTuning:
	return load("res://data/rules/pass_tuning.tres")


func _lands_on_target(s: PassSolution, from: Vector3, gravity: float) -> void:
	assert_bool(s.valid).is_true()
	var landed := PassSolver.position_at(from, s.velocity, gravity, s.flight_time)
	assert_float(landed.distance_to(s.target)).is_less(TOLERANCE_M)


func test_tuning_has_gdd_values() -> void:
	var t := _tuning()
	assert_object(t).is_not_null()
	assert_float(t.lob_speed).is_equal(16.0)
	assert_float(t.bullet_speed).is_equal(24.0)
	assert_float(t.gravity_scale).is_equal(1.15)
	assert_float(t.ball_gravity()).is_equal_approx(9.8 * 1.15, 0.001)


func test_bullet_lands_on_target_short_medium_deep() -> void:
	var g := _tuning().ball_gravity()
	for target: Vector3 in [Vector3(4, 1.5, 8), Vector3(-6, 1.5, 20), Vector3(5, 1.5, 40)]:
		_lands_on_target(PassSolver.solve(QB, target, 24.0, g, false), QB, g)


func test_lob_lands_on_target_short_and_medium() -> void:
	var g := _tuning().ball_gravity()
	for target: Vector3 in [Vector3(2, 1.5, 8), Vector3(-5, 1.5, 18)]:
		_lands_on_target(PassSolver.solve(QB, target, 16.0, g, true), QB, g)


func test_lands_on_target_above_and_below_release() -> void:
	var g := _tuning().ball_gravity()
	_lands_on_target(PassSolver.solve(QB, Vector3(0, 3.0, 12), 24.0, g, false), QB, g)
	_lands_on_target(PassSolver.solve(QB, Vector3(0, 0.3, 12), 24.0, g, true), QB, g)


func test_lob_is_higher_and_slower_than_bullet() -> void:
	var g := _tuning().ball_gravity()
	var target := Vector3(0, 1.5, 15)
	var lob := PassSolver.solve(QB, target, 16.0, g, true)
	var bullet := PassSolver.solve(QB, target, 24.0, g, false)
	assert_bool(lob.valid and bullet.valid).is_true()
	assert_float(lob.velocity.y).is_greater(bullet.velocity.y)
	assert_float(lob.flight_time).is_greater(bullet.flight_time)


func test_out_of_range_is_invalid() -> void:
	var g := _tuning().ball_gravity()
	# Flat-ground range of a 16 m/s throw at 1.15x gravity is about 22.7 m.
	assert_bool(PassSolver.solve(QB, Vector3(0, 1.8, 60), 16.0, g, true).valid).is_false()
	assert_bool(PassSolver.solve(QB, Vector3(0, 1.8, 60), 16.0, g, false).valid).is_false()


func test_degenerate_inputs_are_invalid() -> void:
	var g := _tuning().ball_gravity()
	assert_bool(PassSolver.solve(QB, QB, 24.0, g, false).valid).is_false()
	assert_bool(PassSolver.solve(QB, Vector3(0, 1.5, 10), 0.0, g, false).valid).is_false()
	assert_bool(PassSolver.solve(QB, Vector3(0, 1.5, 10), 24.0, 0.0, false).valid).is_false()


func test_lead_hits_a_moving_receiver() -> void:
	var t := _tuning()
	var g := t.ball_gravity()
	# Kept inside the lob's reach: at 16 m/s it can't go much past 22 m.
	var receiver := Vector3(-4, 1.5, 10)
	var running := Vector3(4, 0, 2)
	for is_lob: bool in [true, false]:
		var s := PassSolver.throw_to(QB, receiver, running, t, is_lob)
		assert_bool(s.valid).is_true()
		var receiver_then := receiver + running * s.flight_time
		var ball_then := PassSolver.position_at(QB, s.velocity, g, s.flight_time)
		assert_float(ball_then.distance_to(receiver_then)).is_less(TOLERANCE_M)


func test_max_flight_time_rejects_long_hang_time() -> void:
	var t: PassTuning = _tuning().duplicate()
	t.max_flight_time = 0.5
	assert_bool(PassSolver.throw_to(QB, Vector3(0, 1.5, 18), Vector3.ZERO, t, true).valid).is_false()
