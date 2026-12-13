# Tests for the stiff arm, truck, standing jump and hurdle on the controller
# (issue #119): the buttons start the moves for the carrier, the standing jump
# works on the turf, and the pass buttons (which share Jump and Y) win while
# the human can still throw.
extends GdUnitTestSuite

const SCENE := preload("res://scenes/match/player_capsule.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const ACTIONS := ["move_up", "turbo", "jump", "stiff_arm"]

var _bus: Node
var _player: PlayerController
var _ball: Ball
var _floor: StaticBody3D
var _dt: float


func before_test() -> void:
	# Async on purpose: the floor must reach the physics space before any step.
	_dt = 1.0 / float(Engine.physics_ticks_per_second)
	_bus = EventsScript.new()
	_floor = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	shape.shape = box
	_floor.add_child(shape)
	_floor.collision_layer = 1
	_floor.position = Vector3(0, -0.5, 0)
	add_child(_floor)
	_player = SCENE.instantiate() as PlayerController
	_player.events = _bus
	_player.carrier_moves_need_ball = false
	add_child(_player)
	_ball = Ball.new()
	_ball.events = _bus
	add_child(_ball)
	_player.ball = _ball
	# The test steps the player by hand; live physics ticks must not consume
	# edge-triggered input or advance cooldowns behind it (#162).
	_player.set_physics_process(false)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	await get_tree().physics_frame


func after_test() -> void:
	for action in ACTIONS:
		Input.action_release(action)
	for n in [_player, _ball, _floor]:
		if is_instance_valid(n):
			remove_child(n)
			n.free()
	_bus.free()


func _step(seconds: float) -> void:
	for i in roundi(seconds / _dt):
		_player.physics_step(_dt)


func _run_up(turbo := false) -> void:
	Input.action_press("move_up")
	if turbo:
		Input.action_press("turbo")
	_step(1.5)


func _tap(action: String) -> void:
	Input.action_press(action)
	_player.physics_step(_dt)
	Input.action_release(action)


func test_actions_are_bound() -> void:
	for action in ACTIONS:
		assert_bool(InputMap.has_action(action)).override_failure_message("missing " + action).is_true()


func test_stiff_arm_starts_and_costs_a_little_speed() -> void:
	_run_up()
	var before := _player.get_speed()
	var fired := [0]
	_player.stiff_armed.connect(func() -> void: fired[0] += 1)
	_tap("stiff_arm")
	assert_int(fired[0]).is_equal(1)
	assert_int(_player.carrier_moves.state).is_equal(CarrierMoves.State.STIFF_ARM)
	assert_float(_player.get_speed()).is_less(before)


func test_stiff_arm_with_turbo_held_is_a_truck() -> void:
	_run_up(true)
	var fired := [0]
	_player.trucked.connect(func() -> void: fired[0] += 1)
	Input.action_press("stiff_arm")
	_player.physics_step(_dt)
	assert_int(fired[0]).is_equal(1)
	assert_int(_player.carrier_moves.state).is_equal(CarrierMoves.State.TRUCK)


func test_stiff_arm_cooldown_refuses_a_second_press() -> void:
	_run_up()
	var refused: Array = []
	_player.carrier_move_refused.connect(func(r: int) -> void: refused.append(r))
	_tap("stiff_arm")
	_step(_player.carrier_tuning.stiff_arm_duration_s + 0.05)
	_tap("stiff_arm")
	assert_array(refused).is_equal([CarrierMoves.Check.COOLDOWN])


func test_stiff_arm_needs_the_ball() -> void:
	_player.carrier_moves_need_ball = true
	_run_up()
	var refused: Array = []
	_player.carrier_move_refused.connect(func(r: int) -> void: refused.append(r))
	_tap("stiff_arm")
	assert_array(refused).is_equal([PlayerController.NOT_CARRYING])


func test_jump_on_the_turf_is_a_standing_jump_with_the_tuned_height() -> void:
	_step(1.0)
	assert_bool(_player.is_on_floor()).is_true()
	var jumped := [0]
	_player.jumped.connect(func() -> void: jumped[0] += 1)
	_tap("jump")
	assert_int(jumped[0]).is_equal(1)
	assert_bool(_player.is_airborne()).is_true()
	# Velocity, not position: move_and_slide uses the engine's own delta.
	# This body carries the ball, so its jump is a hurdle with the hurdle's extra height (#517).
	var extra := _player.wall_tuning.hurdle_extra_height_m if _player.is_carrier() else 0.0
	var expected := sqrt(2.0 * _player.tuning.gravity_mps2 * (_player.wall_tuning.standing_jump_height_m + extra))
	assert_float(_player.velocity.y).is_equal_approx(expected, 0.05)
	_step(1.0)
	assert_bool(_player.is_airborne()).is_false()


func test_jump_by_the_ball_carrier_is_a_hurdle() -> void:
	_step(0.2)
	var hurdled := [0]
	_player.hurdled.connect(func() -> void: hurdled[0] += 1)
	_tap("jump")
	assert_int(hurdled[0]).is_equal(1)
	assert_int(_player.carrier_moves.state).is_equal(CarrierMoves.State.HURDLE)
	# The hurdle window runs out while the body is still in the air.
	_step(_player.carrier_tuning.hurdle_duration_s + 0.05)
	assert_int(_player.carrier_moves.state).is_equal(CarrierMoves.State.NONE)


func test_an_ai_jump_without_the_ball_is_only_a_jump() -> void:
	_player.carrier_moves_need_ball = true
	_player.human_controlled = false
	_step(0.2)
	var hurdled := [0]
	_player.hurdled.connect(func() -> void: hurdled[0] += 1)
	_player.jump_command = true
	_player.physics_step(_dt)
	assert_bool(_player.is_airborne()).is_true()
	assert_int(hurdled[0]).is_equal(0)


func test_a_human_defender_does_not_jump_on_the_switch_defender_key() -> void:
	# Jump and switch_defender share Space / A: on defense it only switches.
	_player.carrier_moves_need_ball = true
	_step(0.2)
	var jumped := [0]
	_player.jumped.connect(func() -> void: jumped[0] += 1)
	_tap("jump")
	assert_int(jumped[0]).is_equal(0)
	assert_bool(_player.is_airborne()).is_false()


func test_a_body_handed_the_stick_with_jump_held_does_not_jump_until_a_fresh_press() -> void:
	# Issue #438: the Space press that switches players must not also jump the new body.
	_player.human_controlled = false
	_step(0.2)
	var jumped := [0]
	_player.jumped.connect(func() -> void: jumped[0] += 1)
	Input.action_press("jump")
	_player.human_controlled = true
	_step(0.2)
	assert_int(jumped[0]).is_equal(0)
	assert_bool(_player.is_airborne()).is_false()
	Input.action_release("jump")
	_step(0.1)
	_tap("jump")
	assert_int(jumped[0]).is_equal(1)


func test_cannot_jump_in_the_air() -> void:
	_step(0.2)
	_tap("jump")
	var jumped := [0]
	_player.jumped.connect(func() -> void: jumped[0] += 1)
	_step(0.1)
	_tap("jump")
	assert_int(jumped[0]).is_equal(0)


## Makes the human able to throw: pass buttons then own Jump (A / 1) and Y / 4.
func _human_can_throw() -> void:
	_ball.human_team = 0
	_ball.team = 0
	_ball.line_of_scrimmage_z = 0.0
	_ball.attack_dir = 1
	_ball.forward_passes_disabled = false
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	_ball.give_to(_player)
	assert_bool(_ball.accepts_pass_input()).override_failure_message("setup: human should be able to throw").is_true()


func test_pass_buttons_win_over_jump_and_stiff_arm_while_the_human_can_throw() -> void:
	_step(0.2)
	_player.global_position = Vector3(0, 0, -30.0)
	_human_can_throw()
	_run_up()
	assert_bool(_ball.accepts_pass_input()).override_failure_message("still behind the line").is_true()
	var refused: Array = []
	_player.carrier_move_refused.connect(func(r: int) -> void: refused.append(r))
	_tap("stiff_arm")
	assert_int(_player.carrier_moves.state).is_equal(CarrierMoves.State.NONE)
	_tap("jump")
	assert_bool(_player.is_airborne()).is_false()
	assert_array(refused).is_empty()


func test_after_the_ball_crosses_the_line_the_moves_work_for_a_human() -> void:
	_step(0.2)
	_human_can_throw()
	_player.global_position = Vector3(0, 0, 3.0)
	_ball.line_of_scrimmage_z = 0.0
	assert_bool(_ball.accepts_pass_input()).is_false()
	_run_up()
	_tap("stiff_arm")
	assert_int(_player.carrier_moves.state).is_equal(CarrierMoves.State.STIFF_ARM)


func test_ai_stiff_arm_command_starts_a_move_and_jump_command_a_hurdle() -> void:
	_player.human_controlled = false
	_player.move_command = Vector3(0, 0, 1)
	_step(1.5)
	_player.stiff_arm_command = true
	_player.physics_step(_dt)
	assert_int(_player.carrier_moves.state).is_equal(CarrierMoves.State.STIFF_ARM)
	_player.stiff_arm_command = false
	_step(_player.carrier_tuning.stiff_arm_cooldown_s + 0.1)
	_player.jump_command = true
	_player.physics_step(_dt)
	assert_int(_player.carrier_moves.state).is_equal(CarrierMoves.State.HURDLE)
