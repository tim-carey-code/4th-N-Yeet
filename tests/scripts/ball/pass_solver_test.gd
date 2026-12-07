# Tests for scripts/ball/pass_solver.gd and pass_tuning.gd.
extends GdUnitTestSuite

const TOLERANCE_M := 0.05
const QB := Vector3(0, 1.8, 0)
## Turbo top speed from GDD 04: 8.0 m/s x 1.2.
const TURBO_SPEED := 9.6


func _tuning() -> PassTuning:
	return load("res://data/rules/pass_tuning.tres")


## The solution lands on its target at its flight time and leaves at the asked speed.
func _assert_hits(s: PassSolution, from: Vector3, speed: float, gravity: float) -> void:
	assert_bool(s.valid).is_true()
	assert_float(s.velocity.length()).is_equal_approx(speed, 0.001)
	var landed := PassSolver.position_at(from, s.velocity, gravity, s.flight_time)
	assert_float(landed.distance_to(s.target)).is_less(TOLERANCE_M)


func _launch_angle_deg(s: PassSolution) -> float:
	return rad_to_deg(atan2(s.velocity.y, Vector2(s.velocity.x, s.velocity.z).length()))


func test_tuning_loads_with_values_in_gdd_ranges() -> void:
	var t := _tuning()
	assert_object(t).is_not_null()
	# GDD 04 ranges by rating; the exact values are tuned by feel.
	assert_float(t.lob_speed).is_between(13.0, 19.0)
	assert_float(t.bullet_speed).is_between(19.0, 28.0)
	assert_float(t.gravity_scale).is_greater(0.0)
	assert_int(t.lead_iterations).is_greater(0)
	assert_float(t.lead_tolerance_s).is_greater(0.0)


func test_ball_gravity_scales_project_gravity() -> void:
	var t := PassTuning.new()
	t.gravity_scale = 2.0
	var base: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	assert_float(t.ball_gravity()).is_equal_approx(base * 2.0, 0.0001)


func test_position_at_matches_hand_worked_value() -> void:
	# 1 s after release at (3, 4, 0) m/s under 10 m/s^2: x = 3, y = 4 - 5 = -1.
	var p := PassSolver.position_at(Vector3.ZERO, Vector3(3, 4, 0), 10.0, 1.0)
	assert_vector(p).is_equal_approx(Vector3(3, -1, 0), Vector3(0.0001, 0.0001, 0.0001))


func test_bullet_lands_on_target_short_medium_deep() -> void:
	var t := _tuning()
	var g := t.ball_gravity()
	for target: Vector3 in [Vector3(4, 1.5, 8), Vector3(-6, 1.5, 20), Vector3(5, 1.5, 40)]:
		_assert_hits(PassSolver.solve(QB, target, t.bullet_speed, g, false), QB, t.bullet_speed, g)


func test_lob_lands_on_target_short_and_medium() -> void:
	var t := _tuning()
	var g := t.ball_gravity()
	for target: Vector3 in [Vector3(2, 1.5, 8), Vector3(-5, 1.5, 18)]:
		_assert_hits(PassSolver.solve(QB, target, t.lob_speed, g, true), QB, t.lob_speed, g)


func test_lands_on_target_above_and_below_release() -> void:
	var g := _tuning().ball_gravity()
	_assert_hits(PassSolver.solve(QB, Vector3(0, 3.0, 12), 24.0, g, false), QB, 24.0, g)
	_assert_hits(PassSolver.solve(QB, Vector3(0, 0.3, 12), 24.0, g, true), QB, 24.0, g)


func test_high_root_is_the_lob_at_the_same_speed() -> void:
	var g := _tuning().ball_gravity()
	var target := Vector3(0, 1.8, 15)
	var high := PassSolver.solve(QB, target, 16.0, g, true)
	var low := PassSolver.solve(QB, target, 16.0, g, false)
	assert_bool(high.valid and low.valid).is_true()
	assert_float(_launch_angle_deg(high)).is_greater(45.0)
	assert_float(_launch_angle_deg(low)).is_less(45.0)
	assert_float(high.flight_time).is_greater(low.flight_time)
	assert_float(high.velocity.y).is_greater(low.velocity.y)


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


func _assert_leads(t: PassTuning, receiver: Vector3, running: Vector3, is_lob: bool) -> void:
	var g := t.ball_gravity()
	var s := PassSolver.throw_to(QB, receiver, running, t, is_lob)
	assert_bool(s.valid).is_true()
	var receiver_then := receiver + running * s.flight_time
	var ball_then := PassSolver.position_at(QB, s.velocity, g, s.flight_time)
	assert_float(ball_then.distance_to(receiver_then)).is_less(0.25)


func test_bullet_leads_a_receiver_at_turbo_speed() -> void:
	var t := _tuning()
	_assert_leads(t, Vector3(-4, 1.5, 12), Vector3(0, 0, TURBO_SPEED), false)
	_assert_leads(t, Vector3(6, 1.5, 20), Vector3(-TURBO_SPEED, 0, 0), false)


func test_lob_leads_a_slow_receiver() -> void:
	# Kept inside the lob's reach: at 16 m/s it can't go much past 22 m.
	_assert_leads(_tuning(), Vector3(-4, 1.5, 10), Vector3(4, 0, 2), true)


func test_lead_reaches_a_receiver_running_back_into_range() -> void:
	# Out of lob range now, but coming back toward the QB.
	_assert_leads(_tuning(), Vector3(0, 1.5, 26), Vector3(0, 0, -6), true)


func test_lead_out_of_reach_is_invalid() -> void:
	# A deep receiver at full turbo outruns any 16 m/s lob.
	assert_bool(PassSolver.throw_to(QB, Vector3(0, 1.5, 15), Vector3(0, 0, TURBO_SPEED), _tuning(), true).valid).is_false()


func test_unsettled_lead_is_rejected() -> void:
	var t: PassTuning = _tuning().duplicate()
	t.lead_iterations = 1
	t.lead_tolerance_s = 0.000001
	assert_bool(PassSolver.throw_to(QB, Vector3(0, 1.5, 12), Vector3(0, 0, TURBO_SPEED), t, false).valid).is_false()


func test_max_flight_time_rejects_long_hang_time() -> void:
	var t: PassTuning = _tuning().duplicate()
	t.max_flight_time = 0.5
	assert_bool(PassSolver.throw_to(QB, Vector3(0, 1.5, 18), Vector3.ZERO, t, true).valid).is_false()
