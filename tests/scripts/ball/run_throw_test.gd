# Tests for the throw-on-the-run scatter and the style-pass completion event
# (issue #461) on scripts/ball/ball.gd, with the tuning in
# data/rules/pass_tuning.tres.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const STEP := 1.0 / 60.0
const SEED := 20261211

var _bus: Node
var _ball: Ball
var _qb_body: PlayerController
var _qb: BallCatcher
var _wr: BallCatcher
var _styled: Array = []
var _caught: Array = []


func before_test() -> void:
	_styled.clear()
	_caught.clear()
	_bus = EventsScript.new()
	_ball = (load("res://scenes/match/ball.tscn") as PackedScene).instantiate()
	InstantThrows.apply(_ball)
	_ball.events = _bus
	_ball.team = 0
	_ball.human_team = 0
	_ball.rng.seed = SEED
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	_ball.pass_tuning = _ball.pass_tuning.duplicate()
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.catch_base = 1.0
	_ball.style_passed.connect(func(c: BallCatcher, bonus: float) -> void: _styled.append([c, bonus]))
	_ball.caught.connect(func(c: BallCatcher) -> void: _caught.append(c))
	_qb_body = PLAYER_SCENE.instantiate() as PlayerController
	_qb_body.events = _bus
	_qb_body.human_controlled = false
	add_child(_qb_body)
	_qb_body.global_position = Vector3(0, 0, -5)
	_qb = BallCatcher.new()
	_qb.team = 0
	_qb_body.add_child(_qb)
	_wr = BallCatcher.new()
	_wr.team = 0
	add_child(_wr)
	_wr.global_position = Vector3(0, 0, 15)
	_ball.receivers_by_slot = [_wr]


func after_test() -> void:
	for n in [_ball, _qb_body, _wr]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_bus.free()


func _live() -> void:
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_ball.give_to(_qb)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)


func _fly() -> void:
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT:
			return
		_ball.advance(STEP)


func _run_at(speed: float) -> void:
	_qb_body.velocity = Vector3(0, 0, speed)


func test_the_shipped_tuning_is_valid_and_bad_values_are_reported() -> void:
	var t := _ball.pass_tuning
	assert_array(Array(t.validate())).is_empty()
	assert_float(t.run_throw_scatter_m).is_greater(0.0)
	t.run_throw_scatter_m = -1.0
	t.run_throw_min_speed_mps = -1.0
	t.run_throw_full_speed_mps = -2.0
	assert_int(t.validate().size()).is_equal(3)


func test_a_set_qb_gets_no_scatter_and_draws_nothing() -> void:
	_live()
	_run_at(_ball.pass_tuning.run_throw_min_speed_mps)
	assert_vector(_ball._run_throw_scatter()).is_equal(Vector3.ZERO)
	_run_at(0.0)
	assert_vector(_ball._run_throw_scatter()).is_equal(Vector3.ZERO)


func test_scatter_grows_with_speed_and_is_capped_at_the_tuned_radius() -> void:
	_live()
	var t := _ball.pass_tuning
	var mid := (t.run_throw_min_speed_mps + t.run_throw_full_speed_mps) / 2.0
	var max_mid := 0.0
	var max_full := 0.0
	var max_over := 0.0
	for i in 200:
		_run_at(mid)
		max_mid = maxf(max_mid, _ball._run_throw_scatter().length())
		_run_at(t.run_throw_full_speed_mps)
		max_full = maxf(max_full, _ball._run_throw_scatter().length())
		_run_at(t.run_throw_full_speed_mps * 3.0)
		max_over = maxf(max_over, _ball._run_throw_scatter().length())
	assert_float(max_mid).is_less_equal(t.run_throw_scatter_m * 0.5 + 0.0001)
	assert_float(max_full).is_greater(max_mid)
	assert_float(max_full).is_less_equal(t.run_throw_scatter_m + 0.0001)
	assert_float(max_over).is_less_equal(t.run_throw_scatter_m + 0.0001)


func test_scatter_is_repeatable_for_a_seed_and_off_when_the_tuning_is_zero() -> void:
	_live()
	_run_at(_ball.pass_tuning.run_throw_full_speed_mps)
	_ball.rng.seed = 7
	var a := _ball._run_throw_scatter()
	_ball.rng.seed = 7
	assert_vector(_ball._run_throw_scatter()).is_equal(a)
	_ball.pass_tuning.run_throw_scatter_m = 0.0
	assert_vector(_ball._run_throw_scatter()).is_equal(Vector3.ZERO)


func test_a_wall_throw_pays_the_style_bonus_only_when_caught() -> void:
	_ball.pass_tuning.wall_throw_scatter_m = 0.0
	_ball.pass_tuning.wall_throw_style_bonus = 12.5
	_live()
	assert_bool(_ball.throw_wall_to_slot(0)).is_true()
	assert_array(_styled).is_empty()
	_fly()
	assert_array(_styled).has_size(1)
	assert_object(_styled[0][0]).is_same(_wr)
	assert_float(_styled[0][1]).is_equal_approx(12.5, 0.0001)


func test_a_plain_completed_pass_is_not_a_style_pass() -> void:
	_live()
	assert_bool(_ball.throw_to_slot(0, false)).is_true()
	_fly()
	assert_array(_caught).has_size(1)
	assert_array(_styled).is_empty()


func test_an_incomplete_wall_throw_pays_nothing() -> void:
	_ball.pass_tuning.wall_throw_scatter_m = 0.0
	_ball.tuning.catch_base = 0.0
	_ball.tuning.clean_catch_radius_m = 0.0
	_live()
	assert_bool(_ball.throw_wall_to_slot(0)).is_true()
	_fly()
	assert_array(_caught).is_empty()
	assert_array(_styled).is_empty()
