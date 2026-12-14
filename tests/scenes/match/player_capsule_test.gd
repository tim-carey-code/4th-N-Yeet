# Tests for scenes/match/player_capsule.tscn and scripts/player/player_controller.gd
# (issue #17): the human capsule driven by the gameplay input actions.
extends GdUnitTestSuite

const SCENE := preload("res://scenes/match/player_capsule.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")

var _bus: Node
var _player: PlayerController
var _dt: float


func before_test() -> void:
	_dt = 1.0 / float(Engine.physics_ticks_per_second)
	_bus = EventsScript.new()
	_player = SCENE.instantiate() as PlayerController
	_player.events = _bus
	# These tests measure the base movement, not the role speed cap.
	_player.mode_tuning = null
	add_child(_player)


func after_test() -> void:
	for action in ["move_up", "move_down", "move_left", "move_right", "turbo"]:
		Input.action_release(action)
	if is_instance_valid(_player):
		remove_child(_player)
		_player.free()
	_bus.free()


func _step(seconds: float) -> void:
	for i in roundi(seconds / _dt):
		_player.physics_step(_dt)


func test_input_actions_exist() -> void:
	for action in ["move_up", "move_down", "move_left", "move_right", "turbo"]:
		assert_bool(InputMap.has_action(action)).override_failure_message("missing " + action).is_true()


func test_scene_uses_tuning_data() -> void:
	assert_str(_player.tuning.resource_path).is_equal("res://data/players/movement_tuning.tres")


func test_move_up_runs_downfield_to_top_speed() -> void:
	Input.action_press("move_up")
	_step(_player.tuning.time_to_top_speed_s)
	assert_float(_player.get_speed()).is_equal_approx(_player.tuning.top_speed_mps, 0.05)
	assert_float(_player.global_position.z).is_greater(1.0)
	assert_float(absf(_player.global_position.x)).is_less(0.01)


func test_move_right_runs_toward_right_sideline() -> void:
	Input.action_press("move_right")
	_step(0.5)
	assert_float(_player.global_position.x).is_less(-0.1)


func test_turbo_action_boosts_and_drains() -> void:
	Input.action_press("move_up")
	Input.action_press("turbo")
	_step(2.0)
	assert_bool(_player.is_turbo_active()).is_true()
	assert_float(_player.get_speed()).is_equal_approx(_player.tuning.top_speed_mps * _player.tuning.turbo_multiplier, 0.05)
	assert_float(_player.get_turbo()).is_equal_approx(1.0 - 2.0 * _player.tuning.turbo_drain_per_s, 0.02)


func test_turbo_changed_signal_reports_bar() -> void:
	var seen: Array[float] = []
	_player.turbo_changed.connect(func(f: float) -> void: seen.append(f))
	Input.action_press("move_up")
	Input.action_press("turbo")
	_step(0.5)
	assert_bool(seen.is_empty()).is_false()
	assert_float(seen[-1]).is_equal(_player.get_turbo())


func test_turbo_refills_when_match_returns_to_play_call() -> void:
	Input.action_press("move_up")
	Input.action_press("turbo")
	_step(1.0)
	assert_float(_player.get_turbo()).is_less(1.0)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_float(_player.get_turbo()).is_less(1.0)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PLAY_CALL, MatchStateMachine.Phase.WHISTLE, false)
	assert_float(_player.get_turbo()).is_equal(1.0)


func test_faces_run_direction() -> void:
	Input.action_press("move_right")
	_step(0.5)
	# Facing -X: the body's forward (+Z) points along -X.
	assert_float(_player.global_basis.z.x).is_less(-0.99)


func test_ai_controlled_ignores_input_and_follows_command() -> void:
	_player.human_controlled = false
	Input.action_press("move_up")
	_player.move_command = Vector3(1, 0, 0)
	_player.turbo_command = true
	_step(2.0)
	assert_float(_player.global_position.x).is_greater(1.0)
	assert_float(absf(_player.global_position.z)).is_less(0.01)
	assert_bool(_player.is_turbo_active()).is_true()


func test_action_prefix_reads_other_slot_actions() -> void:
	_player.action_prefix = "p9_"
	Input.action_press("move_up")
	_step(0.5)
	assert_float(_player.get_speed()).is_equal(0.0)


func test_camera_relative_input() -> void:
	var cam := Camera3D.new()
	add_child(cam)
	# Camera looking along +X: "up" on the stick should run toward +X.
	cam.look_at_from_position(Vector3.ZERO, Vector3(1, 0, 0))
	_player.input_camera = cam
	assert_vector(_player.stick_to_world(Vector2(0, -1))).is_equal_approx(Vector3(1, 0, 0), Vector3(0.001, 0.001, 0.001))
	remove_child(cam)
	cam.free()


func _static_box(layer: int, size: Vector3, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1 << (layer - 1)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = pos
	return body


func test_stands_on_ground_and_stops_at_wall() -> void:
	var ground := _static_box(Field.LAYER_GROUND, Vector3(40, 1, 40), Vector3(0, -0.5, 0))
	var wall := _static_box(Field.LAYER_WALL_CONCRETE, Vector3(10, 4, 0.3), Vector3(0, 2, 3))
	await get_tree().physics_frame
	Input.action_press("move_up")
	_step(2.0)
	assert_float(absf(_player.global_position.y)).is_less(0.05)
	assert_float(_player.global_position.z).is_less(3.0)
	assert_float(_player.get_speed()).is_less(1.0)
	for body in [ground, wall]:
		remove_child(body)
		body.free()
