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
	assert_float(t.bullet_speed).is_between(19.0, 35.0)
	assert_float(t.bullet_speed).is_greater(t.lob_speed)
	assert_float(t.gravity_scale).is_greater(0.0)
	assert_int(t.lead_iterations).is_greater(0)
	assert_float(t.lead_tolerance_s).is_greater(0.0)
	assert_float(t.lob_min_apex_m).is_greater(0.0)


func test_ball_gravity_scales_project_gravity() -> void:
	var t := PassTuning.new()
	t.gravity_scale = 2.0
	var base: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	assert_float(t.ball_gravity()).is_equal_approx(base * 2.0, 0.0001)


func test_throw_range_scales_with_the_rating_and_uses_the_tuned_default() -> void:
	var t := _tuning().duplicate() as PassTuning
	assert_array(Array(t.validate())).is_empty()
	assert_float(t.max_range_m(PlayerData.RATING_MIN)).is_equal(t.min_throw_range_m)
	assert_float(t.max_range_m(PlayerData.RATING_MAX)).is_equal(t.max_throw_range_m)
	assert_float(t.max_range_m(95)).is_between(48.0, 52.0)
	assert_float(t.max_range_m(95) - t.max_range_m(55)).is_greater(12.0)
	t.default_throw_power = 95
	assert_float(t.max_range_m()).is_equal(t.max_range_m(95))


func test_throw_range_tuning_rejects_nonpositive_reversed_and_nonfinite_limits() -> void:
	var t := _tuning().duplicate() as PassTuning
	t.min_throw_range_m = 0.0
	assert_array(Array(t.validate())).is_not_empty()
	t.min_throw_range_m = 28.0
	t.max_throw_range_m = 20.0
	assert_array(Array(t.validate())).is_not_empty()
	t.max_throw_range_m = INF
	assert_array(Array(t.validate())).is_not_empty()


func test_leading_a_runner_still_respects_the_horizontal_range() -> void:
	var t := _tuning()
	var target := Vector3(0, 1.5, 30)
	var velocity := Vector3(3.0, 0.0, 7.0)
	var cap := t.max_range_m(55)
	assert_bool(PassSolver.throw_to(QB, target, velocity, t, true, cap).valid).is_false()
	var underthrow := PassSolver.throw_to(QB, target, velocity, t, true, cap, true)
	assert_bool(underthrow.valid).is_true()
	var landing := PassSolver.position_at(QB, underthrow.velocity, t.ball_gravity(), underthrow.flight_time, t.air_drag)
	assert_float(Vector2(landing.x, landing.z).length()).is_equal_approx(cap, TOLERANCE_M)
	assert_float(landing.x).is_greater(0.0)


func test_position_at_matches_hand_worked_value() -> void:
	# 1 s after release at (3, 4, 0) m/s under 10 m/s^2: x = 3, y = 4 - 5 = -1.
	var p := PassSolver.position_at(Vector3.ZERO, Vector3(3, 4, 0), 10.0, 1.0)
	assert_vector(p).is_equal_approx(Vector3(3, -1, 0), Vector3(0.0001, 0.0001, 0.0001))


func test_bullet_lands_on_target_short_medium_deep() -> void:
	var t := _tuning()
	var g := t.ball_gravity()
	for target: Vector3 in [Vector3(4, 1.5, 8), Vector3(-6, 1.5, 20), Vector3(5, 1.5, 40)]:
		_assert_hits(PassSolver.solve(QB, target, t.bullet_speed, g, false), QB, t.bullet_speed, g)


func test_lands_on_target_above_and_below_release() -> void:
	var g := _tuning().ball_gravity()
	_assert_hits(PassSolver.solve(QB, Vector3(0, 3.0, 12), 24.0, g, false), QB, 24.0, g)
	_assert_hits(PassSolver.solve(QB, Vector3(0, 0.3, 12), 24.0, g, true), QB, 24.0, g)


func test_solve_high_and_low_roots_at_the_same_speed() -> void:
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
	var ball_then := PassSolver.position_at(QB, s.velocity, g, s.flight_time, t.air_drag)
	assert_float(ball_then.distance_to(receiver_then)).is_less(0.25)


func test_bullet_leads_a_receiver_at_turbo_speed() -> void:
	var t := _tuning()
	_assert_leads(t, Vector3(-4, 1.5, 12), Vector3(0, 0, TURBO_SPEED), false)
	_assert_leads(t, Vector3(6, 1.5, 20), Vector3(-TURBO_SPEED, 0, 0), false)


func test_unsettled_lead_is_rejected() -> void:
	var t: PassTuning = _tuning().duplicate()
	t.lead_iterations = 1
	t.lead_tolerance_s = 0.000001
	assert_bool(PassSolver.throw_to(QB, Vector3(0, 1.5, 12), Vector3(0, 0, TURBO_SPEED), t, false).valid).is_false()


func test_max_flight_time_rejects_long_hang_time() -> void:
	var t: PassTuning = _tuning().duplicate()
	t.max_flight_time = 0.5
	assert_bool(PassSolver.throw_to(QB, Vector3(0, 1.5, 18), Vector3.ZERO, t, true).valid).is_false()


# --- Lobs: downfield speed with a minimum apex (docs/decisions/0010) ---

func _peak(from: Vector3, s: PassSolution, g: float) -> float:
	return from.y + maxf(s.velocity.y, 0.0) * maxf(s.velocity.y, 0.0) / (2.0 * g)


func test_lob_lands_on_target_short_to_deep() -> void:
	var t := _tuning()
	var g := t.ball_gravity()
	for target: Vector3 in [Vector3(2, 1.5, 10), Vector3(-6, 1.5, 30), Vector3(4, 1.5, 50)]:
		var s := PassSolver.solve_lob(QB, target, t.lob_speed, g, t.lob_min_apex_m)
		assert_bool(s.valid).is_true()
		var landed := PassSolver.position_at(QB, s.velocity, g, s.flight_time)
		assert_float(landed.distance_to(target)).is_less(TOLERANCE_M)


func test_deep_lob_travels_at_ground_speed() -> void:
	var t := _tuning()
	var s := PassSolver.solve_lob(QB, Vector3(0, 1.5, 40), t.lob_speed, t.ball_gravity(), t.lob_min_apex_m)
	assert_bool(s.valid).is_true()
	assert_float(Vector2(s.velocity.x, s.velocity.z).length()).is_equal_approx(t.lob_speed, 0.001)
	assert_float(s.flight_time).is_equal_approx(40.0 / t.lob_speed, 0.001)


func test_40m_lob_matches_hand_worked_numbers() -> void:
	# 40 m at 16 m/s downfield under 9.8 x 1.15 gravity, released at 1.8 m and caught
	# at 1.8 m: T = 2.5 s, vy = g * T / 2 = 14.09 m/s, peak = 1.8 + vy^2 / 2g = 10.6 m.
	var g := 9.8 * 1.15
	var s := PassSolver.solve_lob(QB, Vector3(0, 1.8, 40), 16.0, g, 4.5)
	assert_float(s.flight_time).is_equal_approx(2.5, 0.001)
	assert_float(s.velocity.y).is_equal_approx(14.0875, 0.001)
	assert_float(_peak(QB, s, g)).is_equal_approx(10.605, 0.01)


func test_short_lob_floats_over_defenders() -> void:
	var t := _tuning()
	var g := t.ball_gravity()
	var target := Vector3(0, 1.5, 8)
	var s := PassSolver.solve_lob(QB, target, t.lob_speed, g, t.lob_min_apex_m)
	assert_bool(s.valid).is_true()
	assert_float(_peak(QB, s, g)).is_greater_equal(t.lob_min_apex_m - 0.001)
	# Floated higher, so slower downfield than the deep lob.
	assert_float(Vector2(s.velocity.x, s.velocity.z).length()).is_less(t.lob_speed)
	var landed := PassSolver.position_at(QB, s.velocity, g, s.flight_time)
	assert_float(landed.distance_to(target)).is_less(TOLERANCE_M)


func test_lob_is_higher_than_bullet() -> void:
	var t := _tuning()
	var g := t.ball_gravity()
	for target: Vector3 in [Vector3(0, 1.5, 8), Vector3(0, 1.5, 25), Vector3(0, 1.5, 45)]:
		var lob := PassSolver.solve_lob(QB, target, t.lob_speed, g, t.lob_min_apex_m)
		var bullet := PassSolver.solve(QB, target, t.bullet_speed, g, false)
		assert_bool(lob.valid and bullet.valid).is_true()
		assert_float(_peak(QB, lob, g)).is_greater(_peak(QB, bullet, g))


func test_lob_leads_a_deep_receiver_at_turbo() -> void:
	_assert_leads(_tuning(), Vector3(-4, 1.5, 15), Vector3(0, 0, TURBO_SPEED), true)
	_assert_leads(_tuning(), Vector3(8, 1.5, 30), Vector3(-3, 0, TURBO_SPEED), true)


func test_lob_reaches_a_receiver_coming_back() -> void:
	_assert_leads(_tuning(), Vector3(0, 1.5, 26), Vector3(0, 0, -6), true)


func test_lob_degenerate_inputs_are_invalid() -> void:
	var g := _tuning().ball_gravity()
	assert_bool(PassSolver.solve_lob(QB, QB, 16.0, g, 4.5).valid).is_false()
	assert_bool(PassSolver.solve_lob(QB, Vector3(0, 1.5, 10), 0.0, g, 4.5).valid).is_false()
	assert_bool(PassSolver.solve_lob(QB, Vector3(0, 1.5, 10), 16.0, 0.0, 4.5).valid).is_false()


func test_short_lob_matches_hand_worked_numbers() -> void:
	# 8 m lob from 1.8 m to 1.5 m under 9.8 x 1.15 gravity with a 4.5 m floor:
	# vy = sqrt(2 g (4.5 - 1.8)) = 7.801 m/s, T = (vy + sqrt(vy^2 + 2 g 0.3)) / g = 1.422 s,
	# and the peak is exactly the 4.5 m floor.
	var g := 9.8 * 1.15
	var s := PassSolver.solve_lob(QB, Vector3(0, 1.5, 8), 16.0, g, 4.5)
	assert_bool(s.valid).is_true()
	assert_float(s.velocity.y).is_equal_approx(7.801, 0.001)
	assert_float(s.flight_time).is_equal_approx(1.422, 0.001)
	var peak := QB.y + s.velocity.y * s.velocity.y / (2.0 * g)
	assert_float(peak).is_equal_approx(4.5, 0.001)


func test_close_high_catch_still_floats() -> void:
	# A jumping receiver 2 m away and 4.4 m up: without the rising check the ball
	# would be fired almost straight up and caught on the way up.
	var g := 9.8 * 1.15
	var target := Vector3(0, 4.4, 2)
	var s := PassSolver.solve_lob(QB, target, 16.0, g, 4.5)
	assert_bool(s.valid).is_true()
	# Caught on the way down, after the peak.
	assert_float(s.velocity.y - g * s.flight_time).is_less_equal(0.0)
	var landed := PassSolver.position_at(QB, s.velocity, g, s.flight_time)
	assert_float(landed.distance_to(target)).is_less(TOLERANCE_M)


func test_too_deep_lob_is_rejected_by_shipped_tuning() -> void:
	# 85 m at 16 m/s is 5.3 s in the air, over the 5 s max_flight_time.
	var t := _tuning()
	assert_bool(PassSolver.throw_to(QB, Vector3(0, 1.5, 85), Vector3.ZERO, t, true).valid).is_false()


func _assert_finite_lob_lands(from: Vector3, target: Vector3, min_apex: float) -> PassSolution:
	var g := 9.8 * 1.15
	var s := PassSolver.solve_lob(from, target, 16.0, g, min_apex)
	assert_bool(s.valid).is_true()
	assert_bool(s.velocity.is_finite() and is_finite(s.flight_time)).is_true()
	var landed := PassSolver.position_at(from, s.velocity, g, s.flight_time)
	assert_float(landed.distance_to(target)).is_less(TOLERANCE_M)
	return s


func test_lob_from_above_the_floor_is_finite() -> void:
	# A thrower above the 4.5 m floor (a future wall throw) used to get NaN.
	_assert_finite_lob_lands(Vector3(0, 6, 0), Vector3(0, 6.5, 1.5), 4.5)
	# Sanity check only: a downward lob takes the plain branch, never the float.
	_assert_finite_lob_lands(Vector3(0, 6, 0), Vector3(0, 1.5, 3), 4.5)


func test_lob_with_zero_min_apex_is_finite() -> void:
	_assert_finite_lob_lands(QB, Vector3(0, 2.5, 1.5), 0.0)
	# Sanity check only: this one takes the plain branch.
	_assert_finite_lob_lands(QB, Vector3(0, 1.5, 12), 0.0)


func test_close_target_above_the_floor_is_reachable() -> void:
	var s := _assert_finite_lob_lands(QB, Vector3(0, 5, 2), 4.5)
	# Caught at or after the peak (the target is the peak here, so allow rounding).
	assert_float(s.velocity.y - 9.8 * 1.15 * s.flight_time).is_less_equal(0.001)


func test_aerodynamic_drag_hits_target_and_slows_deep_pass() -> void:
	var t := _tuning()
	var g := t.ball_gravity()
	var target := Vector3(4, 1.5, 35)
	var s := PassSolver.solve(QB, target, t.bullet_speed, g, false, t.air_drag)
	assert_bool(s.valid).is_true()
	var landed := PassSolver.position_at(QB, s.velocity, g, s.flight_time, t.air_drag)
	assert_float(landed.distance_to(target)).is_less(0.05)
	var launch_flat := Vector2(s.velocity.x, s.velocity.z).length()
	var arrival := PassSolver.velocity_at(s.velocity, g, s.flight_time, t.air_drag)
	var arrival_flat := Vector2(arrival.x, arrival.z).length()
	assert_float(arrival_flat).is_less(launch_flat * 0.92)
