# Tests for the explicit physics step and interpolation setup (issue #548).
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const ARENA := preload("res://data/arenas/capsule_7v7.tres")

var _bus: Node
var _ball: Ball
var _qb: BallCatcher


func before_test() -> void:
	_bus = EventsScript.new()
	_ball = (load("res://scenes/match/ball.tscn") as PackedScene).instantiate()
	InstantThrows.apply(_ball)
	_ball.events = _bus
	_ball.team = 0
	_ball.human_team = 0
	_ball.arena = ARENA
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	_qb = BallCatcher.new()
	_qb.team = 0
	add_child(_qb)
	_qb.global_position = Vector3(8.0, 0, -5)


func after_test() -> void:
	for n in [_ball, _qb]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_bus.free()


func _live() -> void:
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_ball.give_to(_qb)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)


# Throws the ball away and flies it at a fixed step; returns where it came down.
func _land_with_step(step: float) -> Vector3:
	_qb.global_position = Vector3(8.0, 0, -5)
	_live()
	assert_bool(_ball.throw_away()).is_true()
	var t := 0.0
	while _ball.state == Ball.State.IN_FLIGHT and t < 20.0:
		_ball.advance(step)
		t += step
	return _ball.global_position


func test_the_tick_rate_and_interpolation_are_pinned_in_project_settings() -> void:
	assert_int(int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second"))).is_equal(60)
	assert_int(int(ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame"))).is_equal(8)
	assert_bool(bool(ProjectSettings.get_setting("physics/common/physics_interpolation"))).is_true()


func test_a_ball_arc_lands_in_the_same_place_at_any_frame_rate() -> void:
	var reference := _land_with_step(1.0 / 60.0)
	for hz: float in [30.0, 45.0, 120.0, 144.0, 240.0]:
		_ball.state = Ball.State.DEAD
		var at := _land_with_step(1.0 / hz)
		assert_float(at.distance_to(reference)).is_less(0.05)


func test_a_flight_takes_the_same_game_time_at_any_frame_rate() -> void:
	var times: Array[float] = []
	for hz: float in [30.0, 60.0, 144.0]:
		_ball.state = Ball.State.DEAD
		_qb.global_position = Vector3(8.0, 0, -5)
		_live()
		_ball.throw_away()
		var step := 1.0 / hz
		var t := 0.0
		while _ball.state == Ball.State.IN_FLIGHT and t < 20.0:
			_ball.advance(step)
			t += step
		times.append(t)
	# A frame of rounding at the slowest rate is the most the end can differ by.
	assert_float(times[0]).is_equal_approx(times[1], 1.0 / 30.0 + 0.001)
	assert_float(times[2]).is_equal_approx(times[1], 1.0 / 30.0 + 0.001)
