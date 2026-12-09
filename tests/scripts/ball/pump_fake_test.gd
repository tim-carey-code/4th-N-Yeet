# Tests for the QB's pump fake (#113) and the pass hold timer (#145) on scripts/ball/ball.gd.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0

var _bus: Node
var _ball: Ball
var _qb: BallCatcher
var _wr: BallCatcher
var _fakes: Array = []
var _throws: Array = []
var _laterals := 0


func before_test() -> void:
	_fakes.clear()
	_throws.clear()
	_laterals = 0
	_bus = EventsScript.new()
	_ball = (load("res://scenes/match/ball.tscn") as PackedScene).instantiate()
	InstantThrows.apply(_ball)
	_ball.events = _bus
	_ball.team = 0
	_ball.human_team = 0
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	_ball.pump_faked.connect(func(r: BallCatcher) -> void: _fakes.append(r))
	_ball.thrown.connect(func(r: BallCatcher, lob: bool) -> void: _throws.append([r, lob]))
	_ball.lateraled.connect(func(_a: BallCatcher, _b: BallCatcher) -> void: _laterals += 1)
	_qb = _body(0, Vector3(0, 0, -5))
	_wr = _body(0, Vector3(0, 0, 15))
	_ball.receivers_by_slot = [_wr]
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_ball.give_to(_qb)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)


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


func _action(action: StringName, pressed: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = pressed
	_ball._unhandled_input(e)


func test_a_pump_fake_keeps_the_ball_and_the_forward_pass() -> void:
	assert_bool(_ball.pump_fake(0)).is_true()
	assert_int(_fakes.size()).is_equal(1)
	assert_object(_fakes[0]).is_same(_wr)
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_bool(_ball.is_pump_faking()).is_true()
	assert_bool(_ball.can_throw()).is_true()
	assert_array(_throws).is_empty()


func test_the_fake_motion_ends_and_he_can_fake_again_or_throw() -> void:
	_ball.pump_fake(0)
	_ball.advance(_ball.tuning.pump_fake_s + STEP)
	assert_bool(_ball.is_pump_faking()).is_false()
	assert_bool(_ball.pump_fake(0)).is_true()
	assert_bool(_ball.pump_fake(0)).is_true()
	assert_bool(_ball.throw_to_slot(0, true)).is_true()
	assert_int(_throws.size()).is_equal(1)


func test_no_fake_without_a_throw_or_a_receiver() -> void:
	assert_bool(_ball.pump_fake(3)).is_false()
	assert_bool(_ball.pump_fake(-1)).is_false()
	_qb.global_position = Vector3(0, 0, 5)  # past the line: no throw, no fake
	assert_bool(_ball.pump_fake(0)).is_false()
	_ball.human_team = 1
	_qb.global_position = Vector3(0, 0, -5)
	_action(&"pump_fake", true)
	_action(&"pass_1", true)
	assert_array(_fakes).is_empty()


func test_modifier_plus_receiver_button_fakes_instead_of_throwing() -> void:
	_action(&"pump_fake", true)
	_action(&"pass_1", true)
	_action(&"pass_1", false)
	assert_int(_fakes.size()).is_equal(1)
	assert_array(_throws).is_empty()
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	# Modifier let go: the same button throws again.
	_action(&"pump_fake", false)
	_action(&"pass_1", true)
	_action(&"pass_1", false)
	assert_int(_throws.size()).is_equal(1)


func test_a_fake_does_not_pitch_the_lateral_on_the_shared_button() -> void:
	var back := _body(0, Vector3(3, 0, -8))
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_LEFT_SHOULDER
	e.pressed = true
	_ball._unhandled_input(e)
	_action(&"pass_1", true)
	e = e.duplicate()
	e.pressed = false
	_ball._unhandled_input(e)
	assert_int(_fakes.size()).is_equal(1)
	assert_int(_laterals).is_equal(0)
	# LB tapped alone still pitches, on the release.
	e = e.duplicate()
	e.pressed = true
	_ball._unhandled_input(e)
	assert_int(_laterals).is_equal(0)
	e = e.duplicate()
	e.pressed = false
	_ball._unhandled_input(e)
	assert_int(_laterals).is_equal(1)
	back.get_parent().remove_child(back)
	back.free()


func test_hold_counts_game_time_not_wall_clock() -> void:
	# #145: a button held across a pause. The pause stops advance(), so a long
	# wall-clock gap must not turn a quick tap into a bullet.
	_action(&"pass_1", true)
	_ball.advance(_ball.tuning.hold_threshold_s * 0.5)
	OS.delay_msec(300)  # the "pause": wall-clock moves on, game time does not
	_action(&"pass_1", false)
	assert_int(_throws.size()).is_equal(1)
	assert_bool(_throws[0][1]).is_true()  # still a lob


func test_a_hold_past_the_threshold_in_game_time_is_a_bullet() -> void:
	_action(&"pass_1", true)
	_ball.advance(_ball.tuning.hold_threshold_s + 0.05)
	_action(&"pass_1", false)
	assert_bool(_throws[0][1]).is_false()
