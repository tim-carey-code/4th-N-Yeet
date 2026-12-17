# Tests for bank-off-the-wall bounce passes (#458) on PassSolver, PassTuning, and Ball.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const ARENA := preload("res://data/arenas/capsule_7v7.tres")
const STEP := 1.0 / 60.0
const TOLERANCE_M := 0.05

var _bus: Node
var _ball: Ball
var _qb: BallCatcher
var _wr: BallCatcher
var _bounces: Array[Vector3] = []
var _bank_passes: Array = []
var _caught: Array[BallCatcher] = []


func before_test() -> void:
	_bounces.clear()
	_bank_passes.clear()
	_caught.clear()
	_bus = EventsScript.new()
	_ball = (load("res://scenes/match/ball.tscn") as PackedScene).instantiate()
	InstantThrows.apply(_ball)
	_ball.events = _bus
	_ball.team = 0
	_ball.human_team = 0
	_ball.arena = ARENA
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	_ball.bank_bounced.connect(func(at: Vector3) -> void: _bounces.append(at))
	_ball.bank_passed.connect(func(c: BallCatcher, bonus: float) -> void: _bank_passes.append([c, bonus]))
	_ball.caught.connect(func(c: BallCatcher) -> void: _caught.append(c))
	_qb = _body(0, Vector3(0, 0, -5))
	_wr = _body(0, Vector3(0, 0, 15))
	_ball.receivers_by_slot = [_wr]


func after_test() -> void:
	for n in [_ball, _qb, _wr]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_bus.free()


func _body(team: int, pos: Vector3) -> BallCatcher:
	var c := BallCatcher.new()
	c.team = team
	add_child(c)
	c.global_position = pos
	return c


func _live() -> void:
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_ball.give_to(_qb)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)


func _fly() -> float:
	var max_abs_x := 0.0
	for i in 600:
		max_abs_x = maxf(max_abs_x, absf(_ball.global_position.x))
		if _ball.state != Ball.State.IN_FLIGHT:
			return max_abs_x
		_ball.advance(STEP)
	return max_abs_x


func _guaranteed_catch_tuning() -> void:
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.catch_base = 1.0


func test_pass_tuning_loads_and_validates_bank_pass_fields() -> void:
	var t := _ball.pass_tuning.duplicate() as PassTuning
	assert_float(t.bank_pass_restitution).is_equal_approx(0.85, 0.0001)
	assert_float(t.bank_pass_style_bonus).is_equal_approx(20.0, 0.0001)
	assert_float(t.bank_pass_max_wall_dist_m).is_equal_approx(8.0, 0.0001)
	assert_array(Array(t.validate())).is_empty()

	t.bank_pass_restitution = 0.0
	assert_array(Array(t.validate())).is_empty()
	t.bank_pass_restitution = 0.05
	assert_array(Array(t.validate())).contains("bank_pass_restitution must be 0.0 (off) or between 0.1 and 1.0")
	t.bank_pass_restitution = 1.1
	assert_array(Array(t.validate())).contains("bank_pass_restitution must be 0.0 (off) or between 0.1 and 1.0")
	t.bank_pass_restitution = 0.85

	t.bank_pass_style_bonus = -1.0
	assert_array(Array(t.validate())).contains("bank_pass_style_bonus cannot be negative")
	t.bank_pass_style_bonus = 20.0

	t.bank_pass_max_wall_dist_m = -0.5
	assert_array(Array(t.validate())).contains("bank_pass_max_wall_dist_m cannot be negative")


func test_solve_bank_pass_hits_wall_x_and_bounces_to_stationary_target() -> void:
	var t := _ball.pass_tuning
	var g := t.ball_gravity()
	var from := Vector3(10.0, 1.8, 0.0)
	var target := Vector3(11.0, 1.5, 16.0)
	var wall_x := 15.0

	var s := PassSolver.solve_bank_pass(from, target, Vector3.ZERO, wall_x, t.bullet_speed, t, 60)
	assert_bool(s.valid).is_true()
	assert_bool(s.is_bank).is_true()
	assert_float(s.bounce_point.x).is_equal_approx(wall_x, 0.001)
	assert_float(s.bounce_time).is_between(0.01, s.flight_time - 0.01)

	var pre_hit := PassSolver.position_at(from, s.velocity, g, s.bounce_time, t.air_drag)
	assert_float(pre_hit.distance_to(s.bounce_point)).is_less(0.01)
	var v_hit := PassSolver.velocity_at(s.velocity, g, s.bounce_time, t.air_drag)
	assert_float(s.post_bounce_velocity.x).is_equal_approx(-t.bank_pass_restitution * v_hit.x, 0.001)

	var dt_after := s.flight_time - s.bounce_time
	var landed := PassSolver.position_at(s.bounce_point, s.post_bounce_velocity, g, dt_after, t.air_drag)
	assert_float(landed.distance_to(target)).is_less(TOLERANCE_M)


func test_solve_bank_pass_leads_a_moving_receiver_off_negative_wall() -> void:
	var t := _ball.pass_tuning
	var g := t.ball_gravity()
	var from := Vector3(-11.0, 1.8, -5.0)
	var receiver_pos := Vector3(-10.0, 1.5, 8.0)
	var receiver_vel := Vector3(1.5, 0.0, 7.0)
	var wall_x := -15.0

	var s := PassSolver.solve_bank_pass(from, receiver_pos, receiver_vel, wall_x, t.bullet_speed, t, 75)
	assert_bool(s.valid).is_true()
	assert_bool(s.is_bank).is_true()
	assert_float(s.bounce_point.x).is_equal_approx(wall_x, 0.001)

	var receiver_then := receiver_pos + receiver_vel * s.flight_time
	assert_float(s.target.distance_to(receiver_then)).is_less(0.15)
	var landed := PassSolver.position_at(s.bounce_point, s.post_bounce_velocity, g, s.flight_time - s.bounce_time, t.air_drag)
	assert_float(landed.distance_to(receiver_then)).is_less(0.2)


func test_solve_bank_pass_rejects_invalid_geometry_or_out_of_range() -> void:
	var t := _ball.pass_tuning
	# Opposite sides of wall_x.
	assert_bool(PassSolver.solve_bank_pass(Vector3(10, 1.8, 0), Vector3(18, 1.5, 10),
		Vector3.ZERO, 15.0, t.bullet_speed, t, 60).valid).is_false()
	# Thrower standing right on the wall.
	assert_bool(PassSolver.solve_bank_pass(Vector3(15.0, 1.8, 0), Vector3(12, 1.5, 10),
		Vector3.ZERO, 15.0, t.bullet_speed, t, 60).valid).is_false()
	# Beyond throw range.
	assert_bool(PassSolver.solve_bank_pass(Vector3(10, 1.8, 0), Vector3(10, 1.5, 60),
		Vector3.ZERO, 15.0, t.bullet_speed, t, 50).valid).is_false()


func test_ball_bank_pass_bounces_off_sideline_wall_and_awards_style_bonus() -> void:
	_guaranteed_catch_tuning()
	var half_w := ARENA.total_width_m() / 2.0
	_qb.global_position = Vector3(half_w - 4.0, 0.0, -5.0)
	_wr.global_position = Vector3(half_w - 3.0, 0.0, 11.0)
	_live()

	assert_bool(_ball.throw_to_slot(0, false, true, Vector3.ZERO, true)).is_true()
	var max_abs_x := _fly()

	assert_array(_bounces).has_size(1)
	assert_float(_bounces[0].x).is_equal_approx(half_w, 0.001)
	assert_float(max_abs_x).is_less_equal(half_w + 0.01)
	assert_array(_caught).has_size(1)
	assert_object(_caught[0]).is_same(_wr)
	assert_array(_bank_passes).has_size(1)
	assert_object(_bank_passes[0][0]).is_same(_wr)
	assert_float(_bank_passes[0][1]).is_equal_approx(20.0, 0.0001)


func test_ball_bank_pass_falls_back_to_normal_when_wall_unreachable_or_chainlink() -> void:
	_guaranteed_catch_tuning()
	# 1) Too far from sideline (> bank_pass_max_wall_dist_m = 8.0).
	_qb.global_position = Vector3(0.0, 0.0, -5.0)
	_wr.global_position = Vector3(0.0, 0.0, 11.0)
	_live()
	assert_bool(_ball.throw_to_slot(0, false, true, Vector3.ZERO, true)).is_true()
	_fly()
	assert_array(_bounces).is_empty()
	assert_array(_bank_passes).is_empty()
	assert_array(_caught).has_size(1)

	# 2) Near a CHAINLINK sideline wall -> falls back to normal pass.
	var chainlink_arena := ARENA.duplicate() as ArenaData
	chainlink_arena.wall_surfaces = PackedInt32Array([
		ArenaData.WallSurface.CONCRETE,
		ArenaData.WallSurface.CONCRETE,
		ArenaData.WallSurface.CHAINLINK,
		ArenaData.WallSurface.CHAINLINK,
	])
	_ball.arena = chainlink_arena
	var half_w := chainlink_arena.total_width_m() / 2.0
	_qb.global_position = Vector3(half_w - 4.0, 0.0, -5.0)
	_wr.global_position = Vector3(half_w - 3.0, 0.0, 11.0)
	_bounces.clear()
	_bank_passes.clear()
	_caught.clear()
	_live()
	assert_bool(_ball.throw_to_slot(0, false, true, Vector3.ZERO, true)).is_true()
	_fly()
	assert_array(_bounces).is_empty()
	assert_array(_bank_passes).is_empty()
	assert_array(_caught).has_size(1)


func test_bank_pass_with_style_held_does_not_also_emit_style_passed() -> void:
	_guaranteed_catch_tuning()
	var style_passes: Array = []
	_ball.style_passed.connect(func(c: BallCatcher, bonus: float) -> void: style_passes.append([c, bonus]))
	var qb_body := (load("res://scenes/match/player_capsule.tscn") as PackedScene).instantiate() as PlayerController
	qb_body.events = _bus
	qb_body.human_controlled = true
	add_child(qb_body)
	qb_body.set_physics_process(false)
	_qb.get_parent().remove_child(_qb)
	qb_body.add_child(_qb)
	var half_w := ARENA.total_width_m() / 2.0
	qb_body.global_position = Vector3(half_w - 4.0, 0.0, -5.0)
	_qb.position = Vector3.ZERO
	_wr.global_position = Vector3(half_w - 3.0, 0.0, 11.0)
	var style_action := InputService.action_name(0, &"style")
	if not InputMap.has_action(style_action):
		InputMap.add_action(style_action)
	Input.action_press(style_action)
	_live()
	assert_bool(_ball.throw_to_slot(0, false, true, Vector3.ZERO, true)).is_true()
	_fly()
	Input.action_release(style_action)
	qb_body.remove_child(_qb)
	add_child(_qb)
	qb_body.get_parent().remove_child(qb_body)
	qb_body.free()
	assert_array(_bank_passes).has_size(1)
	assert_array(style_passes).is_empty()


func test_bank_pass_arrival_velocity_is_post_bounce_during_and_after_catch() -> void:
	_guaranteed_catch_tuning()
	var half_w := ARENA.total_width_m() / 2.0
	_qb.global_position = Vector3(half_w - 4.0, 0.0, -5.0)
	_wr.global_position = Vector3(half_w - 3.0, 0.0, 11.0)
	var seen_in_signal := []
	_ball.caught.connect(func(_c: BallCatcher) -> void: seen_in_signal.append(_ball.arrival_velocity()))
	_live()
	assert_bool(_ball.throw_to_slot(0, false, true, Vector3.ZERO, true)).is_true()
	_fly()
	assert_array(_bounces).has_size(1)
	assert_int(seen_in_signal.size()).is_equal(1)
	# Thrown toward +X right wall, so post-bounce X velocity must be negative toward the receiver.
	assert_float((seen_in_signal[0] as Vector3).x).is_less(0.0)
	assert_float(_ball.arrival_velocity().x).is_less(0.0)
	assert_bool(_ball.arrival_velocity().is_equal_approx(seen_in_signal[0] as Vector3)).is_true()


func test_solve_bank_pass_rejects_bounce_above_wall_height_or_below_ground() -> void:
	var half_w := ARENA.total_width_m() / 2.0
	var from := Vector3(half_w - 5.0, _ball.tuning.release_height_m, -5.0)
	var target := Vector3(half_w - 5.0, _ball.tuning.catch_height_m, 20.0)
	var valid_sol := PassSolver.solve_bank_pass(from, target, Vector3.ZERO, half_w,
			_ball.pass_tuning.bullet_speed, _ball.pass_tuning, 80, 10.0)
	assert_bool(valid_sol.valid).is_true()
	assert_float(valid_sol.bounce_point.y).is_greater(0.5)
	var too_low_wall := PassSolver.solve_bank_pass(from, target, Vector3.ZERO, half_w,
			_ball.pass_tuning.bullet_speed, _ball.pass_tuning, 80, 0.5)
	assert_bool(too_low_wall.valid).is_false()
	var underground := PassSolver.solve_bank_pass(from, Vector3(half_w - 5.0, -50.0, 20.0), Vector3.ZERO,
			half_w, _ball.pass_tuning.bullet_speed, _ball.pass_tuning, 80, 10.0)
	assert_bool(underground.valid).is_false()


func test_ball_bank_pass_falls_back_when_wall_height_below_bounce_height() -> void:
	_guaranteed_catch_tuning()
	var low_wall_arena := ARENA.duplicate() as ArenaData
	low_wall_arena.wall_height_m = 0.5
	_ball.arena = low_wall_arena
	var half_w := low_wall_arena.total_width_m() / 2.0
	_qb.global_position = Vector3(half_w - 4.0, 0.0, -5.0)
	_wr.global_position = Vector3(half_w - 3.0, 0.0, 11.0)
	_live()
	assert_bool(_ball.throw_to_slot(0, false, true, Vector3.ZERO, true)).is_true()
	_fly()
	assert_array(_bounces).is_empty()
	assert_array(_bank_passes).is_empty()
	assert_array(_caught).has_size(1)
