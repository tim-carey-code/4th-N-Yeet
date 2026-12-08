# Tests for the carrier moves on the controller (issue #118): the juke, spin
# and dive actions move a body that holds the ball, do nothing otherwise, and a
# dive landing asks for the whistle.
extends GdUnitTestSuite

const SCENE := preload("res://scenes/match/player_capsule.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const ACTIONS := ["move_up", "juke_left", "juke_right", "spin", "dive"]

var _bus: Node
var _player: PlayerController
var _ball: Ball
var _dt: float
var _whistles := 0


func before_test() -> void:
	_dt = 1.0 / float(Engine.physics_ticks_per_second)
	_whistles = 0
	_bus = EventsScript.new()
	_bus.match_play_ended.connect(func() -> void: _whistles += 1)
	_player = SCENE.instantiate() as PlayerController
	_player.events = _bus
	_player.carrier_moves_need_ball = false
	add_child(_player)
	_ball = Ball.new()
	_ball.events = _bus
	add_child(_ball)
	_player.ball = _ball
	_player.set_physics_process(false)
	_ball.set_physics_process(false)
	_ball.set_process(false)


func after_test() -> void:
	for action in ACTIONS:
		Input.action_release(action)
	for n in [_player, _ball]:
		if is_instance_valid(n):
			remove_child(n)
			n.free()
	_bus.free()


func _step(seconds: float) -> void:
	for i in roundi(seconds / _dt):
		_player.physics_step(_dt)


func _run_up() -> void:
	Input.action_press("move_up")
	_step(1.5)


func _tap(action: String) -> void:
	Input.action_press(action)
	_player.physics_step(_dt)
	Input.action_release(action)


func test_actions_are_bound() -> void:
	for action in ACTIONS:
		assert_bool(InputMap.has_action(action)).override_failure_message("missing " + action).is_true()


func test_juke_right_moves_sideways_and_costs_speed() -> void:
	_run_up()
	var before := _player.get_speed()
	var signals: Array = []
	_player.juked.connect(func(side: int) -> void: signals.append(side))
	_tap("juke_right")
	assert_array(signals).is_equal([1])
	assert_float(_player.get_speed()).is_less(before)
	# Velocity, not position: move_and_slide uses the engine's own delta.
	var side_speed: float = _player.carrier_tuning.juke_distance_m / _player.carrier_tuning.juke_duration_s
	# Right is -X when running downfield.
	assert_float(_player.carrier_moves.last_extra.x).is_equal_approx(-side_speed, 0.01)
	_step(_player.carrier_tuning.juke_duration_s + 0.1)
	assert_float(_player.carrier_moves.last_extra.length()).is_equal(0.0)


func test_juke_left_goes_to_the_other_side() -> void:
	_run_up()
	_tap("juke_left")
	assert_float(_player.carrier_moves.last_extra.x).is_greater(0.0)


func test_juke_cooldown_refuses_a_second_press() -> void:
	_run_up()
	var refused: Array = []
	_player.carrier_move_refused.connect(func(r: int) -> void: refused.append(r))
	_tap("juke_right")
	_step(_player.carrier_tuning.juke_duration_s + 0.05)
	_tap("juke_right")
	assert_array(refused).is_equal([CarrierMoves.Check.COOLDOWN])


func test_spin_starts_turns_and_slows() -> void:
	_run_up()
	var before := _player.get_speed()
	var started := [false]
	_player.spun.connect(func() -> void: started[0] = true)
	_tap("spin")
	assert_bool(started[0]).is_true()
	assert_int(_player.carrier_moves.state).is_equal(CarrierMoves.State.SPIN)
	assert_float(_player.get_speed()).is_less(before * 0.9)
	_step(_player.carrier_tuning.spin_duration_s + 0.05)
	assert_int(_player.carrier_moves.state).is_equal(CarrierMoves.State.NONE)


func test_dive_goes_faster_and_ends_the_play_on_landing() -> void:
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	_run_up()
	var landed := [false]
	_player.dive_landed.connect(func() -> void: landed[0] = true)
	_tap("dive")
	assert_int(_player.carrier_moves.state).is_equal(CarrierMoves.State.DIVE)
	assert_float(_player.carrier_moves.last_extra.z).is_equal_approx(
			_player.carrier_tuning.dive_extra_reach_m / _player.carrier_tuning.dive_duration_s, 0.01)
	assert_int(_whistles).is_equal(0)
	_step(_player.carrier_tuning.dive_duration_s + 0.1)
	assert_bool(landed[0]).is_true()
	assert_int(_whistles).is_equal(1)


func test_no_moves_without_the_ball() -> void:
	_player.carrier_moves_need_ball = true
	_run_up()
	var refused: Array = []
	_player.carrier_move_refused.connect(func(r: int) -> void: refused.append(r))
	_tap("spin")
	_tap("juke_left")
	assert_array(refused).is_equal([PlayerController.NOT_CARRYING, PlayerController.NOT_CARRYING])
	assert_int(_player.carrier_moves.state).is_equal(CarrierMoves.State.NONE)


func test_ai_commands_start_moves() -> void:
	_player.human_controlled = false
	_player.move_command = Vector3(0, 0, 1)
	_step(1.5)
	_player.juke_command = 1
	_player.physics_step(_dt)
	assert_int(_player.carrier_moves.state).is_equal(CarrierMoves.State.JUKE)
	_player.juke_command = 0
	_step(_player.carrier_tuning.juke_cooldown_s + 0.1)
	_player.spin_command = true
	_player.physics_step(_dt)
	assert_int(_player.carrier_moves.state).is_equal(CarrierMoves.State.SPIN)


func test_leaving_live_play_clears_a_move() -> void:
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	_run_up()
	_tap("spin")
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_int(_player.carrier_moves.state).is_equal(CarrierMoves.State.NONE)
