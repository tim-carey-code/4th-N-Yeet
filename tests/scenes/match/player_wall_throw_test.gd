# Tests for the wall throw's airborne state (#172) on the real capsule player:
# is_wall_jump_airborne() is true only from a wall jump, until landing, and the
# ball throws on a pass press while it is. Field setup mirrors
# player_wall_moves_test.gd.
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const BALL_SCENE := preload("res://scenes/match/ball.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const CAPSULE_7V7 := "res://data/arenas/capsule_7v7.tres"

var _bus: Node
var _field: Field
var _player: PlayerController
var _ball: Ball
var _dt: float
var _half_width: float
var _half_length: float


func before_test() -> void:
	_dt = 1.0 / float(Engine.physics_ticks_per_second)
	_bus = EventsScript.new()


func after_test() -> void:
	for node: Variant in [_player, _ball, _field]:
		if is_instance_valid(node):
			if (node as Node).is_inside_tree():
				(node as Node).get_parent().remove_child(node)
			(node as Node).free()
	_player = null
	_ball = null
	_field = null
	_bus.free()


## Builds the 7v7 field (left sideline concrete) and a player standing at
## (x_from_left_wall, z), already running at full speed in direction.
func _setup(x_from_left_wall: float, z: float, direction: Vector3) -> void:
	var arena := (load(CAPSULE_7V7) as ArenaData).duplicate() as ArenaData
	var surfaces := PackedInt32Array(arena.wall_surfaces)
	surfaces[ArenaData.Wall.LEFT_SIDE] = ArenaData.WallSurface.CONCRETE
	arena.wall_surfaces = surfaces
	_field = Field.new()
	_field.arena = arena
	add_child(_field)
	_half_width = arena.total_width_m() / 2.0
	_half_length = arena.total_length_m() / 2.0
	_player = PLAYER_SCENE.instantiate() as PlayerController
	_player.events = _bus
	_player.human_controlled = false
	add_child(_player)
	_player.set_physics_process(false)
	_player.global_position = Vector3(_half_width - x_from_left_wall, 0.0, z)
	await await_idle_frame()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_player.move_command = direction.normalized()
	_player.movement.velocity = direction.normalized() * _player.tuning.top_speed_mps
	_player.velocity = _player.movement.velocity
	# One step on the turf so is_on_floor() is known.
	_player.physics_step(_dt)


func _toward_left(angle_deg: float) -> Vector3:
	var a := deg_to_rad(angle_deg)
	return Vector3(sin(a), 0, cos(a))


func _step(seconds: float) -> void:
	for i in roundi(seconds / _dt):
		_player.physics_step(_dt)


func _press_jump() -> void:
	_player.jump_command = true
	_player.physics_step(_dt)


func _release_jump() -> void:
	_player.jump_command = false
	_player.physics_step(_dt)


func test_a_wall_jump_is_wall_throw_airborne_until_landing() -> void:
	await _setup(0.8, 0.0, _toward_left(20.0))
	assert_bool(_player.is_wall_jump_airborne()).is_false()
	_press_jump()
	_release_jump()
	_step(0.1)
	_press_jump()
	assert_bool(_player.is_airborne()).is_true()
	assert_bool(_player.is_wall_jump_airborne()).is_true()
	_step(0.2)
	# Still hanging in the air.
	assert_bool(_player.is_wall_jump_airborne()).is_true()
	for i in roundi(3.0 / _dt):
		_player.physics_step(_dt)
		if not _player.is_airborne():
			break
	assert_bool(_player.is_airborne()).is_false()
	assert_bool(_player.is_wall_jump_airborne()).is_false()


func test_a_standing_jump_is_not_wall_throw_airborne() -> void:
	await _setup(10.0, 0.0, _toward_left(20.0))
	# A human only jumps as the carrier (no ball in this scene).
	_player.carrier_moves_need_ball = false
	_press_jump()
	assert_bool(_player.is_airborne()).is_true()
	assert_bool(_player.is_wall_jump_airborne()).is_false()


func test_a_wall_run_that_loses_its_wall_is_not_wall_throw_airborne() -> void:
	await _setup(0.8, 0.0, _toward_left(20.0))
	# Run into the corner zone so the run ends by losing its wall.
	var corner: float = (load(CAPSULE_7V7) as ArenaData).corner_no_wall_moves_m
	_player.global_position.z = _half_length - corner - 1.0
	_press_jump()
	assert_bool(_player.is_wall_running()).is_true()
	for i in roundi(_player.wall_tuning.wall_run_duration_s / _dt):
		_player.physics_step(_dt)
		if not _player.is_wall_running():
			break
	assert_bool(_player.is_airborne()).is_true()
	assert_bool(_player.is_wall_jump_airborne()).is_false()


func test_the_ball_throws_the_wall_throw_off_a_real_wall_jump() -> void:
	# Start well behind the line: the run's +Z part must not cross it.
	await _setup(0.8, -8.0, _toward_left(20.0))
	_ball = BALL_SCENE.instantiate() as Ball
	InstantThrows.apply(_ball)
	_ball.events = _bus
	_ball.team = 0
	_ball.human_team = 0
	_ball.set_physics_process(false)
	_ball.set_process(false)
	var catcher := BallCatcher.new()
	catcher.team = 0
	catcher.global_position = Vector3(0.0, 0.0, 15.0)
	add_child(catcher)
	_ball.receivers_by_slot = [catcher]
	add_child(_ball)
	var walls: Array = []
	_ball.wall_thrown.connect(func(r: BallCatcher, bonus: float) -> void: walls.append([r, bonus]))
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_ball.give_to(_player)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	assert_bool(_ball.holder_wall_airborne()).is_false()
	# Wall run, then the wall jump: the ball now sees the wall-jump hang.
	_press_jump()
	_release_jump()
	_step(0.1)
	_press_jump()
	assert_bool(_player.is_wall_jump_airborne()).is_true()
	assert_bool(_ball.holder_wall_airborne()).is_true()
	var press := InputEventAction.new()
	press.action = &"pass_1"
	press.pressed = true
	_ball._unhandled_input(press)
	assert_int(_ball.state).is_equal(Ball.State.IN_FLIGHT)
	assert_array(walls).has_size(1)
	assert_object(walls[0][0]).is_same(catcher)
	# Off the line of scrimmage the press does not throw.
	_step(2.0)
	assert_bool(_player.is_wall_jump_airborne()).is_false()
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.WHISTLE, false)
	_ball.give_to(_player)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	_player.global_position.z = 3.0
	_ball._unhandled_input(press)
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_array(walls).has_size(1)
	catcher.get_parent().remove_child(catcher)
	catcher.free()
