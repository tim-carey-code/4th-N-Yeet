# Tests for the defender's swat or pick (issue #120): the capsule player on the
# turf with a BallCatcher child, and a pass coming down near him.
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const BALL_SCENE := preload("res://scenes/match/ball.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const OFFENSE := 0
const DEFENSE := 1

var _bus: Node
var _floor: StaticBody3D
var _player: PlayerController
var _catcher: BallCatcher
var _ball: Ball
var _dt: float


func before_test() -> void:
	_dt = 1.0 / float(Engine.physics_ticks_per_second)
	_bus = EventsScript.new()
	_floor = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	shape.shape = box
	_floor.add_child(shape)
	_floor.collision_layer = 1
	_floor.position = Vector3(0, -0.5, 0)
	add_child(_floor)
	_player = PLAYER_SCENE.instantiate() as PlayerController
	_player.events = _bus
	_player.human_controlled = false
	_catcher = BallCatcher.new()
	_catcher.team = DEFENSE
	_player.add_child(_catcher)
	add_child(_player)
	_player.set_physics_process(false)
	_player.global_position = Vector3(0, 0.05, 0)
	_ball = BALL_SCENE.instantiate() as Ball
	_ball.events = _bus
	_ball.rng.seed = 1
	_ball.team = OFFENSE
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	_player.ball = _ball


func after_test() -> void:
	for node: Variant in [_player, _ball, _floor]:
		if is_instance_valid(node):
			(node as Node).get_parent().remove_child(node)
			(node as Node).free()
	_bus.free()


func _settle() -> void:
	await await_idle_frame()
	for i in 10:
		await get_tree().physics_frame
		_player.physics_step(_dt)
	assert_bool(_player.is_on_floor()).is_true()


## A flat pass at height_m that comes down dx metres from the player.
func _pass_arriving_at(dx: float, height_m: float, seconds := 0.6) -> void:
	var p := _player.global_position
	var from := Vector3(p.x + dx, height_m, p.z - 9.0)
	var to := Vector3(p.x + dx, height_m, p.z)
	_ball._start_flight(from, (to - from) / seconds, 0.0, seconds)
	_ball.state = Ball.State.IN_FLIGHT


func test_swat_needs_a_pass_in_the_air_from_the_other_team() -> void:
	await _settle()
	assert_bool(_player.try_swat()).is_false()
	_pass_arriving_at(1.0, 2.0)
	_ball.team = DEFENSE
	assert_bool(_player.try_swat()).is_false()
	_ball.team = OFFENSE
	assert_bool(_player.try_swat()).is_true()


func test_swat_uses_the_pitching_team_after_a_takeaway() -> void:
	await _settle()
	var carrier := auto_free(BallCatcher.new()) as BallCatcher
	var target := auto_free(BallCatcher.new()) as BallCatcher
	add_child(carrier)
	add_child(target)
	carrier.team = OFFENSE
	target.team = OFFENSE
	carrier.position = Vector3(-5, 0, 0)
	target.position = Vector3(1, 0, 0)
	_ball.team = DEFENSE
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	_ball.give_to(carrier)
	assert_bool(_ball.lateral()).is_true()
	assert_bool(_player.try_swat()).is_true()
	assert_bool(_catcher.is_leaping()).is_true()


func test_swat_only_reaches_a_pass_that_comes_down_close() -> void:
	await _settle()
	_pass_arriving_at(_player.defense_tuning.swat_range_m + 2.0, 2.0)
	assert_bool(_player.try_swat()).is_false()
	assert_bool(_player.is_airborne()).is_false()


func test_a_buffered_swat_fires_when_the_pass_starts() -> void:
	await _settle()
	_player.human_controlled = true
	_player.gameplay_input = GameplayInputBuffer.new()
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	_player.gameplay_input.remember(&"swat", _player.carrier_tuning.input_buffer_s)
	_player.physics_step(_dt)
	assert_bool(_player.is_airborne()).is_false()
	_player.gameplay_input.advance(_dt)
	_pass_arriving_at(1.0, 2.0)
	_player.physics_step(_dt)
	assert_bool(_player.is_airborne()).is_true()
	assert_str(String(_player.gameplay_input.action)).is_empty()


func test_swat_leaps_toward_the_ball_and_raises_the_reach_until_landing() -> void:
	await _settle()
	_pass_arriving_at(2.0, 2.0)
	var swats := [0]
	_player.swatted.connect(func() -> void: swats[0] += 1)
	_player.swat_command = true
	_player.physics_step(_dt)
	assert_int(swats[0]).is_equal(1)
	assert_bool(_player.is_airborne()).is_true()
	assert_bool(_catcher.is_leaping()).is_true()
	assert_float(_catcher.hands_top_y()).is_equal_approx(
			_catcher.reach_m + _player.defense_tuning.swat_reach_bonus_m, 0.05)
	assert_float(_player.velocity.x).is_greater(0.0)
	for i in 120:
		_player.physics_step(_dt)
	assert_bool(_player.is_airborne()).is_false()
	assert_bool(_catcher.is_leaping()).is_false()


func test_a_held_button_swats_once() -> void:
	await _settle()
	_pass_arriving_at(1.0, 2.0)
	var swats := [0]
	_player.swatted.connect(func() -> void: swats[0] += 1)
	_player.swat_command = true
	for i in 120:
		_player.physics_step(_dt)
	assert_int(swats[0]).is_equal(1)


func test_the_carrier_does_not_swat() -> void:
	await _settle()
	_ball.give_to(_player)
	assert_bool(_player.try_swat()).is_false()


func test_the_catch_resolver_decides_what_a_swat_does() -> void:
	# A pass above standing reach: a swatting defender can play it, a standing one cannot.
	await _settle()
	var above := _catcher.reach_m + _player.defense_tuning.swat_reach_bonus_m * 0.5
	var tuning := _ball.tuning
	var p := _player.global_position + Vector3(0, above, 0)
	var standing := CatchResolver.nearest_eligible(p, [_catcher], tuning, OFFENSE, false)
	assert_object(standing).is_null()
	_pass_arriving_at(0.5, above)
	_player.swat_command = true
	_player.physics_step(_dt)
	var swatting := CatchResolver.nearest_eligible(
			Vector3(_player.global_position.x, above + 0.0, _player.global_position.z),
			[_catcher], tuning, OFFENSE, false)
	assert_object(swatting).is_same(_catcher)


func test_the_shipped_defense_tuning_is_valid() -> void:
	assert_array(_player.defense_tuning.validate()).is_empty()
