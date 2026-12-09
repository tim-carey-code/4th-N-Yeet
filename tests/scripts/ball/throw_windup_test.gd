# Tests for the throw windup (#263) on scripts/ball/ball.gd: a throw holds the
# ball for throw_windup_s before it leaves the hand, a second throw is ignored
# meanwhile, and a tackle, a fumble or the end of the play cancels it.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const ARENA := preload("res://data/arenas/capsule_7v7.tres")
const STEP := 1.0 / 60.0

var _bus: Node
var _ball: Ball
var _qb: BallCatcher
var _wr: BallCatcher
var _log: Array = []


func before_test() -> void:
	_log.clear()
	_bus = EventsScript.new()
	_ball = (load("res://scenes/match/ball.tscn") as PackedScene).instantiate()
	_ball.events = _bus
	_ball.team = 0
	_ball.human_team = 0
	_ball.arena = ARENA
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	_ball.thrown.connect(func(r: BallCatcher, lob: bool) -> void: _log.append(["thrown", r, lob]))
	_ball.throw_started.connect(func(t: Node3D, s: float) -> void: _log.append(["started", t, s]))
	_ball.throw_released.connect(func(t: Node3D) -> void: _log.append(["released", t]))
	_ball.throw_cancelled.connect(func(t: Node3D) -> void: _log.append(["cancelled", t]))
	_ball.wall_thrown.connect(func(r: BallCatcher, _b: float) -> void: _log.append(["wall", r]))
	_ball.thrown_away.connect(func(_at: Vector3) -> void: _log.append(["away"]))
	_qb = _body(0, Vector3(0, 0, -5))
	_wr = _body(0, Vector3(4, 0, 15))
	_ball.receivers_by_slot = [_wr]
	_live()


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


func _windup() -> float:
	return _ball.tuning.throw_windup_s


func _kinds() -> Array:
	return _log.map(func(e: Array) -> Variant: return e[0])


func test_the_shipped_windup_is_short_and_snappy() -> void:
	assert_float(_windup()).is_between(0.1, 0.2)
	assert_array(Array(_ball.tuning.validate())).is_empty()


func test_a_throw_holds_the_ball_until_the_release() -> void:
	assert_bool(_ball.throw_to_slot(0, false)).is_true()
	assert_bool(_ball.is_winding_up()).is_true()
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_object(_ball.holder).is_same(_qb)
	assert_array(_kinds()).contains_exactly(["started"])
	assert_float(_log[0][2]).is_equal_approx(_windup(), 0.0001)
	# Just before the release the ball is still in his hand.
	_ball.advance(_windup() - STEP)
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_array(_kinds()).contains_exactly(["started"])
	# Then it goes.
	_ball.advance(STEP * 2.0)
	assert_int(_ball.state).is_equal(Ball.State.IN_FLIGHT)
	assert_bool(_ball.is_winding_up()).is_false()
	assert_array(_kinds()).contains_exactly(["started", "thrown", "released"])
	assert_object(_log[1][1]).is_same(_wr)


func test_zero_windup_releases_on_the_call_frame() -> void:
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.throw_windup_s = 0.0
	assert_bool(_ball.throw_to_slot(0, true)).is_true()
	assert_int(_ball.state).is_equal(Ball.State.IN_FLIGHT)
	assert_array(_kinds()).contains_exactly(["thrown", "released"])


func test_a_second_throw_or_fake_or_pitch_is_ignored_while_winding_up() -> void:
	assert_bool(_ball.throw_to_slot(0, true)).is_true()
	assert_bool(_ball.throw_to_slot(0, false)).is_false()
	assert_bool(_ball.throw_wall_to_slot(0)).is_false()
	assert_bool(_ball.throw_away()).is_false()
	assert_bool(_ball.pump_fake(0)).is_false()
	assert_bool(_ball.lateral()).is_false()
	assert_bool(_ball.can_throw()).is_false()
	_ball.advance(_windup() + STEP)
	# Only the first throw happened, as a lob.
	assert_array(_kinds()).contains_exactly(["started", "thrown", "released"])
	assert_bool(_log[1][2]).is_true()


func test_a_tackle_during_the_windup_cancels_the_throw() -> void:
	assert_bool(_ball.throw_to_slot(0, false)).is_true()
	_ball.advance(_windup() * 0.5)
	# Tackle._mark_down whistles the play dead.
	_bus.match_play_ended.emit()
	assert_bool(_ball.is_winding_up()).is_false()
	_ball.advance(_windup() * 2.0)
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_object(_ball.holder).is_same(_qb)
	assert_array(_kinds()).contains_exactly(["started", "cancelled"])
	assert_object(_log[1][1]).is_same(_qb)


func test_a_fumble_during_the_windup_cancels_the_throw() -> void:
	assert_bool(_ball.throw_to_slot(0, false)).is_true()
	_ball.fumble()
	assert_array(_kinds()).contains_exactly(["started", "cancelled"])
	assert_int(_ball.state).is_equal(Ball.State.LOOSE)
	_ball.advance(_windup() * 2.0)
	assert_int(_ball.state).is_equal(Ball.State.LOOSE)
	assert_array(_kinds()).not_contains(["thrown"])


func test_the_play_ending_during_the_windup_cancels_it() -> void:
	assert_bool(_ball.throw_to_slot(0, false)).is_true()
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_bool(_ball.is_winding_up()).is_false()
	assert_array(_kinds()).contains_exactly(["started", "cancelled"])


func test_a_cancelled_throw_does_not_use_up_the_forward_pass() -> void:
	assert_bool(_ball.throw_to_slot(0, false)).is_true()
	_ball.cancel_windup()
	assert_bool(_ball.can_throw()).is_true()


func test_a_qb_who_crosses_the_line_in_the_windup_keeps_the_ball() -> void:
	assert_bool(_ball.throw_to_slot(0, false)).is_true()
	_qb.global_position = Vector3(0, 0, 3)
	_ball.advance(_windup() + STEP)
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_array(_kinds()).contains_exactly(["started", "cancelled"])


func test_the_release_aims_at_where_the_receiver_is_then() -> void:
	assert_bool(_ball.throw_to_slot(0, true)).is_true()
	_wr.global_position = Vector3(-6, 0, 20)
	_ball.advance(_windup() + STEP)
	assert_int(_ball.state).is_equal(Ball.State.IN_FLIGHT)
	var lands := _ball.position_in(_ball.flight_time_left())
	assert_float(Vector2(lands.x, lands.z).distance_to(Vector2(-6, 20))).is_less(2.0)


func test_a_wall_throw_winds_up_too() -> void:
	assert_bool(_ball.throw_wall_to_slot(0)).is_true()
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	_ball.advance(_windup() + STEP)
	assert_int(_ball.state).is_equal(Ball.State.IN_FLIGHT)
	assert_array(_kinds()).contains_exactly(["started", "thrown", "wall", "released"])


func test_a_throw_away_winds_up_too() -> void:
	assert_bool(_ball.throw_away()).is_true()
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	_ball.advance(_windup() + STEP)
	assert_int(_ball.state).is_equal(Ball.State.IN_FLIGHT)
	assert_array(_kinds()).contains_exactly(["started", "released"])


func test_a_refused_throw_never_starts_a_windup() -> void:
	assert_bool(_ball.throw_to_slot(5, true)).is_false()
	assert_bool(_ball.is_winding_up()).is_false()
	assert_array(_log).is_empty()


func test_windup_validation() -> void:
	var t := _ball.tuning.duplicate() as BallTuning
	t.throw_windup_s = -0.1
	assert_array(Array(t.validate())).is_not_empty()
	t.throw_windup_s = 2.0
	assert_array(Array(t.validate())).is_not_empty()
