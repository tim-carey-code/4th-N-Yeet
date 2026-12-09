# Tests for the QB's throw-away on scripts/ball/ball.gd (issue #112).
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const ARENA := preload("res://data/arenas/capsule_7v7.tres")
const STEP := 1.0 / 60.0

var _bus: Node
var _ball: Ball
var _qb: BallCatcher
var _log: Array = []
var _whistles := 0


func before_test() -> void:
	_log.clear()
	_whistles = 0
	_bus = EventsScript.new()
	_bus.match_play_ended.connect(func() -> void: _whistles += 1)
	_ball = (load("res://scenes/match/ball.tscn") as PackedScene).instantiate()
	InstantThrows.apply(_ball)
	_ball.events = _bus
	_ball.team = 0
	_ball.human_team = 0
	_ball.arena = ARENA
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	_ball.thrown_away.connect(func(at: Vector3) -> void: _log.append(["away", at]))
	_ball.incomplete.connect(func() -> void: _log.append(["incomplete"]))
	_ball.intercepted.connect(func(_c: BallCatcher) -> void: _log.append(["intercepted"]))
	_qb = _body(0, Vector3(0, 0, -5))


func after_test() -> void:
	for n in [_ball, _qb]:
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


func _fly() -> void:
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT:
			return
		_ball.advance(STEP)


func test_the_ball_flies_to_the_nearest_sideline_and_the_play_ends_incomplete() -> void:
	_qb.global_position = Vector3(8.0, 0, -5)
	_live()
	assert_bool(_ball.throw_away()).is_true()
	assert_int(_ball.state).is_equal(Ball.State.IN_FLIGHT)
	assert_int(_whistles).is_equal(0)
	_fly()
	assert_int(_ball.state).is_equal(Ball.State.DEAD)
	assert_int(_whistles).is_equal(1)
	var landing: Vector3 = _log[0][1]
	var wall_x := ARENA.total_width_m() / 2.0 - _ball.pass_tuning.throw_away_inset_m
	assert_float(landing.x).is_equal_approx(wall_x, 0.05)
	assert_float(landing.y).is_equal_approx(0.0, 0.05)
	# Dead as an incomplete pass: no turnover.
	assert_array(_log.map(func(e: Array) -> Variant: return e[0])).is_equal(["away", "incomplete"])


func test_the_other_sideline_when_the_qb_is_on_the_other_side() -> void:
	_qb.global_position = Vector3(-8.0, 0, -5)
	_live()
	_ball.throw_away()
	_fly()
	assert_float((_log[0][1] as Vector3).x).is_less(-8.0)


func test_a_defender_in_the_way_cannot_intercept_it() -> void:
	_qb.global_position = Vector3(8.0, 0, -5)
	var d := _body(1, Vector3(12.0, 0, -5))
	_live()
	_ball.throw_away()
	_fly()
	assert_array(_log.map(func(e: Array) -> Variant: return e[0])).not_contains(["intercepted"])
	d.get_parent().remove_child(d)
	d.free()


func test_it_uses_up_the_forward_pass() -> void:
	_live()
	_ball.throw_away()
	_fly()
	assert_bool(_ball.can_throw()).is_false()
	assert_bool(_ball.throw_away()).is_false()


func test_refused_outside_live_play_or_past_the_line_or_for_the_cpu() -> void:
	_ball.give_to(_qb)
	assert_bool(_ball.throw_away()).is_false()
	_live()
	_qb.global_position = Vector3(0, 0, 3.0)
	assert_bool(_ball.throw_away()).is_false()
	_qb.global_position = Vector3(0, 0, -5.0)
	assert_bool(_ball.accepts_throw_away_input()).is_false()
	_live()
	_ball.human_team = 1
	assert_bool(_ball.accepts_throw_away_input()).is_false()
	_ball.human_team = 0
	assert_bool(_ball.accepts_throw_away_input()).is_true()


func test_the_throw_away_button_throws_it_for_the_human_slot_only() -> void:
	_qb.global_position = Vector3(8.0, 0, -5)
	_live()
	var press := InputEventAction.new()
	press.action = &"throw_away"
	press.pressed = true
	_ball.input_player_slot = 1
	# Slot 1 reads p2_throw_away, so slot 0's action does nothing.
	_ball._unhandled_input(press)
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	_ball.input_player_slot = 0
	_ball._unhandled_input(press)
	assert_int(_ball.state).is_equal(Ball.State.IN_FLIGHT)


func test_with_no_arena_it_is_grounded_at_the_qbs_feet() -> void:
	_ball.arena = null
	_live()
	assert_bool(_ball.throw_away()).is_true()
	assert_int(_ball.state).is_equal(Ball.State.DEAD)
	assert_int(_whistles).is_equal(1)


func test_a_throw_away_cut_off_by_the_whistle_does_not_taint_the_next_play() -> void:
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.catch_base = 1.0
	_qb.global_position = Vector3(8.0, 0, -5)
	_live()
	_ball.throw_away()
	_ball.advance(STEP)
	# The play is whistled (max play time) while the ball is in the air.
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_int(_ball.state).is_equal(Ball.State.DEAD)
	_log.clear()
	var wr := _body(0, Vector3(0, 0, 12))
	_ball.receivers_by_slot = [wr]
	_qb.global_position = Vector3(0, 0, -5)
	_live()
	assert_bool(_ball.throw_to_slot(0, true)).is_true()
	var caught: Array = []
	_ball.caught.connect(func(c: BallCatcher) -> void: caught.append(c))
	_fly()
	assert_array(_log).is_empty()
	assert_array(caught).has_size(1)
	assert_object(_ball.holder).is_same(wr)
	wr.get_parent().remove_child(wr)
	wr.free()


func test_a_leaping_receiver_cannot_wall_catch_a_throw_away() -> void:
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.catch_base = 1.0
	_qb.global_position = Vector3(8.0, 0, -5)
	_live()
	_ball.throw_away()
	var wr := _body(0, Vector3.ZERO)
	wr.begin_leap(20.0)
	var caught: Array = []
	_ball.caught.connect(func(c: BallCatcher) -> void: caught.append(c))
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT:
			break
		# The leaper hangs right on the ball's path the whole way.
		wr.global_position = _ball.global_position - Vector3.UP * 1.0
		_ball.advance(STEP)
	assert_array(caught).is_empty()
	assert_array(_log.map(func(e: Array) -> Variant: return e[0])).is_equal(["away", "incomplete"])
	wr.get_parent().remove_child(wr)
	wr.free()
