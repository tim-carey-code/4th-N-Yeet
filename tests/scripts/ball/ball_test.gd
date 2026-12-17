# Tests for scripts/ball/ball.gd: throwing and catching (issue #20).
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const OFFENSE := 0
const DEFENSE := 1
const STEP := 1.0 / 60.0

var _bus: Node
var _ball: Ball
var _qb: Node3D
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
	# Make catches certain so these tests check the flow, not the odds.
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.catch_base = 1.0
	_ball.team = OFFENSE
	_ball.human_team = OFFENSE
	_ball.line_of_scrimmage_z = 0.0
	_ball.attack_dir = 1
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	_ball.thrown.connect(func(r: BallCatcher, lob: bool) -> void: _log.append(["thrown", r, lob]))
	_ball.caught.connect(func(c: BallCatcher) -> void: _log.append(["caught", c]))
	_ball.incomplete.connect(func() -> void: _log.append(["incomplete"]))
	_ball.intercepted.connect(func(c: BallCatcher) -> void: _log.append(["intercepted", c]))
	_qb = _node(Node3D.new(), Vector3(0, 0, -5))


func after_test() -> void:
	for n in _nodes + [_ball]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	_bus.free()


func _node(n: Node3D, pos: Vector3) -> Node3D:
	add_child(n)
	n.global_position = pos
	_nodes.append(n)
	return n


func _catcher(team: int, pos: Vector3, catching := 100) -> BallCatcher:
	var c := BallCatcher.new()
	c.team = team
	c.catching = catching
	return _node(c, pos) as BallCatcher


func _snap() -> void:
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_ball.give_to(_qb)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)


func _fly() -> void:
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT:
			return
		_ball.advance(STEP)


func test_tap_is_lob_and_hold_is_bullet() -> void:
	var t: BallTuning = _ball.tuning
	assert_bool(Ball.is_lob_press(t.hold_threshold_s * 0.5, t)).is_true()
	assert_bool(Ball.is_lob_press(t.hold_threshold_s, t)).is_false()
	assert_bool(Ball.is_lob_press(1.0, t)).is_false()


func test_ball_is_on_the_ball_layer_only() -> void:
	var body: Area3D = _ball.get_node("Body")
	assert_int(body.collision_layer).is_equal(1 << (Field.LAYER_BALL - 1))
	assert_int(body.collision_mask).is_equal(0)


func test_lob_and_bullet_are_caught() -> void:
	var wr := _catcher(OFFENSE, Vector3(4, 0, 15))
	_ball.receivers_by_slot = [wr]
	for is_lob: bool in [true, false]:
		_snap()
		assert_bool(_ball.throw_to_slot(0, is_lob)).is_true()
		assert_int(_ball.state).is_equal(Ball.State.IN_FLIGHT)
		_fly()
		assert_int(_ball.state).is_equal(Ball.State.HELD)
		assert_object(_ball.holder).is_same(wr)
		assert_array(_log.back()).is_equal(["caught", wr])
		assert_int(_whistles).is_equal(0)
		# The ball arrived where the receiver's hands are.
		assert_float(_ball.global_position.distance_to(wr.global_position + Vector3.UP * _ball.tuning.catch_height_m)).is_less(0.1)
		_log.clear()


func test_a_hundred_yard_aim_lands_at_the_holders_throw_power_limit() -> void:
	var qb := _node(preload("res://scenes/match/player_capsule.tscn").instantiate(),
			Vector3(0, 0, -5)) as PlayerController
	qb.set_physics_process(false)
	var data := PlayerData.new()
	qb.set_player_data(data)
	_qb = qb
	var wr := _catcher(OFFENSE, qb.position + Vector3.BACK * 100.0 * ArenaData.YARDS_TO_METERS)
	_ball.receivers_by_slot = [wr]
	var expected_ranges: Array[float] = []
	for rating: int in [95, 55]:
		data.throw_power = rating
		_snap()
		assert_bool(_ball.throw_to_slot(0, true)).is_true()
		var landing := _ball.position_in(_ball.flight_time_left())
		var range_m := landing.z - qb.position.z
		assert_float(range_m).is_equal_approx(_ball.pass_tuning.max_range_m(rating), 0.02)
		expected_ranges.append(range_m)
	assert_float(expected_ranges[0]).is_between(48.0, 52.0)
	assert_float(expected_ranges[0] - expected_ranges[1]).is_greater(12.0)


func test_lob_flies_higher_than_bullet() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, 20))
	_ball.receivers_by_slot = [wr]
	var peaks: Array[float] = []
	for is_lob: bool in [true, false]:
		_snap()
		_ball.throw_to_slot(0, is_lob)
		var peak := 0.0
		while _ball.state == Ball.State.IN_FLIGHT:
			_ball.advance(STEP)
			peak = maxf(peak, _ball.global_position.y)
		peaks.append(peak)
	assert_float(peaks[0]).is_greater(peaks[1])


func test_nobody_there_is_incomplete_and_whistled() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, 15))
	_ball.receivers_by_slot = [wr]
	_snap()
	_ball.throw_to_slot(0, true)
	# The receiver leaves; nobody is at the landing spot.
	wr.global_position = Vector3(15, 0, 15)
	_fly()
	assert_int(_ball.state).is_equal(Ball.State.DEAD)
	assert_array(_log.back()).is_equal(["incomplete"])
	assert_int(_whistles).is_equal(1)


func test_defender_alone_intercepts() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, 15))
	_ball.receivers_by_slot = [wr]
	var cb := _catcher(DEFENSE, Vector3(0, 0, 15), 100)
	_ball.tuning.interception_base = 1.0
	_snap()
	_ball.throw_to_slot(0, false)
	wr.global_position = Vector3(10, 0, 15)
	_fly()
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_object(_ball.holder).is_same(cb)
	assert_array(_log.back()).is_equal(["intercepted", cb])
	assert_int(_whistles).is_equal(0)


func test_only_one_forward_pass_per_play() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, -2))
	var wr2 := _catcher(OFFENSE, Vector3(3, 0, -3))
	_ball.receivers_by_slot = [wr, wr2]
	_snap()
	assert_bool(_ball.throw_to_slot(0, true)).is_true()
	_fly()
	assert_object(_ball.holder).is_same(wr)
	# Caught behind the line, but the play's forward pass is used.
	assert_bool(_ball.throw_to_slot(1, true)).is_false()
	# The next play allows a pass again.
	_snap()
	assert_bool(_ball.throw_to_slot(1, true)).is_true()


func test_no_pass_from_past_the_line() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, 20))
	_ball.receivers_by_slot = [wr]
	_snap()
	_qb.global_position = Vector3(0, 0, 0.5)
	assert_bool(_ball.can_throw()).is_false()
	assert_bool(_ball.throw_to_slot(0, true)).is_false()
	assert_int(_ball.state).is_equal(Ball.State.HELD)


func test_crossing_the_line_disables_passing_until_the_next_play() -> void:
	var wr := _catcher(OFFENSE, Vector3(4, 0, 15))
	_ball.receivers_by_slot = [wr]
	for direction: int in [1, -1]:
		_ball.attack_dir = direction
		_ball.line_of_scrimmage_z = 2.0
		wr.position.z = 2.0 + direction * 12.0
		_qb.position.z = 2.0
		_snap()
		# Exactly on the line is legal before crossing.
		assert_bool(_ball.can_throw()).is_true()
		_qb.position.z += 0.5 * direction
		_ball.advance(STEP)
		_qb.position.z -= 2.0 * direction
		assert_bool(_ball.can_throw()).is_false()
		assert_bool(_ball.accepts_pass_input()).is_false()
		assert_bool(_ball.throw_to_slot(0, true)).is_false()
		assert_bool(_ball.throw_away()).is_false()
		_snap()
		assert_bool(_ball.throw_to_slot(0, true)).is_true()


func test_no_forward_pass_when_passes_are_disabled_for_a_run_try() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, 20))
	_ball.receivers_by_slot = [wr]
	_ball.forward_passes_disabled = true
	_snap()
	assert_bool(_ball.can_throw()).is_false()
	assert_bool(_ball.throw_to_slot(0, true)).is_false()
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	_ball.forward_passes_disabled = false
	assert_bool(_ball.throw_to_slot(0, true)).is_true()


func test_line_works_attacking_the_other_way() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, -20))
	_ball.receivers_by_slot = [wr]
	_ball.attack_dir = -1
	_snap()
	_qb.global_position = Vector3(0, 0, 3)
	assert_bool(_ball.can_throw()).is_true()
	_qb.global_position = Vector3(0, 0, -1)
	assert_bool(_ball.can_throw()).is_false()


func test_no_throws_outside_live_play() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, 15))
	_ball.receivers_by_slot = [wr]
	_ball.give_to(_qb)
	assert_bool(_ball.throw_to_slot(0, true)).is_false()
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	assert_bool(_ball.throw_to_slot(0, true)).is_false()
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_bool(_ball.throw_to_slot(0, true)).is_false()


func test_bad_slots_are_refused() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, 15))
	var cb := _catcher(DEFENSE, Vector3(3, 0, 15))
	_ball.receivers_by_slot = [wr, null, cb]
	_snap()
	assert_bool(_ball.throw_to_slot(-1, true)).is_false()
	assert_bool(_ball.throw_to_slot(1, true)).is_false()
	assert_bool(_ball.throw_to_slot(2, true)).is_false()
	assert_bool(_ball.throw_to_slot(9, true)).is_false()
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_array(_log).is_empty()


func test_slots_scale_past_seven_players() -> void:
	# 11v11 can have more eligible receivers; slots map by roster position.
	var slots: Array[BallCatcher] = []
	for i in 5:
		slots.append(_catcher(OFFENSE, Vector3(-8 + i * 4, 0, 12)))
	_ball.receivers_by_slot = slots
	_snap()
	assert_bool(_ball.throw_to_slot(4, false)).is_true()
	assert_object(_log.back()[1]).is_same(slots[4])


func test_play_ending_mid_flight_kills_the_ball() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, 25))
	_ball.receivers_by_slot = [wr]
	_snap()
	_ball.throw_to_slot(0, true)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_int(_ball.state).is_equal(Ball.State.DEAD)


func test_held_ball_follows_the_holder() -> void:
	_ball.give_to(_qb)
	_qb.global_position = Vector3(2, 0, -7)
	_ball.advance(STEP)
	assert_vector(_ball.global_position).is_equal_approx(Vector3(2, _ball.tuning.catch_height_m, -7), Vector3.ONE * 0.001)


# --- Input: pass buttons share controller buttons with snap, jump and tackles ---

func _press(slot: int, pressed: bool) -> void:
	var e := InputEventAction.new()
	e.action = StringName("pass_%d" % (slot + 1))
	e.pressed = pressed
	_ball._unhandled_input(e)


func test_tap_throws_a_lob_and_hold_a_bullet() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, 15))
	_ball.receivers_by_slot = [wr]
	_snap()
	_press(0, true)
	_press(0, false)
	assert_array(_log.back()).is_equal(["thrown", wr, true])
	_fly()
	_snap()
	_press(0, true)
	# Held past the threshold: the bullet goes without waiting for the release.
	_ball.advance(_ball.tuning.hold_threshold_s + 0.05)
	_ball._process(0.0)
	assert_array(_log.back()).is_equal(["thrown", wr, false])
	_press(0, false)
	assert_int(_log.filter(func(e: Array) -> bool: return e[0] == "thrown").size()).is_equal(2)


func test_snap_button_held_into_live_play_throws_nothing() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, 15))
	_ball.receivers_by_slot = [wr]
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_ball.give_to(_qb)
	# A (pass_1) is also snap: pressed before the snap, released after it.
	_press(0, true)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	_ball.advance(1.0)
	_ball._process(0.0)
	_press(0, false)
	assert_array(_log).is_empty()
	assert_int(_ball.state).is_equal(Ball.State.HELD)


func test_human_on_defense_never_throws_for_the_offense() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, 15))
	_ball.receivers_by_slot = [wr]
	_ball.human_team = DEFENSE
	_snap()
	_press(0, true)
	_press(0, false)
	assert_bool(_ball.accepts_pass_input()).is_false()
	assert_array(_log).is_empty()


func test_no_human_means_no_pass_input() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, 15))
	_ball.receivers_by_slot = [wr]
	_ball.human_team = -1
	_snap()
	_press(0, true)
	_press(0, false)
	assert_array(_log).is_empty()


func test_press_is_dropped_when_the_play_ends() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, 15))
	_ball.receivers_by_slot = [wr]
	_snap()
	_press(0, true)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	_snap()
	_press(0, false)
	assert_array(_log).is_empty()


func test_ball_is_not_caught_before_it_arrives() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, 20))
	_ball.receivers_by_slot = [wr]
	_snap()
	_ball.throw_to_slot(0, true)
	# Step to just short of arrival.
	for i in 20:
		_ball.advance(STEP)
	assert_int(_ball.state).is_equal(Ball.State.IN_FLIGHT)
	assert_bool(_log.any(func(e: Array) -> bool: return e[0] == "caught")).is_false()


func test_incomplete_pass_whistles_a_real_state_machine() -> void:
	var machine := MatchStateMachine.new()
	machine.events = _bus
	add_child(machine)
	_nodes.append(machine)
	var wr := _catcher(OFFENSE, Vector3(0, 0, 15))
	_ball.receivers_by_slot = [wr]
	machine.start_match()
	machine.lock_play_calls()
	_ball.give_to(_qb)
	machine.snap_ball()
	assert_bool(_ball.throw_to_slot(0, true)).is_true()
	wr.global_position = Vector3(15, 0, 15)
	_fly()
	assert_int(machine.get_phase()).is_equal(MatchStateMachine.Phase.WHISTLE)


func test_leading_pass_is_caught_in_stride_by_moving_receiver() -> void:
	for is_lob: bool in [true, false]:
		var wr := _catcher(OFFENSE, Vector3(-4, 0, 12))
		wr.velocity = Vector3(2, 0, 8)
		_ball.receivers_by_slot = [wr]
		_snap()
		assert_bool(_ball.throw_to_slot(0, is_lob)).is_true()
		for i in 600:
			if _ball.state != Ball.State.IN_FLIGHT:
				break
			wr.global_position += wr.velocity * STEP
			_ball.advance(STEP)
		assert_int(_ball.state).is_equal(Ball.State.HELD)
		assert_object(_ball.holder).is_same(wr)
		assert_array(_log.back()).is_equal(["caught", wr])
		_log.clear()


func test_empty_slot_press_is_ignored_and_keeps_active_press() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, 15))
	_ball.receivers_by_slot = [wr, null]
	_snap()
	_press(1, true)
	assert_int(_ball._press_slot).is_equal(-1)
	_press(0, true)
	_press(1, true)
	assert_int(_ball._press_slot).is_equal(0)
	_press(0, false)
	assert_array(_log.back()).is_equal(["thrown", wr, true])


func test_freed_holder_cannot_throw() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, 15))
	_ball.receivers_by_slot = [wr]
	_snap()
	_nodes.erase(_qb)
	_qb.get_parent().remove_child(_qb)
	_qb.free()
	assert_bool(_ball.can_throw()).is_false()
	assert_bool(_ball.throw_to_slot(0, true)).is_false()


func test_hold_is_cancelled_if_qb_crosses_line() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, 15))
	_ball.receivers_by_slot = [wr]
	_snap()
	_press(0, true)
	_qb.global_position = Vector3(0, 0, 2)
	_ball.advance(_ball.tuning.hold_threshold_s + 0.05)
	_ball._process(0.0)
	assert_int(_ball._press_slot).is_equal(-1)
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_array(_log).is_empty()


## Where an unattended lob lands (it is incomplete), with this weather.
func _lob_landing_x(weather: MatchWeather) -> float:
	_ball.weather = weather
	var wr := _catcher(OFFENSE, Vector3(0, 0, 25))
	_ball.receivers_by_slot = [wr]
	_snap()
	assert_bool(_ball.throw_to_slot(0, true)).is_true()
	wr.global_position = Vector3(-15, 0, 25)
	_fly()
	return _ball.global_position.x


## Weather (#378): wind carries a pass; clear weather leaves it alone.
func test_wind_drifts_a_lob_and_clear_weather_does_not() -> void:
	var clear_x := _lob_landing_x(MatchWeather.new())
	var windy := MatchWeather.new(MatchWeather.preset_for(WeatherPreset.Kind.WINDY))
	var windy_x := _lob_landing_x(windy)
	assert_float(windy_x).is_greater(clear_x + 0.5)


func test_catch_chance_scale_zero_means_no_catches() -> void:
	var wr := _catcher(OFFENSE, Vector3(0, 0, 15))
	_ball.receivers_by_slot = [wr]
	_ball.catch_chance_scale = 0.0
	_snap()
	_ball.throw_to_slot(0, true)
	_fly()
	assert_array(_log.back()).is_equal(["incomplete"])


func _slot_joy_button(action: StringName, device: int, pressed: bool) -> InputEventJoypadButton:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton:
			var btn := ev.duplicate() as InputEventJoypadButton
			btn.device = device
			btn.pressed = pressed
			return btn
	return null


func test_player_2_slot_uses_p2_pass_and_lateral_actions_and_ignores_player_1() -> void:
	var qb := _catcher(OFFENSE, Vector3(0, 0, -5))
	var wr := _catcher(OFFENSE, Vector3(0, 0, 15))
	var rb := _catcher(OFFENSE, Vector3(-4, 0, -6))
	_ball.receivers_by_slot = [wr, rb]
	InputService.assign_device(0, 10)
	InputService.assign_device(1, 11)
	_ball.input_player_slot = 1

	# Slot 0 pass_1 on pad 10 must be ignored; p2_pass_1 on pad 11 throws to slot 0.
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_ball.give_to(qb)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	var p1_pass := _slot_joy_button(InputService.action_name(0, &"pass_1"), 10, true)
	var p2_pass_press := _slot_joy_button(InputService.action_name(1, &"pass_1"), 11, true)
	var p2_pass_release := _slot_joy_button(InputService.action_name(1, &"pass_1"), 11, false)
	assert_object(p1_pass).is_not_null()
	assert_object(p2_pass_press).is_not_null()
	_ball._unhandled_input(p1_pass)
	assert_int(_ball._press_slot).is_equal(-1)
	_ball._unhandled_input(p2_pass_press)
	assert_int(_ball._press_slot).is_equal(0)
	_ball._unhandled_input(p2_pass_release)
	assert_array(_log.back()).is_equal(["thrown", wr, true])
	_fly()

	# Behind LOS, p2_lateral shares LB with p2_pump_fake so release pitches to RB.
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_ball.give_to(qb)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	var p1_lat := _slot_joy_button(InputService.action_name(0, &"lateral"), 10, true)
	var p2_lat_press := _slot_joy_button(InputService.action_name(1, &"lateral"), 11, true)
	var p2_lat_release := _slot_joy_button(InputService.action_name(1, &"lateral"), 11, false)
	assert_object(p1_lat).is_not_null()
	assert_object(p2_lat_press).is_not_null()
	_ball._unhandled_input(p1_lat)
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	_ball._unhandled_input(p2_lat_press)
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	_ball._unhandled_input(p2_lat_release)
	assert_int(_ball.state).is_equal(Ball.State.LATERAL)
	for i in 120:
		if _ball.state != Ball.State.LATERAL:
			break
		_ball.advance(STEP)

	# Past LOS (pump_fake disabled), p2_lateral pitches immediately on press.
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	qb.global_position = Vector3(0, 0, 5)
	_ball.give_to(qb)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	rb.global_position = Vector3(-4, 0, 4)
	_ball._unhandled_input(p2_lat_press)
	assert_int(_ball.state).is_equal(Ball.State.LATERAL)

	InputService.unassign_slot(0)
	InputService.unassign_slot(1)
