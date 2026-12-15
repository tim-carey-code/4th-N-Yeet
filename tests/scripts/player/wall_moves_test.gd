# Tests for scripts/player/wall_moves.gd and scripts/player/wall_move_tuning.gd
# (issue #29): when a wall run may start, the run arc, the wall jump height and
# the chain-link bounce. Numbers come from the tuning data, not hard-coded.
extends GdUnitTestSuite

const TUNING_PATH := "res://data/players/wall_move_tuning.tres"
const MOVE_TUNING_PATH := "res://data/players/movement_tuning.tres"
const DT := 1.0 / 60.0
## Wall along Z on the +X side: its normal points back at the player (-X).
const NORMAL := Vector3(-1, 0, 0)
const CONCRETE := ArenaData.WallSurface.CONCRETE

var _tuning: WallMoveTuning
var _top_speed: float
var _gravity: float
var _wall: WallMoves


func before_test() -> void:
	_tuning = (load(TUNING_PATH) as WallMoveTuning).duplicate() as WallMoveTuning
	var move := load(MOVE_TUNING_PATH) as MovementTuning
	_top_speed = move.top_speed_mps
	_gravity = move.gravity_mps2
	_wall = WallMoves.new(_tuning, _gravity)


## A run at angle_deg to the wall's face (positive = toward it), at speed.
func _run_at(angle_deg: float, speed: float) -> Vector3:
	var a := deg_to_rad(angle_deg)
	return Vector3(sin(a), 0, cos(a)) * speed


func _check(velocity: Vector3, surface: int = CONCRETE, allowed: bool = true, on_ground: bool = true) -> WallMoves.Check:
	return _wall.check_wall_run(velocity, NORMAL, surface, allowed, on_ground, _top_speed)


func test_data_file_is_valid() -> void:
	var tuning := load(TUNING_PATH) as WallMoveTuning
	assert_object(tuning).is_not_null()
	assert_array(Array(tuning.validate())).is_empty()


func test_data_file_matches_gdd_values() -> void:
	var tuning := load(TUNING_PATH) as WallMoveTuning
	assert_float(tuning.max_approach_angle_deg).is_equal_approx(45.0, 0.001)
	assert_float(tuning.wall_reach_m).is_equal_approx(1.15, 0.001)
	assert_float(tuning.wall_run_peak_height_m).is_equal_approx(0.9, 0.001)
	assert_float(tuning.wall_jump_extra_height_m).is_equal_approx(0.3, 0.001)
	assert_float(tuning.wall_jump_speed_scale).is_equal_approx(0.9, 0.001)


func test_bad_wall_jump_turbo_refund_is_invalid() -> void:
	var tuning := (load(TUNING_PATH) as WallMoveTuning).duplicate() as WallMoveTuning
	tuning.wall_jump_turbo_refund = 1.5
	assert_array(Array(tuning.validate())).is_not_empty()


func test_empty_tuning_is_invalid() -> void:
	assert_array(Array(WallMoveTuning.new().validate())).is_not_empty()


func test_approach_angle() -> void:
	assert_float(WallMoves.approach_angle_deg(Vector3(0, 0, 5), NORMAL)).is_equal_approx(0.0, 0.001)
	assert_float(WallMoves.approach_angle_deg(Vector3(5, 0, 0), NORMAL)).is_equal_approx(90.0, 0.001)
	assert_float(WallMoves.approach_angle_deg(_run_at(30.0, 8.0), NORMAL)).is_equal_approx(30.0, 0.001)
	assert_float(WallMoves.approach_angle_deg(_run_at(-20.0, 8.0), NORMAL)).is_equal_approx(-20.0, 0.001)


func test_starts_under_the_max_angle_at_a_sprint() -> void:
	for angle: float in [0.0, 20.0, _tuning.max_approach_angle_deg - 1.0]:
		assert_int(_check(_run_at(angle, _top_speed))).override_failure_message("angle %s" % angle).is_equal(WallMoves.Check.OK)


func test_refuses_at_or_over_the_max_angle() -> void:
	for angle: float in [_tuning.max_approach_angle_deg + 0.01, _tuning.max_approach_angle_deg + 1.0, 90.0]:
		assert_int(_check(_run_at(angle, _top_speed))).override_failure_message("angle %s" % angle).is_equal(WallMoves.Check.TOO_STEEP)


func test_max_angle_comes_from_data() -> void:
	_tuning.max_approach_angle_deg = 30.0
	assert_int(_check(_run_at(35.0, _top_speed))).is_equal(WallMoves.Check.TOO_STEEP)
	_tuning.max_approach_angle_deg = 60.0
	assert_int(_check(_run_at(55.0, _top_speed))).is_equal(WallMoves.Check.OK)


func test_refuses_heading_away_from_the_wall() -> void:
	assert_int(_check(_run_at(-_tuning.max_departure_angle_deg - 5.0, _top_speed))).is_equal(WallMoves.Check.MOVING_AWAY)
	assert_int(_check(_run_at(-_tuning.max_departure_angle_deg + 1.0, _top_speed))).is_equal(WallMoves.Check.OK)


func test_refuses_when_not_sprinting() -> void:
	var slow := _top_speed * _tuning.min_speed_share * 0.9
	assert_int(_check(_run_at(20.0, slow))).is_equal(WallMoves.Check.TOO_SLOW)
	assert_int(_check(Vector3.ZERO)).is_equal(WallMoves.Check.TOO_SLOW)


func test_refuses_chainlink_corner_non_wall_and_air() -> void:
	var v := _run_at(20.0, _top_speed)
	assert_int(_check(v, ArenaData.WallSurface.CHAINLINK)).is_equal(WallMoves.Check.CHAINLINK)
	assert_int(_check(v, CONCRETE, false)).is_equal(WallMoves.Check.CORNER)
	assert_int(_check(v, Field.NOT_A_WALL)).is_equal(WallMoves.Check.NOT_A_WALL)
	assert_int(_check(v, CONCRETE, true, false)).is_equal(WallMoves.Check.NOT_ON_GROUND)
	assert_int(_check(v, ArenaData.WallSurface.PADDED)).is_equal(WallMoves.Check.OK)


func test_refuses_while_busy() -> void:
	var v := _run_at(20.0, _top_speed)
	_wall.start_wall_run(v, NORMAL)
	assert_int(_check(v)).is_equal(WallMoves.Check.BUSY)


func test_wall_run_turns_speed_along_the_wall() -> void:
	var v := _run_at(30.0, _top_speed)
	_wall.start_wall_run(v, NORMAL)
	var step := _wall.wall_run_step(DT)
	var flat := Vector3(step.x, 0, step.z)
	assert_float(flat.length()).is_equal_approx(_top_speed, 0.001)
	assert_float(flat.dot(NORMAL)).is_equal_approx(0.0, 0.0001)
	assert_float(flat.z).is_greater(0.0)


func test_wall_run_arc_peaks_and_lands_in_duration() -> void:
	_wall.start_wall_run(_run_at(20.0, _top_speed), NORMAL)
	var y := 0.0
	var peak := 0.0
	var steps := 0
	while _wall.state == WallMoves.State.WALL_RUN and steps < 1000:
		y += _wall.wall_run_step(DT).y * DT
		peak = maxf(peak, y)
		steps += 1
	assert_float(steps * DT).is_equal_approx(_tuning.wall_run_duration_s, DT)
	assert_float(peak).is_equal_approx(_tuning.wall_run_peak_height_m, 0.02)
	# Fixed steps can overshoot the duration by one step; that step falls at the arc's
	# end slope (4 * peak / duration), so allow for it.
	var one_step_drop := 4.0 * _tuning.wall_run_peak_height_m / _tuning.wall_run_duration_s * DT
	assert_float(y).is_equal_approx(0.0, maxf(0.02, one_step_drop * 1.1))
	assert_int(_wall.state).is_equal(WallMoves.State.NONE)


func test_wall_run_is_two_to_three_steps_long() -> void:
	# GDD 05: 2 to 3 steps. Covered ground at the entry speed, in steps of a
	# sprinting stride (about 2 m), stays in that range.
	var meters := _top_speed * _tuning.wall_run_duration_s
	assert_float(meters / 2.0).is_between(2.0, 3.0)


func test_wall_jump_rises_extra_height_from_data() -> void:
	_wall.start_wall_run(_run_at(20.0, _top_speed), NORMAL)
	var v := _wall.wall_jump()
	var apex := v.y * v.y / (2.0 * _gravity)
	assert_float(apex).is_equal_approx(_tuning.standing_jump_height_m + _tuning.wall_jump_extra_height_m, 0.001)
	assert_float(apex - _tuning.standing_jump_height_m).is_equal_approx(_tuning.wall_jump_extra_height_m, 0.001)
	assert_int(_wall.state).is_equal(WallMoves.State.AIRBORNE)


func test_changing_extra_height_changes_the_jump() -> void:
	_tuning.wall_jump_extra_height_m = 2.0
	_wall.start_wall_run(_run_at(20.0, _top_speed), NORMAL)
	var v := _wall.wall_jump()
	assert_float(v.y * v.y / (2.0 * _gravity)).is_equal_approx(_tuning.standing_jump_height_m + 2.0, 0.001)


func test_wall_jump_kicks_off_at_the_angle() -> void:
	_wall.start_wall_run(_run_at(20.0, _top_speed), NORMAL)
	var v := _wall.wall_jump()
	var flat := Vector3(v.x, 0, v.z)
	assert_float(flat.length()).is_equal_approx(_top_speed * _tuning.wall_jump_speed_scale, 0.001)
	# Away from the wall, keeping the run's direction along it.
	assert_float(-WallMoves.approach_angle_deg(flat, NORMAL)).is_equal_approx(_tuning.wall_jump_angle_deg, 0.01)
	assert_float(flat.z).is_greater(0.0)


func test_wall_jump_flat_speed_is_capped_for_a_turbo_run() -> void:
	var turbo_speed := _top_speed * 1.5
	_wall.start_wall_run(_run_at(20.0, turbo_speed), NORMAL)
	var v := _wall.wall_jump()
	assert_float(Vector3(v.x, 0, v.z).length()).is_equal_approx(_tuning.wall_jump_max_flat_mps, 0.001)
	_tuning.wall_jump_max_flat_mps = 0.0
	_wall.start_wall_run(_run_at(20.0, turbo_speed), NORMAL)
	v = _wall.wall_jump()
	assert_float(Vector3(v.x, 0, v.z).length()).is_equal_approx(turbo_speed * _tuning.wall_jump_speed_scale, 0.001)


func test_air_step_applies_gravity_and_landing_resets() -> void:
	_wall.start_wall_run(_run_at(20.0, _top_speed), NORMAL)
	var v := _wall.wall_jump()
	var after := _wall.air_step(v, DT)
	assert_float(after.y).is_equal_approx(v.y - _gravity * DT, 0.0001)
	assert_float(after.x).is_equal(v.x)
	_wall.land()
	assert_int(_wall.state).is_equal(WallMoves.State.NONE)


func test_fence_bounces_back_at_share_from_data() -> void:
	var v := Vector3(6, 0, 3)  # 6 m/s into the fence, 3 m/s along it
	assert_bool(_wall.bounces_off_fence(v, NORMAL)).is_true()
	var out := _wall.fence_bounce(v, NORMAL)
	assert_float(out.x).is_equal_approx(-6.0 * _tuning.fence_bounce, 0.0001)
	assert_float(out.z).is_equal_approx(3.0, 0.0001)


func test_slow_into_fence_just_stops() -> void:
	var v := Vector3(_tuning.fence_min_bounce_speed_mps * 0.5, 0, 2)
	assert_bool(_wall.bounces_off_fence(v, NORMAL)).is_false()
	var out := _wall.fence_bounce(v, NORMAL)
	assert_float(out.x).is_equal_approx(0.0, 0.0001)
	assert_float(out.z).is_equal_approx(2.0, 0.0001)


func test_moving_away_from_fence_is_unchanged() -> void:
	var v := Vector3(-3, 0, 1)
	assert_vector(_wall.fence_bounce(v, NORMAL)).is_equal(v)


func test_air_wall_jump_checks() -> void:
	_wall.start_jump(Vector3.ZERO)
	assert_int(_wall.check_air_wall_jump(CONCRETE, true)).is_equal(WallMoves.Check.OK)
	assert_int(_wall.check_air_wall_jump(ArenaData.WallSurface.PADDED, true)).is_equal(WallMoves.Check.OK)
	assert_int(_wall.check_air_wall_jump(ArenaData.WallSurface.CHAINLINK, true)).is_equal(WallMoves.Check.CHAINLINK)
	assert_int(_wall.check_air_wall_jump(CONCRETE, false)).is_equal(WallMoves.Check.CORNER)
	assert_int(_wall.check_air_wall_jump(Field.NOT_A_WALL, true)).is_equal(WallMoves.Check.NOT_A_WALL)


func test_air_wall_jump_needs_the_air() -> void:
	assert_int(_wall.check_air_wall_jump(CONCRETE, true)).is_equal(WallMoves.Check.BUSY)


func test_air_wall_jump_kicks_off_like_a_wall_jump() -> void:
	_wall.start_jump(Vector3.ZERO)
	var v := _wall.air_wall_jump(_run_at(20.0, _top_speed), NORMAL)
	assert_int(_wall.state).is_equal(WallMoves.State.AIRBORNE)
	assert_float(v.x).is_less(0.0)
	assert_float(v.z).is_greater(0.0)
	assert_float(v.y).is_equal_approx(_wall.jump_up_speed(_tuning.wall_jump_extra_height_m), 0.001)


func test_assisted_wall_run_ignores_the_approach_angle() -> void:
	var head_on := _run_at(85.0, _top_speed)
	assert_int(_check(head_on)).is_equal(WallMoves.Check.TOO_STEEP)
	assert_int(_wall.check_wall_run(head_on, NORMAL, CONCRETE, true, true, _top_speed, true)).is_equal(WallMoves.Check.OK)


func test_assist_tuning_is_sane() -> void:
	assert_float(_tuning.wall_assist_reach_m).is_greater_equal(_tuning.wall_reach_m)
	assert_float(_tuning.wall_assist_steps_s).is_less(_tuning.wall_run_duration_s)
	_tuning.wall_assist_steps_s = _tuning.wall_run_duration_s
	assert_array(Array(_tuning.validate())).is_not_empty()


func test_bad_wall_catch_run_values_are_invalid() -> void:
	for bad: Array in [["wall_catch_run_min_s", 0.0], ["wall_catch_run_min_s", 0.5],
			["wall_catch_min_lead_s", 0.1], ["wall_catch_snap_speed_mps", 0.0],
			["wall_catch_run_max_s", 0.2]]:
		var t := (load(TUNING_PATH) as WallMoveTuning).duplicate() as WallMoveTuning
		t.set(bad[0], bad[1])
		assert_array(Array(t.validate())).override_failure_message("%s accepted" % bad[0]).is_not_empty()


func test_the_spring_for_a_catch_waits_for_the_shortest_run_then_for_the_leap_apex() -> void:
	_wall.start_wall_run(_run_at(20.0, _top_speed), NORMAL)
	var half := _wall.wall_catch_airtime() * 0.5
	# Pass is about to arrive, but the run is not long enough yet.
	assert_bool(_wall.should_spring_for_catch(0.0)).is_false()
	while _wall.wall_run_time() < _tuning.wall_catch_run_min_s:
		_wall.wall_run_step(DT)
	# Pass still far off: keep running up the wall.
	assert_bool(_wall.should_spring_for_catch(half + 0.2)).is_false()
	# Pass arrives as the leap tops out: spring now.
	assert_bool(_wall.should_spring_for_catch(half)).is_true()


func test_the_spring_for_a_catch_goes_when_the_run_is_about_to_end() -> void:
	_wall.start_wall_run(_run_at(20.0, _top_speed), NORMAL)
	while _wall.state == WallMoves.State.WALL_RUN and not _wall.should_spring_for_catch(5.0):
		_wall.wall_run_step(DT)
	assert_int(_wall.state).is_equal(WallMoves.State.WALL_RUN)
	assert_float(_wall.wall_run_time()).is_greater(_tuning.wall_run_duration_s - 0.05)


func test_the_catch_spring_covers_the_gap_never_into_the_wall_and_never_over_the_cap() -> void:
	_wall.start_wall_run(_run_at(20.0, _top_speed), NORMAL)
	# Ball 1.2 m out from the wall and 0.6 m along, over 0.4 s: 3.35 m/s flat.
	var v := _wall.wall_catch_spring(Vector3(-1.2, 0.0, 0.6), 0.4)
	assert_int(_wall.state).is_equal(WallMoves.State.WALL_CATCH)
	assert_float(Vector2(v.x, v.z).length()).is_equal_approx(Vector2(3.0, 1.5).length(), 0.01)
	assert_float(v.x).is_less(0.0)
	assert_float(v.y).is_equal_approx(_wall.jump_up_speed(0.0), 0.001)
	# A target behind the wall's face is not run into: the into-wall part is dropped.
	_wall.state = WallMoves.State.WALL_RUN
	var into := _wall.wall_catch_spring(Vector3(2.0, 0.0, 1.0), 0.4)
	assert_float(into.dot(NORMAL)).is_greater_equal(-0.001)
	# A far target is capped.
	_wall.state = WallMoves.State.WALL_RUN
	var far := _wall.wall_catch_spring(Vector3(-30.0, 0.0, 0.0), 0.2)
	assert_float(Vector2(far.x, far.z).length()).is_less_equal(_tuning.wall_catch_snap_speed_mps + 0.001)


func test_a_wall_catch_run_stretches_to_wait_for_a_pass_up_to_its_maximum() -> void:
	var half := _wall.wall_catch_airtime() * 0.5
	# Pass far off: the run is as long as it can be.
	assert_float(_wall.wall_catch_run_duration(5.0)).is_equal_approx(_tuning.wall_catch_run_max_s, 0.001)
	# Pass arriving soon: no shorter than the shortest run.
	assert_float(_wall.wall_catch_run_duration(0.1)).is_equal_approx(_tuning.wall_catch_run_min_s, 0.001)
	# In between: springs as the pass is half the leap away.
	assert_float(_wall.wall_catch_run_duration(0.9)).is_equal_approx(0.9 - half, 0.001)
	assert_float(_wall.wall_catch_max_lead()).is_equal_approx(_tuning.wall_catch_run_max_s + half, 0.001)


func test_a_stretched_wall_run_lasts_its_duration_and_comes_back_to_the_turf() -> void:
	_wall.start_wall_run(_run_at(20.0, _top_speed), NORMAL, 1.0)
	var y := 0.0
	var peak := 0.0
	var steps := 0
	while _wall.state == WallMoves.State.WALL_RUN and steps < 200:
		y += _wall.wall_run_step(DT).y * DT
		peak = maxf(peak, y)
		steps += 1
	assert_float(steps * DT).is_equal_approx(1.0, 0.05)
	assert_float(y).is_equal_approx(0.0, 0.02)
	assert_float(peak).is_equal_approx(_tuning.wall_run_peak_height_m, 0.05)


func test_a_cpu_start_earlier_than_the_wall_catch_lead_is_invalid() -> void:
	var t := (load(TUNING_PATH) as WallMoveTuning).duplicate() as WallMoveTuning
	t.wall_catch_cpu_start_s = t.wall_catch_min_lead_s - 0.1
	assert_array(Array(t.validate())).is_not_empty()


## A pass just inside the minimum lead can give a run no longer than the shortest
## run (when the minimum lead is under the shortest run plus half the leap's air
## time, as a lower minimum lead gives). The receiver must still spring before the
## run runs out.
func test_a_pass_just_inside_the_minimum_lead_still_springs_before_the_run_ends() -> void:
	_tuning.wall_catch_min_lead_s = 0.5
	var lead := _tuning.wall_catch_min_lead_s + 0.01
	var duration := _wall.wall_catch_run_duration(lead)
	assert_float(duration).is_equal_approx(_tuning.wall_catch_run_min_s, 0.0001)
	_wall.start_wall_run(_run_at(20.0, _top_speed), NORMAL, duration)
	var left := lead
	var sprang := false
	while _wall.state == WallMoves.State.WALL_RUN:
		if _wall.should_spring_for_catch(left):
			sprang = true
			break
		_wall.wall_run_step(DT)
		left -= DT
	assert_bool(sprang).override_failure_message("the run ended without a spring").is_true()
