# Tests for the ball shadow, flight trail and the landing ring on laterals (#289).
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0

var _bus: Node
var _ball: Ball
var _fx: BallFlightFx
var _ring: PassLandingRing
var _nodes: Array[Node] = []


func before_test() -> void:
	_bus = EventsScript.new()
	_ball = (load("res://scenes/match/ball.tscn") as PackedScene).instantiate()
	InstantThrows.apply(_ball)
	_ball.events = _bus
	_ball.rng.seed = 1
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.catch_base = 1.0
	_ball.team = 0
	_ball.human_team = 0
	_ball.attack_dir = 1
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	_fx = BallFlightFx.new()
	add_child(_fx)
	_fx.set_process(false)
	_fx.bind_ball(_ball)
	_ring = PassLandingRing.new()
	add_child(_ring)
	_ring.set_process(false)
	_ring.bind_ball(_ball)


func after_test() -> void:
	for n in _nodes + [_ball, _fx, _ring]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	_bus.free()


func _catcher(pos: Vector3) -> BallCatcher:
	var c := BallCatcher.new()
	c.team = 0
	add_child(c)
	c.global_position = pos
	_nodes.append(c)
	return c


func _start_live(qb: BallCatcher) -> void:
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_ball.give_to(qb)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)


func _throw() -> void:
	var qb := _catcher(Vector3(0, 0, -5))
	_ball.receivers_by_slot = [_catcher(Vector3(0, 0, 12))]
	_start_live(qb)
	assert_bool(_ball.throw_to_slot(0, false)).is_true()


func _lateral() -> void:
	var qb := _catcher(Vector3(0, 0, 5))
	_catcher(Vector3(2, 0, 3))
	_start_live(qb)
	assert_bool(_ball.lateral()).is_true()


func test_tuning_is_valid() -> void:
	var t := load("res://data/match/ball_flight_fx_tuning.tres") as BallFlightFxTuning
	assert_object(t).is_not_null()
	assert_array(Array(t.validate())).is_empty()


func test_hidden_while_held() -> void:
	_fx.refresh(STEP)
	assert_bool((_fx.get_node("Shadow") as Node3D).visible).is_false()


func test_ring_shows_on_landing_spot_during_lateral_and_hides_after() -> void:
	_lateral()
	_ball.advance(STEP * 3)
	_ring.refresh()
	var spot := _ball.position_in(_ball.flight_time_left())
	assert_bool(_ring.visible).is_true()
	assert_float(_ring.global_position.x).is_equal_approx(spot.x, 0.001)
	assert_float(_ring.global_position.z).is_equal_approx(spot.z, 0.001)
	for i in 600:
		if not _ball.is_in_flight():
			break
		_ball.advance(STEP)
	_ring.refresh()
	assert_bool(_ring.visible).is_false()


func test_shadow_tracks_ball_xz_in_pass_and_hides_on_settle() -> void:
	_throw()
	var shadow := _fx.get_node("Shadow") as Node3D
	for i in 20:
		_ball.advance(STEP)
		_fx.refresh(STEP)
		assert_bool(shadow.visible).is_true()
		assert_float(shadow.global_position.x).is_equal_approx(_ball.global_position.x, 0.001)
		assert_float(shadow.global_position.z).is_equal_approx(_ball.global_position.z, 0.001)
		assert_float(shadow.global_position.y).is_equal_approx(_fx.tuning.shadow_y_m, 0.0001)
	for i in 600:
		if _ball.is_in_flight():
			_ball.advance(STEP)
	_fx.refresh(STEP)
	assert_bool(shadow.visible).is_false()


func test_shadow_shows_for_lateral() -> void:
	_lateral()
	_ball.advance(STEP * 3)
	_fx.refresh(STEP)
	assert_bool((_fx.get_node("Shadow") as Node3D).visible).is_true()


func test_trail_builds_in_flight_is_capped_and_clears() -> void:
	_throw()
	for i in 30:
		_ball.advance(STEP)
		_fx.refresh(STEP)
	assert_int(_fx.trail_point_count()).is_greater(2)
	assert_int(_fx.trail_point_count()).is_less_equal(_fx.tuning.trail_max_points)
	assert_bool((_fx.get_node("Trail") as Node3D).visible).is_true()
	for i in 600:
		if _ball.is_in_flight():
			_ball.advance(STEP)
	_fx.refresh(STEP)
	assert_int(_fx.trail_point_count()).is_equal(0)
	assert_bool((_fx.get_node("Trail") as Node3D).visible).is_false()


func test_trail_is_tinted_by_what_is_flying() -> void:
	_throw()
	_ball.advance(STEP)
	_fx.refresh(STEP)
	assert_object(_fx.trail_tint()).is_equal(_fx.tuning.trail_bullet_color)
	for i in 600:
		if _ball.is_in_flight():
			_ball.advance(STEP)
	_lateral()
	_ball.advance(STEP)
	_fx.refresh(STEP)
	assert_object(_fx.trail_tint()).is_equal(_fx.tuning.trail_pitch_color)
