# Tests for the wall throw (#172) on scripts/ball/ball.gd: the forward pass a
# QB throws while hanging in the air off a wall jump, with its data-driven
# landing scatter and style bonus. The airborne gating itself is tested on the
# player capsule in tests/scenes/match/player_wall_throw_test.gd.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0

## Seed for the ball's rng, so the scatter draws repeat.
const SEED := 20261208

var _bus: Node
var _ball: Ball
var _qb: BallCatcher
var _wr: BallCatcher
var _walls: Array = []
var _throws: Array = []
var _caught: Array = []


func before_test() -> void:
	_walls.clear()
	_throws.clear()
	_caught.clear()
	_bus = EventsScript.new()
	_ball = (load("res://scenes/match/ball.tscn") as PackedScene).instantiate()
	InstantThrows.apply(_ball)
	_ball.events = _bus
	_ball.team = 0
	_ball.human_team = 0
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	_ball.wall_thrown.connect(func(r: BallCatcher, bonus: float) -> void: _walls.append([r, bonus]))
	_ball.thrown.connect(func(r: BallCatcher, _lob: bool) -> void: _throws.append(r))
	_ball.caught.connect(func(c: BallCatcher) -> void: _caught.append(c))
	_qb = _body(0, Vector3(0, 0, -5))
	_wr = _body(0, Vector3(0, 0, 15))
	_ball.receivers_by_slot = [_wr]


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


func _live(holder: Node3D = null) -> void:
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_ball.give_to(holder if holder != null else _qb)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)


func _fly() -> void:
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT:
			return
		_ball.advance(STEP)


## A perfect wall throw: zero scatter, a guaranteed catch.
func _perfect_tuning() -> void:
	_ball.pass_tuning = _ball.pass_tuning.duplicate()
	_ball.pass_tuning.wall_throw_scatter_m = 0.0
	_ball.pass_tuning.wall_throw_style_bonus = 12.5
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.catch_base = 1.0


func test_a_wall_throw_flies_and_emits_the_signal() -> void:
	_perfect_tuning()
	_live()
	assert_bool(_ball.throw_wall_to_slot(0)).is_true()
	assert_int(_ball.state).is_equal(Ball.State.IN_FLIGHT)
	assert_array(_walls).has_size(1)
	assert_array(_throws).has_size(1)
	assert_object(_throws[0]).is_same(_wr)
	assert_object(_walls[0][0]).is_same(_wr)
	assert_float(_walls[0][1]).is_equal_approx(12.5, 0.0001)
	_fly()
	assert_array(_caught).has_size(1)
	assert_object(_ball.holder).is_same(_wr)
	# The wall throw is the play's forward pass.
	assert_bool(_ball.can_throw()).is_false()


func test_a_normal_throw_does_not_emit_the_wall_signal() -> void:
	_perfect_tuning()
	_live()
	assert_bool(_ball.throw_to_slot(0, true)).is_true()
	assert_array(_throws).has_size(1)
	assert_array(_walls).is_empty()


func test_no_wall_throw_past_the_line_of_scrimmage() -> void:
	_perfect_tuning()
	_live()
	_qb.global_position = Vector3(0, 0, 3.0)
	assert_bool(_ball.throw_wall_to_slot(0)).is_false()
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_array(_walls).is_empty()


func test_no_wall_throw_outside_live_play_or_once_the_pass_is_used() -> void:
	_perfect_tuning()
	_ball.give_to(_qb)
	assert_bool(_ball.throw_wall_to_slot(0)).is_false()
	_live()
	assert_bool(_ball.throw_wall_to_slot(0)).is_true()
	_fly()
	assert_array(_caught).has_size(1)
	assert_bool(_ball.throw_wall_to_slot(0)).is_false()
	assert_array(_walls).has_size(1)


func test_no_wall_throw_to_the_other_team_or_an_empty_slot() -> void:
	_perfect_tuning()
	_live()
	assert_bool(_ball.throw_wall_to_slot(3)).is_false()
	var d := _body(1, Vector3(0, 0, 15))
	_ball.receivers_by_slot = [d]
	assert_bool(_ball.throw_wall_to_slot(0)).is_false()
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_array(_walls).is_empty()
	d.get_parent().remove_child(d)
	d.free()


func test_the_scatter_strays_from_the_receiver_and_repeats() -> void:
	# A seeded rng makes the offset exact: the first two draws give the radius,
	# then the angle (Ball._wall_throw_scatter).
	_ball.pass_tuning = _ball.pass_tuning.duplicate()
	_ball.pass_tuning.wall_throw_scatter_m = 2.0
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.catch_base = 0.0
	_ball.tuning.catch_radius_m = 0.01  # nobody catches: read the landing spot
	_ball.rng.seed = SEED
	var r := RandomNumberGenerator.new()
	r.seed = SEED
	var radius := 2.0 * sqrt(r.randf())
	var angle := r.randf() * TAU
	var expected := _wr.global_position + Vector3.UP * _ball.tuning.catch_height_m \
		+ Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
	_live()
	assert_bool(_ball.throw_wall_to_slot(0)).is_true()
	_fly()
	assert_array(_caught).is_empty()
	assert_vector(_ball.global_position).is_equal_approx(expected, Vector3(0.05, 0.05, 0.05))
	assert_float(Vector2(expected.x - _wr.global_position.x, expected.z - _wr.global_position.z).length()) \
		.is_greater(0.1)


func test_the_same_seed_throws_to_the_same_spot() -> void:
	_ball.pass_tuning = _ball.pass_tuning.duplicate()
	_ball.pass_tuning.wall_throw_scatter_m = 2.0
	var landings: Array[Vector3] = []
	for i in 2:
		_ball.tuning = _ball.tuning.duplicate()
		_ball.tuning.catch_base = 0.0
		_ball.tuning.catch_radius_m = 0.01
		_ball.rng.seed = SEED
		_live()
		assert_bool(_ball.throw_wall_to_slot(0)).is_true()
		_fly()
		landings.append(_ball.global_position)
		# Back to PRE_SNAP resets the forward pass for the second throw.
		_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.WHISTLE, false)
	assert_vector(landings[0]).is_equal_approx(landings[1], Vector3(0.001, 0.001, 0.001))


func test_zero_scatter_is_a_perfect_throw() -> void:
	_ball.pass_tuning = _ball.pass_tuning.duplicate()
	_ball.pass_tuning.wall_throw_scatter_m = 0.0
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.catch_base = 0.0
	_ball.tuning.catch_radius_m = 0.01
	_ball.rng.seed = SEED
	_live()
	assert_bool(_ball.throw_wall_to_slot(0)).is_true()
	_fly()
	assert_vector(_ball.global_position).is_equal_approx(
		_wr.global_position + Vector3.UP * _ball.tuning.catch_height_m, Vector3(0.05, 0.05, 0.05))


## A holder that says it hangs from a wall jump (the duck-typed question the
## ball asks; the real answer is PlayerController.is_wall_jump_airborne).
class AirborneBody extends Node3D:
	func is_wall_jump_airborne() -> bool:
		return true


func _airborne_body(pos: Vector3) -> AirborneBody:
	var body := AirborneBody.new()
	var catcher := BallCatcher.new()
	catcher.team = 0
	body.add_child(catcher)
	add_child(body)
	body.global_position = pos
	return body


func test_a_pass_press_in_the_air_throws_at_once() -> void:
	_perfect_tuning()
	var body := _airborne_body(Vector3(0, 2, -5))
	assert_bool(_ball.holder_wall_airborne()).is_false()
	_ball.give_to(body)
	assert_bool(_ball.holder_wall_airborne()).is_true()
	_live(body)
	_action(&"pass_1", true)
	assert_int(_ball.state).is_equal(Ball.State.IN_FLIGHT)
	assert_array(_walls).has_size(1)
	# The release afterwards throws nothing more.
	_action(&"pass_1", false)
	assert_array(_walls).has_size(1)
	body.get_parent().remove_child(body)
	body.free()


func test_a_ground_press_still_waits_for_the_release() -> void:
	_perfect_tuning()
	_live()
	assert_bool(_ball.holder_wall_airborne()).is_false()
	_action(&"pass_1", true)
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_array(_walls).is_empty()
	_action(&"pass_1", false)
	assert_int(_ball.state).is_equal(Ball.State.IN_FLIGHT)
	assert_array(_throws).has_size(1)
	assert_array(_walls).is_empty()


func test_a_pump_fake_still_beats_the_wall_throw() -> void:
	_perfect_tuning()
	var body := _airborne_body(Vector3(0, 2, -5))
	_ball.give_to(body)
	_live(body)
	_action(&"pump_fake", true)
	_action(&"pass_1", true)
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_bool(_ball.is_pump_faking()).is_true()
	assert_array(_walls).is_empty()
	_action(&"pump_fake", false)
	_action(&"pass_1", false)
	body.get_parent().remove_child(body)
	body.free()


func test_pass_tuning_validates_the_wall_values() -> void:
	var t := _ball.pass_tuning.duplicate() as PassTuning
	assert_array(t.validate()).is_empty()
	t.wall_throw_scatter_m = -0.1
	assert_array(t.validate()).contains("wall_throw_scatter_m cannot be negative")
	t.wall_throw_scatter_m = 0.0
	t.wall_throw_style_bonus = -1.0
	assert_array(t.validate()).contains("wall_throw_style_bonus cannot be negative")


func _action(action: StringName, pressed: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = pressed
	_ball._unhandled_input(e)
