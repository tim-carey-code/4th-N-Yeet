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
	_ball.events = _bus
	_ball.rng.seed = 1
	_ball.team = OFFENSE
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
	_ball.tuning = _ball.tuning.duplicate()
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
	# Exactly on the line still counts as behind it.
	_qb.global_position = Vector3(0, 0, 0)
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
