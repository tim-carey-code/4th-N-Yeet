# Tests for laterals and loose balls on scripts/ball/ball.gd (issue #31). The AI's
# decision to pitch moved to scripts/ai (#72): tests/scripts/ai/live_ai_test.gd.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const OFFENSE := 0
const DEFENSE := 1
const STEP := 1.0 / 60.0

var _bus: Node
var _ball: Ball
var _nodes: Array[Node] = []
var _whistles := 0
var _log: Array = []


func before_test() -> void:
	_whistles = 0
	_log.clear()
	_bus = EventsScript.new()
	_bus.match_play_ended.connect(func() -> void: _whistles += 1)
	_ball = (load("res://scenes/match/ball.tscn") as PackedScene).instantiate()
	InstantThrows.apply(_ball)
	_ball.events = _bus
	_ball.rng.seed = 1
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.catch_base = 1.0
	_ball.lateral_tuning = _ball.lateral_tuning.duplicate()
	_ball.lateral_tuning.catch_base = 1.0
	_ball.lateral_tuning.catch_rating_weight = 0.0
	_ball.team = OFFENSE
	_ball.human_team = OFFENSE
	_ball.line_of_scrimmage_z = 0.0
	_ball.attack_dir = 1
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	_ball.thrown.connect(func(r: BallCatcher, _lob: bool) -> void: _log.append(["thrown", r]))
	_ball.caught.connect(func(c: BallCatcher) -> void: _log.append(["caught", c]))
	_ball.intercepted.connect(func(c: BallCatcher) -> void: _log.append(["intercepted", c]))
	_ball.lateraled.connect(func(a: BallCatcher, b: BallCatcher) -> void: _log.append(["lateraled", a, b]))
	_ball.lateral_caught.connect(func(c: BallCatcher) -> void: _log.append(["lateral_caught", c]))
	_ball.fumbled.connect(func() -> void: _log.append(["fumbled"]))
	_ball.recovered.connect(func(c: BallCatcher, d: bool) -> void: _log.append(["recovered", c, d]))


func after_test() -> void:
	for n in _nodes + [_ball]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	_bus.free()


func _c(team: int, pos: Vector3, catching := 50) -> BallCatcher:
	var c := BallCatcher.new()
	c.team = team
	c.catching = catching
	add_child(c)
	c.global_position = pos
	_nodes.append(c)
	return c


func _live(carrier: Node3D) -> void:
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_ball.give_to(carrier)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)


func _fly() -> void:
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT and _ball.state != Ball.State.LATERAL:
			return
		_ball.advance(STEP)


func _events(kind: String) -> Array:
	return _log.filter(func(e: Array) -> bool: return e[0] == kind)


func test_lateral_is_caught_and_play_stays_live() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	var back := _c(OFFENSE, Vector3(4, 0, 6))
	_live(carrier)
	assert_bool(_ball.lateral()).is_true()
	assert_int(_ball.state).is_equal(Ball.State.LATERAL)
	assert_array(_log.back()).is_equal(["lateraled", carrier, back])
	_fly()
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_object(_ball.holder).is_same(back)
	assert_array(_log.back()).is_equal(["lateral_caught", back])
	assert_int(_whistles).is_equal(0)


func test_pitch_never_moves_forward() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	_c(OFFENSE, Vector3(5, 0, 10))
	_live(carrier)
	_ball.lateral()
	var max_z := -INF
	while _ball.state == Ball.State.LATERAL:
		_ball.advance(STEP)
		max_z = maxf(max_z, _ball.global_position.z)
	assert_float(max_z).is_less_equal(10.0 + 0.001)


func test_short_pitch_floats_to_the_tuned_height_and_hang_time() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 0))
	var mate := _c(OFFENSE, Vector3(3, 0, 0))
	_ball.lateral_tuning.pitch_scatter_m = 0.0
	_live(carrier)
	assert_bool(_ball.lateral()).is_true()
	var hang_time := _ball.flight_time_left()
	var expected_time := 2.0 * sqrt(2.0 * _ball.lateral_tuning.pitch_min_rise_m / _ball.pass_tuning.ball_gravity())
	assert_float(hang_time).is_equal_approx(expected_time, 0.001)
	assert_float(hang_time).is_greater(3.0 / _ball.lateral_tuning.pitch_speed_mps)
	assert_float(_ball.position_in(hang_time * 0.5).y).is_equal_approx(
			_ball.tuning.catch_height_m + _ball.lateral_tuning.pitch_min_rise_m, 0.001)
	assert_float(_ball.position_in(hang_time).x).is_equal_approx(mate.position.x, 0.001)


func test_off_target_pitch_becomes_a_live_loose_ball() -> void:
	var carrier := _c(OFFENSE, Vector3.ZERO)
	var mate := _c(OFFENSE, Vector3(0, 0, -10))
	_ball.tuning.catch_radius_m = 0.05
	_ball.lateral_tuning.pitch_arrival_reach_m = 0.05
	_ball.lateral_tuning.pitch_hands_reach_m = 0.0
	_live(carrier)
	assert_bool(_ball.lateral()).is_true()
	var landing := _ball.position_in(_ball.flight_time_left())
	var flat_miss := Vector2(landing.x - mate.position.x, landing.z - mate.position.z).length()
	assert_float(flat_miss).is_greater(_ball.tuning.catch_radius_m)
	_fly()
	assert_int(_ball.state).is_equal(Ball.State.LOOSE)
	assert_array(_log.back()).is_equal(["fumbled"])
	assert_int(_whistles).is_equal(0)


func test_a_nearby_defender_increases_scatter_on_the_actual_pitch() -> void:
	var carrier := _c(OFFENSE, Vector3.ZERO)
	var mate := _c(OFFENSE, Vector3(0, 0, -10))
	var aim := mate.position + Vector3.UP * _ball.tuning.catch_height_m
	_live(carrier)
	_ball.rng.seed = 9
	assert_bool(_ball.lateral()).is_true()
	var free_error := _ball.position_in(_ball.flight_time_left()).distance_to(aim)
	_c(DEFENSE, Vector3.RIGHT)
	_live(carrier)
	_ball.rng.seed = 9
	assert_bool(_ball.lateral()).is_true()
	var pressured_error := _ball.position_in(_ball.flight_time_left()).distance_to(aim)
	assert_float(free_error).is_greater(0.0)
	assert_float(pressured_error).is_equal_approx(free_error * _ball.lateral_tuning.pitch_pressure_multiplier, 0.001)


func test_an_overhead_defensive_swat_knocks_the_pitch_loose() -> void:
	var carrier := _c(OFFENSE, Vector3.ZERO)
	var mate := _c(OFFENSE, Vector3(6, 0, 0))
	var defender := _c(DEFENSE, Vector3(3, 0, 0))
	_ball.lateral_tuning.pitch_scatter_m = 0.0
	_ball.lateral_tuning.pitch_min_rise_m = 1.3
	_live(carrier)
	assert_bool(_ball.lateral()).is_true()
	_fly()
	assert_object(_ball.holder).is_same(mate)
	_live(carrier)
	assert_bool(_ball.lateral()).is_true()
	defender.begin_leap(0.4)
	_fly()
	assert_int(_ball.state).is_equal(Ball.State.LOOSE)
	assert_float(_ball.global_position.y).is_greater(defender.standing_top_y())
	assert_array(_log.back()).is_equal(["fumbled"])
	assert_int(_whistles).is_equal(0)


func test_lateral_past_the_line_and_after_the_forward_pass() -> void:
	var qb := _c(OFFENSE, Vector3(0, 0, -5))
	var wr := _c(OFFENSE, Vector3(0, 0, 12))
	var trailer := _c(OFFENSE, Vector3(3, 0, 9))
	_ball.receivers_by_slot = [wr]
	_live(qb)
	assert_bool(_ball.throw_to_slot(0, true)).is_true()
	_fly()
	assert_object(_ball.holder).is_same(wr)
	# Past the line, forward pass used: a lateral is still fine.
	assert_bool(_ball.can_throw()).is_false()
	assert_bool(_ball.lateral()).is_true()
	_fly()
	assert_object(_ball.holder).is_same(trailer)


func test_lateral_does_not_use_up_the_forward_pass() -> void:
	var qb := _c(OFFENSE, Vector3(0, 0, -3))
	var rb := _c(OFFENSE, Vector3(4, 0, -6))
	var wr := _c(OFFENSE, Vector3(-6, 0, 12))
	_ball.receivers_by_slot = [wr]
	_live(qb)
	assert_bool(_ball.lateral()).is_true()
	_fly()
	assert_object(_ball.holder).is_same(rb)
	assert_bool(_ball.throw_to_slot(0, true)).is_true()


func test_lateral_back_across_the_line_does_not_restore_the_forward_pass() -> void:
	var qb := _c(OFFENSE, Vector3(0, 0, -3))
	var rb := _c(OFFENSE, Vector3(4, 0, -3))
	var wr := _c(OFFENSE, Vector3(-6, 0, 12))
	_ball.receivers_by_slot = [wr]
	_live(qb)
	qb.position.z = 1.0
	# The pitch may be issued before the ball's next physics step.
	assert_bool(_ball.lateral()).is_true()
	_fly()
	assert_object(_ball.holder).is_same(rb)
	assert_bool(_ball.can_throw()).is_false()
	assert_bool(_ball.throw_to_slot(0, true)).is_false()


func test_loose_ball_crossing_the_line_blocks_a_pass_after_recovery() -> void:
	_loose_at(Vector3(0, 0.1, -3))
	var loose: RigidBody3D = _ball.get_node("Loose")
	loose.global_position = Vector3(0, 0.1, 2)
	_ball.advance(STEP)
	assert_int(_ball.state).is_equal(Ball.State.LOOSE)
	var mate := _c(OFFENSE, Vector3(0, 0, -2))
	loose.global_position = Vector3(0, 0.1, -2)
	_ball.advance(STEP)
	assert_object(_ball.holder).is_same(mate)
	assert_bool(_ball.can_throw()).is_false()
	assert_bool(_ball.throw_away()).is_false()


func test_refused_with_nobody_to_take_it_or_outside_live_play() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	_c(OFFENSE, Vector3(0, 0, 15))
	_c(DEFENSE, Vector3(0, 0, 8))
	_live(carrier)
	assert_bool(_ball.lateral()).is_false()
	var back := _c(OFFENSE, Vector3(2, 0, 8))
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_bool(_ball.lateral()).is_false()
	assert_object(_ball.holder).is_same(carrier)
	assert_array(_events("lateraled")).is_empty()
	assert_object(back).is_not_null()


func test_dropped_lateral_comes_loose_without_a_whistle() -> void:
	_ball.lateral_tuning.catch_base = 0.0
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	_c(OFFENSE, Vector3(4, 0, 6))
	_live(carrier)
	_ball.lateral()
	_fly()
	assert_int(_ball.state).is_equal(Ball.State.LOOSE)
	assert_object(_ball.holder).is_null()
	assert_array(_log.back()).is_equal(["fumbled"])
	assert_int(_whistles).is_equal(0)
	var body: RigidBody3D = _ball.get_node("Loose")
	assert_bool(body.freeze).is_false()
	assert_int(body.collision_layer).is_equal(1 << (Field.LAYER_BALL - 1))
	assert_int(body.collision_mask).is_equal((1 << (Field.LAYER_GROUND - 1)) | Field.WALL_COLLISION_MASK)
	assert_float(body.physics_material_override.bounce).is_equal_approx(_ball.lateral_tuning.loose_bounce, 0.0001)


func test_teammate_gone_means_loose() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	var back := _c(OFFENSE, Vector3(4, 0, 6))
	_live(carrier)
	_ball.lateral()
	back.global_position = Vector3(15, 0, 0)
	_fly()
	assert_int(_ball.state).is_equal(Ball.State.LOOSE)


func _loose_at(pos: Vector3) -> void:
	var carrier := _c(OFFENSE, Vector3(-10, 0, -10))
	_live(carrier)
	_nodes.erase(carrier)
	remove_child(carrier)
	carrier.free()
	_ball.global_position = pos
	_ball.fumble()
	_ball.get_node("Loose").freeze = true  # keep it still for these checks
	_ball.get_node("Loose").global_position = pos


func test_offense_recovers_its_own_fumble() -> void:
	_loose_at(Vector3(0, 0.1, 5))
	var mate := _c(OFFENSE, Vector3(0.5, 0, 5))
	_ball.advance(STEP)
	assert_object(_ball.holder).is_same(mate)
	assert_array(_log.back()).is_equal(["recovered", mate, false])
	assert_bool(_ball.get_node("Loose").freeze).is_true()
	assert_int(_ball.get_node("Loose").collision_layer).is_equal(0)


func test_defense_recovery_is_a_returnable_turnover() -> void:
	_loose_at(Vector3(0, 0.1, 5))
	var far_mate := _c(OFFENSE, Vector3(0.9, 0, 5))
	var lb := _c(DEFENSE, Vector3(0.3, 0, 5))
	_ball.advance(STEP)
	assert_object(_ball.holder).is_same(lb)
	assert_array(_log.back()).is_equal(["recovered", lb, true])
	assert_int(_whistles).is_equal(0)
	assert_int(_ball.holding_team()).is_equal(DEFENSE)
	assert_int(_ball.holding_dir()).is_equal(-1)
	assert_object(far_mate).is_not_null()


func test_ball_too_high_or_too_far_is_not_recovered() -> void:
	_loose_at(Vector3(0, _ball.lateral_tuning.recover_height_m + 0.5, 5))
	_c(DEFENSE, Vector3(0, 0, 5))
	_ball.advance(STEP)
	assert_int(_ball.state).is_equal(Ball.State.LOOSE)
	_ball.get_node("Loose").global_position = Vector3(0, 0.1, 5 + _ball.lateral_tuning.recover_radius_m + 0.2)
	_ball.advance(STEP)
	assert_int(_ball.state).is_equal(Ball.State.LOOSE)


func test_whistle_while_loose_kills_the_ball() -> void:
	_loose_at(Vector3(0, 0.1, 5))
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_int(_ball.state).is_equal(Ball.State.DEAD)
	assert_bool(_ball.get_node("Loose").freeze).is_true()
	_c(OFFENSE, Vector3(0, 0, 5))
	_ball.advance(STEP)
	assert_int(_ball.state).is_equal(Ball.State.DEAD)


func test_interceptor_laterals_toward_his_own_goal() -> void:
	var qb := _c(OFFENSE, Vector3(0, 0, -5))
	var wr := _c(OFFENSE, Vector3(0, 0, 15))
	var cb := _c(DEFENSE, Vector3(0, 0, 15), 100)
	var trailing_d := _c(DEFENSE, Vector3(3, 0, 19))
	_c(DEFENSE, Vector3(-3, 0, 12))  # "behind" for the offense, ahead for the defense
	_ball.receivers_by_slot = [wr]
	_ball.tuning.interception_base = 1.0
	_ball.human_team = DEFENSE
	_live(qb)
	_ball.throw_to_slot(0, false)
	wr.global_position = Vector3(12, 0, 15)
	_fly()
	assert_object(_ball.holder).is_same(cb)
	assert_bool(_ball.lateral()).is_true()
	assert_array(_log.back()).is_equal(["lateraled", cb, trailing_d])


func _press_lateral() -> void:
	var e := InputEventAction.new()
	e.action = &"lateral"
	e.pressed = true
	_ball._unhandled_input(e)


func test_lateral_button_pitches_for_the_human_team_only() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	_c(OFFENSE, Vector3(4, 0, 6))
	_ball.human_team = DEFENSE
	_live(carrier)
	_press_lateral()
	assert_array(_events("lateraled")).is_empty()
	_ball.human_team = OFFENSE
	_press_lateral()
	assert_int(_events("lateraled").size()).is_equal(1)


func test_loose_ball_falls_and_bounces_under_physics() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	shape.shape = box
	ground.add_child(shape)
	ground.collision_layer = 1 << (Field.LAYER_GROUND - 1)
	add_child(ground)
	ground.global_position = Vector3(0, -0.5, 0)
	_nodes.append(ground)
	var carrier := _c(OFFENSE, Vector3(-10, 0, -10))
	_live(carrier)
	_ball.global_position = Vector3(0, 3, 0)
	_ball.fumble(Vector3(0, 0, 2))
	_ball.set_physics_process(true)
	var min_y := INF
	var rose := false
	var last_y := 3.0
	for i in 120:
		await get_tree().physics_frame
		var y := _ball.global_position.y
		if y < min_y:
			min_y = y
		if min_y < 0.4 and y > last_y + 0.001:
			rose = true
		last_y = y
	assert_float(min_y).is_less(0.4)
	assert_float(min_y).is_greater(-0.05)
	assert_bool(rose).is_true()
	assert_float(_ball.global_position.z).is_greater(0.1)


# Directional fumble (issue #680): a launch from Tackle's pure function rolls
# the loose ball downfield, low and within the cone. The oblong bounce kick is
# zeroed on a duplicated lateral tuning (never the shipped file) so this test
# is never seed-sensitive; ball.rng.seed is pinned anyway.
func test_a_directional_fumble_rolls_down_the_hit_line_and_stays_low() -> void:
	_add_ground()
	var t := (load("res://data/rules/tackle_tuning.tres") as TackleTuning).duplicate() as TackleTuning
	t.fumble_scatter_deg = 0.0
	t.fumble_speed_jitter = 0.0
	# Stopped carrier hit from -x by a tackler running +x: 2.9 m/s along +x.
	var launch := Tackle.fumble_launch_velocity(Vector3.ZERO, Vector3(-2.0, 0.0, 0.0),
			Vector3.ZERO, Vector3(6.0, 0.0, 0.0), Vector3.BACK, 6.0, false, t,
			RandomNumberGenerator.new())
	_ball.lateral_tuning = _ball.lateral_tuning.duplicate() as LateralTuning
	_ball.lateral_tuning.oblong_bounce_kick_mps = 0.0
	_ball.rng.seed = 5
	var carrier := _c(OFFENSE, Vector3(-10, 0, -10))
	_live(carrier)
	_ball.global_position = Vector3(0, 1.5, 0)
	_ball.fumble(launch)
	_ball.set_physics_process(true)
	var start_y := 1.5
	var max_y := start_y
	for i in 240:
		await get_tree().physics_frame
		max_y = maxf(max_y, _ball.global_position.y)
	var end := _ball.global_position
	var flat := Vector2(end.x, end.z)
	# Far enough along +x to have cleared the 1.0 m pickup radius, within the
	# cone, and the arc never climbed more than 0.15 m above its start.
	assert_float(end.x).is_greater(1.5)
	assert_float(absf(rad_to_deg(Vector2.RIGHT.angle_to(flat)))).is_less_equal(30.0)
	assert_float(max_y - start_y).is_less(0.15)


func _add_ground() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	shape.shape = box
	ground.add_child(shape)
	ground.collision_layer = 1 << (Field.LAYER_GROUND - 1)
	add_child(ground)
	ground.global_position = Vector3(0, -0.5, 0)
	_nodes.append(ground)


func test_loose_ball_applies_damping_from_data() -> void:
	_ball.lateral_tuning.loose_linear_damp = 0.7
	_ball.lateral_tuning.loose_angular_damp = 1.9
	_loose_at(Vector3(0, 0.1, 5))
	var body: RigidBody3D = _ball.get_node("Loose")
	assert_float(body.linear_damp).is_equal_approx(0.7, 0.0001)
	assert_float(body.angular_damp).is_equal_approx(1.9, 0.0001)
	assert_int(body.linear_damp_mode).is_equal(RigidBody3D.DAMP_MODE_REPLACE)


func test_dropped_loose_ball_comes_to_rest_and_stays_still() -> void:
	_add_ground()
	var carrier := _c(OFFENSE, Vector3(-10, 0, -10))
	_live(carrier)
	_ball.global_position = Vector3(0, 2, 0)
	_ball.fumble(Vector3(0, 0, 3))
	_ball.set_physics_process(true)
	var body: RigidBody3D = _ball.get_node("Loose")
	for i in 360:
		await get_tree().physics_frame
	var rest_pos := _ball.global_position
	assert_float(body.linear_velocity.length()).is_equal(0.0)
	assert_float(body.angular_velocity.length()).is_equal(0.0)
	for i in 60:
		await get_tree().physics_frame
		assert_float(_ball.global_position.distance_to(rest_pos)).is_less(0.001)


func test_slow_impact_does_not_rebound_with_a_bounce_gate() -> void:
	_add_ground()
	var carrier := _c(OFFENSE, Vector3(-10, 0, -10))
	_live(carrier)
	_ball.lateral_tuning.loose_bounce_gate_mps = 100.0
	_ball.global_position = Vector3(0, 2, 0)
	_ball.fumble(Vector3.ZERO)
	_ball.set_physics_process(true)
	var rose := false
	var last_y := 2.0
	var landed := false
	for i in 120:
		await get_tree().physics_frame
		var y := _ball.global_position.y
		if y < 0.4:
			landed = true
		if landed and y > last_y + 0.01:
			rose = true
		last_y = y
	assert_bool(landed).is_true()
	assert_bool(rose).is_false()


func test_defense_that_recovers_cannot_throw_a_forward_pass() -> void:
	var qb := _c(OFFENSE, Vector3(0, 0, -5))
	var wr := _c(OFFENSE, Vector3(0, 0, 12))
	_ball.receivers_by_slot = [wr]
	_live(qb)
	_ball.global_position = Vector3(0, 0.1, -6)
	_ball.fumble()
	_ball.get_node("Loose").freeze = true
	var de := _c(DEFENSE, Vector3(0, 0, -6))
	_ball.advance(STEP)
	assert_object(_ball.holder).is_same(de)
	assert_bool(_ball.can_throw()).is_false()
	assert_bool(_ball.accepts_pass_input()).is_false()
	assert_bool(_ball.throw_to_slot(0, true)).is_false()


func test_holding_team_survives_a_loose_ball() -> void:
	var lb := _c(DEFENSE, Vector3(0, 0, 5))
	_live(lb)
	assert_int(_ball.holding_team()).is_equal(DEFENSE)
	_ball.fumble()
	assert_object(_ball.holder).is_null()
	assert_int(_ball.holding_team()).is_equal(DEFENSE)
	assert_int(_ball.holding_dir()).is_equal(-1)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_int(_ball.holding_team()).is_equal(DEFENSE)
	# The next snap starts over with the offense.
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	assert_int(_ball.holding_team()).is_equal(OFFENSE)


func test_whistle_while_pitched_kills_the_ball() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	_c(OFFENSE, Vector3(4, 0, 6))
	_live(carrier)
	_ball.lateral()
	_ball.advance(STEP)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_int(_ball.state).is_equal(Ball.State.DEAD)
	_fly()
	assert_array(_events("lateral_caught")).is_empty()
	assert_array(_events("fumbled")).is_empty()


func test_fumble_outside_live_play_does_nothing() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	_ball.give_to(carrier)
	_ball.fumble()
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_array(_events("fumbled")).is_empty()


# --- designed toss pitch (#384) ---

func test_designed_toss_is_caught_on_a_moving_runner_and_never_goes_forward() -> void:
	var qb := _c(OFFENSE, Vector3(0, 0, 10))
	var back := _c(OFFENSE, Vector3(5, 0, 8))
	_live(qb)
	var max_z := -INF
	assert_bool(_ball.pitch_designed_toss(back)).is_true()
	assert_int(_ball.state).is_equal(Ball.State.LATERAL)
	assert_array(_log.back()).is_equal(["lateraled", qb, back])
	while _ball.state == Ball.State.LATERAL:
		_ball.advance(STEP)
		max_z = maxf(max_z, _ball.global_position.z)
	assert_object(_ball.holder).is_same(back)
	assert_array(_log.back()).is_equal(["lateral_caught", back])
	assert_float(max_z).is_less_equal(10.0 + 0.001)


func test_designed_toss_refuses_bad_targets() -> void:
	var qb := _c(OFFENSE, Vector3(0, 0, 10))
	var foe := _c(DEFENSE, Vector3(4, 0, 10))
	var far := _c(OFFENSE, Vector3(40, 0, 10))
	_live(qb)
	assert_bool(_ball.pitch_designed_toss(null)).is_false()
	assert_bool(_ball.pitch_designed_toss(qb)).is_false()
	assert_bool(_ball.pitch_designed_toss(foe)).is_false()
	assert_bool(_ball.pitch_designed_toss(far)).is_false()
	assert_int(_ball.state).is_equal(Ball.State.HELD)


func test_a_mishandled_designed_toss_becomes_a_live_fumble() -> void:
	var qb := _c(OFFENSE, Vector3(0, 0, 10))
	var back := _c(OFFENSE, Vector3(5, 0, 8))
	_ball.lateral_tuning.toss_catch_base = 0.0
	_live(qb)
	assert_bool(_ball.pitch_designed_toss(back)).is_true()
	_fly()
	assert_int(_ball.state).is_equal(Ball.State.LOOSE)
	assert_array(_log.back()).is_equal(["fumbled"])
	assert_array(_events("lateral_caught")).is_empty()
	assert_int(_whistles).is_equal(0)


func test_a_toss_that_lands_outside_the_widened_reach_is_dropped() -> void:
	var qb := _c(OFFENSE, Vector3(0, 0, 10))
	var back := _c(OFFENSE, Vector3(5, 0, 8))
	_live(qb)
	assert_bool(_ball.pitch_designed_toss(back)).is_true()
	back.global_position = Vector3(5, 0, -30)
	_fly()
	assert_int(_ball.state).is_equal(Ball.State.LOOSE)


func test_toss_reach_multiplier_comes_from_tuning() -> void:
	var qb := _c(OFFENSE, Vector3(0, 0, 10))
	var back := _c(OFFENSE, Vector3(5, 0, 8))
	_ball.tuning.catch_radius_m = 1.0
	_ball.lateral_tuning.pitch_arrival_reach_m = 0.0  # reach = catch_radius_m
	_ball.lateral_tuning.pitch_hands_reach_m = 0.0
	_live(qb)
	assert_bool(_ball.pitch_designed_toss(back)).is_true()
	var landing := _ball.position_in(_ball.flight_time_left())
	# Move the runner just outside 1x reach but inside the tuned multiplier.
	var off := 1.0 * (1.0 + _ball.lateral_tuning.toss_reach_multiplier) * 0.5
	back.global_position = Vector3(landing.x + off, 0, landing.z)
	_ball.lateral_tuning.toss_reach_multiplier = 1.0
	_fly()
	assert_int(_ball.state).is_equal(Ball.State.LOOSE)


# Runner nudge (#556): a fast runner brushing a loose ball adds some of their velocity.
func _brush(factor: float, runner_velocity: Vector3) -> Vector3:
	_ball.lateral_tuning.runner_nudge_factor = factor
	_loose_at(Vector3(0, 0.1, 0))
	var loose: RigidBody3D = _ball.get_node("Loose")
	loose.freeze = false
	loose.linear_velocity = Vector3.ZERO
	var runner := _c(DEFENSE, Vector3(0, 0, 1.4))
	runner.velocity = runner_velocity
	_ball.advance(STEP)
	return loose.linear_velocity


func test_runner_nudge_is_off_by_default() -> void:
	assert_float(_ball.lateral_tuning.runner_nudge_factor).is_equal(0.0)
	assert_vector(_brush(0.0, Vector3(0, 0, -8))).is_equal(Vector3.ZERO)


func test_runner_nudge_follows_runner_when_on() -> void:
	var v := _brush(0.5, Vector3(0, 0, -8))
	assert_float(v.z).is_equal_approx(-4.0, 0.001)


func test_runner_nudge_scales_with_speed() -> void:
	var slow := _brush(0.5, Vector3(0, 0, -6)).length()
	after_test()
	before_test()
	var fast := _brush(0.5, Vector3(0, 0, -12)).length()
	assert_float(fast).is_greater(slow)


func test_runner_nudge_scales_with_angle() -> void:
	_ball.lateral_tuning.runner_nudge_factor = 0.5
	var head_on := LooseNudge.nudge(Vector3(0, 0, -8), Vector3(0, 0, 1.4), Vector3.ZERO, _ball.lateral_tuning)
	var graze := LooseNudge.nudge(Vector3(-5.6, 0, -5.6), Vector3(0, 0, 1.4), Vector3.ZERO, _ball.lateral_tuning)
	var away := LooseNudge.nudge(Vector3(0, 0, 8), Vector3(0, 0, 1.4), Vector3.ZERO, _ball.lateral_tuning)
	# Same speed (8 m/s), but a 45 degree graze pushes less than a head-on brush.
	assert_float(graze.length()).is_less(head_on.length())
	assert_float(graze.length()).is_greater(0.0)
	assert_vector(away).is_equal(Vector3.ZERO)


func test_runner_nudge_ignores_slow_runner() -> void:
	assert_vector(_brush(0.5, Vector3(0, 0, -2))).is_equal(Vector3.ZERO)


func test_runner_nudge_happens_once_per_touch() -> void:
	var first := _brush(0.5, Vector3(0, 0, -8))
	var loose: RigidBody3D = _ball.get_node("Loose")
	loose.linear_velocity = Vector3.ZERO
	_ball.advance(STEP)
	assert_vector(loose.linear_velocity).is_equal(Vector3.ZERO)
	assert_float(first.length()).is_greater(0.0)


func test_preferred_lateral_target_gets_the_pitch_over_a_nearer_teammate() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	var lineman := _c(OFFENSE, Vector3(1, 0, 10))
	var back := _c(OFFENSE, Vector3(5, 0, 8))
	_live(carrier)
	_ball.preferred_lateral_target = back
	assert_bool(_ball.lateral()).is_true()
	assert_array(_log.back()).is_equal(["lateraled", carrier, back])
	assert_object(lineman).is_not_null()


func test_preferred_lateral_target_ahead_of_the_carrier_falls_back() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	var behind := _c(OFFENSE, Vector3(2, 0, 8))
	var ahead := _c(OFFENSE, Vector3(5, 0, 14))
	_live(carrier)
	_ball.preferred_lateral_target = ahead
	assert_bool(_ball.lateral()).is_true()
	assert_array(_log.back()).is_equal(["lateraled", carrier, behind])


func test_preferred_lateral_target_is_cleared_after_the_pitch_and_after_the_play() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	var back := _c(OFFENSE, Vector3(5, 0, 8))
	_live(carrier)
	_ball.preferred_lateral_target = back
	assert_bool(_ball.lateral()).is_true()
	assert_object(_ball.preferred_lateral_target).is_null()
	_ball.preferred_lateral_target = back
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_object(_ball.preferred_lateral_target).is_null()


func test_oblong_bounce_kick_is_deterministic_and_bounded() -> void:
	var r1 := RandomNumberGenerator.new()
	var r2 := RandomNumberGenerator.new()
	r1.seed = 12345
	r2.seed = 12345
	var k1 := Ball.oblong_bounce_kick(5.0, 1.8, r1)
	var k2 := Ball.oblong_bounce_kick(5.0, 1.8, r2)
	assert_vector(k1).is_equal_approx(k2, Vector3.ONE * 0.0001)
	assert_float(Vector2(k1.x, k1.z).length()).is_between(0.1, 1.801)
	assert_float(k1.y).is_greater(0.0)
	assert_vector(Ball.oblong_bounce_kick(5.0, 0.0, r1)).is_equal(Vector3.ZERO)


var _pitch_flight_s := 0.0


func _landing_of_a_pitch_to_a_runner(vel: Vector3) -> Vector3:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	var back := _c(OFFENSE, Vector3(4, 0, 8))
	back.velocity = vel
	_ball.lateral_tuning.pitch_scatter_m = 0.0
	_live(carrier)
	assert_bool(_ball.lateral()).is_true()
	_pitch_flight_s = _ball.flight_time_left()
	return _ball.position_in(_pitch_flight_s)


func test_a_pitch_leads_a_running_teammate_to_where_he_will_be() -> void:
	var vel := Vector3(5.0, 0.0, -1.0)  # runs outward and a little back
	var landing := _landing_of_a_pitch_to_a_runner(vel)
	# He is at (4, 8) when the ball leaves; the ball should meet him where he gets to.
	var arrives := Vector3(4.0, 0.0, 8.0) + vel * _pitch_flight_s
	assert_float(Vector2(landing.x, landing.z).distance_to(Vector2(arrives.x, arrives.z))).is_less(0.35)
	assert_float(landing.x).is_greater(4.0 + 1.0)


func test_a_pitch_to_a_standing_teammate_lands_on_him() -> void:
	var landing := _landing_of_a_pitch_to_a_runner(Vector3.ZERO)
	assert_float(landing.x).is_equal_approx(4.0, 0.001)
	assert_float(landing.z).is_equal_approx(8.0, 0.001)


func test_the_lead_never_puts_a_pitch_ahead_of_the_release_point() -> void:
	var landing := _landing_of_a_pitch_to_a_runner(Vector3(3.0, 0.0, 6.0))  # runs downfield
	assert_float(landing.z).is_less_equal(10.0 + 0.001)


func test_a_lead_of_zero_keeps_the_old_aim() -> void:
	_ball.lateral_tuning.lead_max_time_s = 0.0
	var landing := _landing_of_a_pitch_to_a_runner(Vector3(5.0, 0.0, 0.0))
	assert_float(landing.x).is_equal_approx(4.0, 0.001)


func test_validate_rejects_a_negative_lead_time() -> void:
	var t := _ball.lateral_tuning.duplicate() as LateralTuning
	t.lead_max_time_s = -0.1
	assert_bool(t.validate().is_empty()).is_false()


func test_a_carrier_running_upfield_leads_a_back_who_runs_upfield_with_him() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	carrier.velocity = Vector3(0, 0, 5.4)
	var back := _c(OFFENSE, Vector3(-3, 0, 9))
	back.velocity = Vector3(-1.0, 0, 4.8)
	_ball.lateral_tuning.pitch_scatter_m = 0.0
	_live(carrier)
	assert_bool(_ball.lateral()).is_true()
	var flight := _ball.flight_time_left()
	var landing := _ball.position_in(flight)
	var arrives := Vector2(-3.0, 9.0) + Vector2(-1.0, 4.8) * flight
	assert_float(Vector2(landing.x, landing.z).distance_to(arrives)).is_less(0.35)
	assert_float(landing.z).is_greater(10.0)  # ahead of the release point, behind the carrier's own run


func test_the_forward_allowance_is_capped() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 0))
	carrier.velocity = Vector3(0, 0, 12.0)
	var back := _c(OFFENSE, Vector3(-3, 0, -1))
	back.velocity = Vector3(0, 0, 12.0)
	_ball.lateral_tuning.pitch_scatter_m = 0.0
	_live(carrier)
	assert_bool(_ball.lateral()).is_true()
	var landing := _ball.position_in(_ball.flight_time_left())
	assert_float(landing.z).is_less_equal(_ball.lateral_tuning.max_forward_allow_m + 0.001)


func test_a_forward_allowance_of_zero_keeps_the_release_point_rule() -> void:
	_ball.lateral_tuning.max_forward_allow_m = 0.0
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	carrier.velocity = Vector3(0, 0, 5.4)
	var back := _c(OFFENSE, Vector3(-3, 0, 8))
	back.velocity = Vector3(-1.0, 0, 4.8)
	_ball.lateral_tuning.pitch_scatter_m = 0.0
	_live(carrier)
	assert_bool(_ball.lateral()).is_true()
	assert_float(_ball.position_in(_ball.flight_time_left()).z).is_less_equal(10.0 + 0.001)


func test_validate_rejects_a_negative_forward_allowance() -> void:
	var t := _ball.lateral_tuning.duplicate() as LateralTuning
	t.max_forward_allow_m = -1.0
	assert_bool(t.validate().is_empty()).is_false()


func test_fumble_spawn_clamps_inside_arena_walls() -> void:
	var arena := load("res://data/arenas/capsule_7v7.tres") as ArenaData
	_ball.arena = arena
	var carrier := _c(OFFENSE, Vector3(0, 0, 5))
	_live(carrier)
	var half_w := arena.total_width_m() * 0.5
	_ball.global_position = Vector3(half_w + 2.0, 1.0, 5.0)
	_ball.fumble(Vector3.ZERO)
	var body: RigidBody3D = _ball.get_node("Loose")
	assert_float(body.global_position.x).is_less_equal(half_w - 0.24)


func test_loose_ball_exiting_arena_blows_whistle_and_keeps_fumbling_team() -> void:
	var arena := load("res://data/arenas/capsule_7v7.tres") as ArenaData
	_ball.arena = arena
	var defender := _c(DEFENSE, Vector3(0, 0, 5))
	_live(defender)
	var oob_spots: Array = []
	_ball.fumbled_out_of_bounds.connect(func(spot: Vector3, team_id: int) -> void:
		oob_spots.append([spot, team_id]))
	# Backward fumble OOB (DEFENSE attacks -Z, so +Z is backward): spotted at exit point.
	_ball.fumble(Vector3(10.0, 0.0, 0.0))
	var loose: RigidBody3D = _ball.get_node("Loose")
	var half_w := arena.total_width_m() * 0.5
	loose.global_position = Vector3(half_w + 1.0, 0.5, 14.0)
	_ball.advance(STEP)
	assert_int(_ball.state).is_equal(Ball.State.DEAD)
	assert_int(_whistles).is_equal(1)
	assert_array(oob_spots).has_size(1)
	assert_int(oob_spots[0][1]).is_equal(DEFENSE)
	assert_float((oob_spots[0][0] as Vector3).x).is_equal_approx(half_w, 0.01)
	assert_float((oob_spots[0][0] as Vector3).z).is_equal_approx(14.0, 0.01)

	# Forward fumble OOB (DEFENSE attacks -Z, so -Z is forward): returns to fumble origin.
	_whistles = 0
	oob_spots.clear()
	_live(defender)
	_ball.fumble(Vector3.ZERO)
	loose.global_position = Vector3(half_w + 1.0, 0.5, -5.0)
	_ball.advance(STEP)
	assert_int(_ball.state).is_equal(Ball.State.DEAD)
	assert_int(_whistles).is_equal(1)
	assert_array(oob_spots).has_size(1)
	assert_float((oob_spots[0][0] as Vector3).x).is_equal_approx(0.0, 0.01)
	assert_float((oob_spots[0][0] as Vector3).z).is_equal_approx(5.0, 0.01)

	# Falling into the void below the turf forward of origin also returns to origin.
	_whistles = 0
	oob_spots.clear()
	_live(defender)
	_ball.fumble(Vector3.ZERO)
	loose.global_position = Vector3(0.0, -1.0, 2.0)
	_ball.advance(STEP)
	assert_int(_ball.state).is_equal(Ball.State.DEAD)
	assert_int(_whistles).is_equal(1)
	assert_array(oob_spots).has_size(1)
	assert_float((oob_spots[0][0] as Vector3).z).is_equal_approx(5.0, 0.01)

	# A dropped lateral going forward out of bounds spots where the lateral happened.
	_whistles = 0
	oob_spots.clear()
	var pitcher := _c(OFFENSE, Vector3(2.0, 0.0, 10.0))
	_c(OFFENSE, Vector3(-2.0, 0.0, 7.0))
	_live(pitcher)
	assert_bool(_ball.lateral()).is_true()
	_ball.fumble(Vector3(10.0, 0.0, 0.0))
	loose.global_position = Vector3(half_w + 1.0, 0.5, 14.0)
	_ball.advance(STEP)
	assert_int(_ball.state).is_equal(Ball.State.DEAD)
	assert_int(_whistles).is_equal(1)
	assert_array(oob_spots).has_size(1)
	assert_int(oob_spots[0][1]).is_equal(OFFENSE)
	assert_float((oob_spots[0][0] as Vector3).z).is_equal_approx(10.0, 0.01)


func test_low_lateral_leads_and_connects_with_running_teammate() -> void:
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	carrier.velocity = Vector3(0, 0, 6.0)
	var back := _c(OFFENSE, Vector3(-4, 0, 8))
	back.velocity = Vector3(0, 0, 6.0)
	_live(carrier)
	assert_bool(_ball.lateral()).is_true()
	var flight := _ball.flight_time_left()
	var peak := _ball.position_in(flight * 0.5)
	assert_float(peak.y).is_less(_ball.tuning.catch_height_m + _ball.lateral_tuning.pitch_min_rise_m + 0.1)
	for _i in ceili(flight / 0.016) + 5:
		back.global_position += back.velocity * 0.016
		_ball.advance(0.016)
		if _ball.state == Ball.State.HELD:
			break
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_object(_ball.holder).is_same(back)


func test_a_pitch_is_caught_where_it_meets_a_teammate_who_ran_past_the_aim_point() -> void:
	# #867: the back was running when the pitch went, then cut back toward the
	# carrier; the ball passes right by his hands before its aim point.
	var carrier := _c(OFFENSE, Vector3(0, 0, 5))
	var back := _c(OFFENSE, Vector3(-3, 0, 4))
	back.velocity = Vector3(-5, 0, 0)
	_live(carrier)
	assert_bool(_ball.lateral()).is_true()
	back.velocity = Vector3.ZERO
	var landing := _ball.position_in(_ball.flight_time_left())
	assert_float(Vector2(landing.x - back.global_position.x, landing.z - back.global_position.z).length()) \
		.is_greater(_ball.lateral_tuning.pitch_arrival_reach_m)
	_fly()
	assert_array(_events("lateral_caught")).has_size(1)
	assert_object(_ball.holder).is_same(back)


func test_without_the_hands_check_that_pitch_comes_loose() -> void:
	_ball.lateral_tuning.pitch_hands_reach_m = 0.0
	var carrier := _c(OFFENSE, Vector3(0, 0, 5))
	var back := _c(OFFENSE, Vector3(-3, 0, 4))
	back.velocity = Vector3(-5, 0, 0)
	_live(carrier)
	assert_bool(_ball.lateral()).is_true()
	back.velocity = Vector3.ZERO
	_fly()
	assert_array(_events("lateral_caught")).is_empty()
	assert_array(_events("fumbled")).has_size(1)


func test_a_pitch_reaches_a_little_farther_at_arrival_than_a_pass() -> void:
	assert_float(_ball.lateral_tuning.pitch_arrival_reach_m).is_greater(_ball.tuning.catch_radius_m)
	var carrier := _c(OFFENSE, Vector3(0, 0, 5))
	var back := _c(OFFENSE, Vector3(-4, 0, 3))
	_ball.lateral_tuning.pitch_hands_reach_m = 0.0
	_live(carrier)
	assert_bool(_ball.lateral()).is_true()
	# He steps 1.8 m off the spot: outside a pass's reach, inside a pitch's.
	var landing := _ball.position_in(_ball.flight_time_left())
	back.global_position = Vector3(landing.x - 1.8, 0.0, landing.z)
	_fly()
	assert_array(_events("lateral_caught")).has_size(1)
