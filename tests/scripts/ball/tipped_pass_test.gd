# Tests for tipped passes (#476) and live deflections (#866) on
# scripts/ball/ball.gd: a pass someone gets a hand on but doesn't hold can pop
# up live on a short arc, which anyone can then catch, pick, knock up again or
# leave to hit the ground (incomplete).
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0
const SEED := 20261211
const INCOMPLETE := {"result": CatchResolver.Result.INCOMPLETE, "catcher": null}

var _bus: Node
var _ball: Ball
var _qb: BallCatcher
var _wr: BallCatcher
var _db: BallCatcher
var _tips: Array = []
var _caught: Array = []
var _picked: Array = []
var _incompletes := 0


func before_test() -> void:
	_tips.clear()
	_caught.clear()
	_picked.clear()
	_incompletes = 0
	_bus = EventsScript.new()
	_ball = (load("res://scenes/match/ball.tscn") as PackedScene).instantiate()
	InstantThrows.apply(_ball)
	_ball.events = _bus
	_ball.team = 0
	_ball.human_team = 0
	_ball.rng.seed = SEED
	_ball.pass_tuning = (load("res://data/rules/pass_tuning.tres") as PassTuning).duplicate()
	_ball.pass_tuning.tip_chance = 1.0
	_ball.pass_tuning.swat_tip_chance = 1.0
	_ball.pass_tuning.bobble_chance = 0.0
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	_ball.tipped.connect(func(by: BallCatcher) -> void: _tips.append(by))
	_ball.caught.connect(func(c: BallCatcher) -> void: _caught.append(c))
	_ball.intercepted.connect(func(c: BallCatcher) -> void: _picked.append(c))
	_ball.incomplete.connect(func() -> void: _incompletes += 1)
	_qb = _body(0, Vector3(0, 0, -5))
	_wr = _body(0, Vector3(0, 0, 15))
	_db = _body(1, Vector3(40, 0, 40))
	_ball.receivers_by_slot = [_wr]
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_ball.give_to(_qb)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	assert_bool(_ball.throw_to_slot(0, false)).is_true()


func after_test() -> void:
	for n in [_ball, _qb, _wr, _db]:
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


## Puts a leaping defender under the ball where it is now.
func _swat_here() -> void:
	_db.global_position = Vector3(_ball.global_position.x, 0.0, _ball.global_position.z)
	_db.begin_leap(3.0)


func _fly() -> void:
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT:
			return
		_ball.advance(STEP)


func test_tuning_ships_valid_and_off_by_default() -> void:
	var shipped := load("res://data/rules/pass_tuning.tres") as PassTuning
	assert_array(Array(shipped.validate())).is_empty()
	assert_bool(shipped.tip_enabled).is_true()
	assert_bool(PassTuning.new().tip_enabled).is_false()
	var bad := PassTuning.new()
	bad.tip_chance = 1.5
	bad.tip_pop_speed_mps = -1.0
	bad.tip_up_share = 2.0
	bad.tip_deflect_deg = 120.0
	bad.tip_catch_scale = 0.0
	assert_int(bad.validate().size()).is_equal(5)


func test_a_leaping_defender_tips_an_incomplete_pass_back_into_the_air() -> void:
	_ball.advance(STEP * 10.0)
	_swat_here()
	var start_y := _ball.global_position.y
	_ball.call("_settle", INCOMPLETE)
	assert_array(_tips).has_size(1)
	assert_object(_tips[0]).is_same(_db)
	assert_bool(_ball.is_tipped()).is_true()
	assert_int(_ball.state).is_equal(Ball.State.IN_FLIGHT)
	assert_int(_incompletes).is_equal(0)
	_ball.advance(STEP * 3.0)
	assert_float(_ball.global_position.y).is_greater(start_y)
	# The AI reads where it comes down from the new arc: on the ground.
	var landing := _ball.position_in(_ball.flight_time_left())
	assert_float(landing.y).is_equal_approx(_ball.pass_tuning.tip_ground_y_m, 0.05)


func test_an_untouched_tip_ends_incomplete_with_one_whistle() -> void:
	_ball.advance(STEP * 10.0)
	_swat_here()
	_ball.call("_settle", INCOMPLETE)
	_db.global_position = Vector3(40, 0, 40)
	_db.end_leap()
	_fly()
	assert_int(_ball.state).is_equal(Ball.State.DEAD)
	assert_int(_incompletes).is_equal(1)
	assert_array(_caught).is_empty()


func test_a_pass_pops_up_at_most_tip_max_times() -> void:
	_ball.pass_tuning.tip_max = 1
	_ball.advance(STEP * 10.0)
	_swat_here()
	_ball.call("_settle", INCOMPLETE)
	_swat_here()
	_ball.call("_settle", INCOMPLETE)
	assert_array(_tips).has_size(1)
	# No more pops: it falls on, live, and dies on the ground.
	assert_int(_ball.state).is_equal(Ball.State.IN_FLIGHT)
	_db.end_leap()
	_db.global_position = Vector3(40, 0, 40)
	_fly()
	assert_array(_tips).has_size(1)
	assert_int(_ball.state).is_equal(Ball.State.DEAD)
	assert_int(_incompletes).is_equal(1)


func test_the_offense_can_catch_its_own_tipped_ball() -> void:
	_ball.advance(STEP * 10.0)
	_swat_here()
	_ball.call("_settle", INCOMPLETE)
	_db.global_position = Vector3(40, 0, 40)
	_db.end_leap()
	var landing := _ball.position_in(_ball.flight_time_left())
	_wr.global_position = Vector3(landing.x, 0.0, landing.z)
	_ball.catch_chance_scale = 100.0
	_fly()
	assert_array(_caught).has_size(1)
	assert_object(_caught[0]).is_same(_wr)
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_int(_incompletes).is_equal(0)


func test_the_defense_can_intercept_the_tipped_ball() -> void:
	_ball.advance(STEP * 10.0)
	_swat_here()
	_ball.call("_settle", INCOMPLETE)
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.interception_base = 1.0
	_ball.tuning.uncontested_interception_bonus = 1.0
	var landing := _ball.position_in(_ball.flight_time_left())
	_db.global_position = Vector3(landing.x, 0.0, landing.z)
	_db.begin_leap(3.0)
	_fly()
	assert_array(_picked).has_size(1)
	assert_object(_picked[0]).is_same(_db)


func test_a_standing_defender_tips_at_tip_chance() -> void:
	_ball.advance(STEP * 10.0)
	_db.global_position = Vector3(_ball.global_position.x, 0.0, _ball.global_position.z)
	_ball.pass_tuning.tip_chance = 0.0
	_ball.call("_settle", INCOMPLETE)
	assert_array(_tips).is_empty()
	assert_int(_incompletes).is_equal(1)


func test_a_standing_defender_in_the_lane_can_tip_it() -> void:
	_ball.advance(STEP * 10.0)
	_db.global_position = Vector3(_ball.global_position.x, 0.0, _ball.global_position.z)
	_ball.call("_settle", INCOMPLETE)
	assert_array(_tips).has_size(1)
	assert_object(_tips[0]).is_same(_db)


func test_a_receiver_can_bobble_it_up_and_catch_his_own_bobble() -> void:
	_ball.pass_tuning.bobble_chance = 1.0
	_ball.advance(STEP * 10.0)
	_wr.global_position = Vector3(_ball.global_position.x, 0.0, _ball.global_position.z)
	_ball.call("_settle", INCOMPLETE)
	assert_array(_tips).has_size(1)
	assert_object(_tips[0]).is_same(_wr)
	var landing := _ball.position_in(_ball.flight_time_left())
	_wr.global_position = Vector3(landing.x, 0.0, landing.z)
	_ball.catch_chance_scale = 100.0
	_fly()
	assert_array(_caught).has_size(1)
	assert_object(_caught[0]).is_same(_wr)


func test_a_popped_ball_can_bounce_off_several_players() -> void:
	_ball.advance(STEP * 10.0)
	_swat_here()
	_ball.call("_settle", INCOMPLETE)
	# Someone else gets under it, can't hold it, and knocks it up again.
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.catch_base = 0.0
	_ball.tuning.catch_rating_weight = 0.0
	_ball.tuning.clean_catch_radius_m = 0.0
	_ball.tuning.interception_base = 0.0
	_ball.tuning.interception_rating_weight = 0.0
	_ball.tuning.uncontested_interception_bonus = 0.0
	_db.end_leap()
	_db.global_position = Vector3(40, 0, 40)
	var landing := _ball.position_in(_ball.flight_time_left())
	_wr.global_position = Vector3(landing.x, 0.0, landing.z)
	_ball.pass_tuning.bobble_chance = 1.0
	_ball.pass_tuning.tip_decay = 1.0
	_fly()
	assert_int(_tips.size()).is_greater_equal(2)
	assert_int(_tips.size()).is_less_equal(_ball.pass_tuning.tip_max)
	assert_int(_ball.state).is_equal(Ball.State.DEAD)
	assert_int(_incompletes).is_equal(1)


func test_a_dropped_popped_ball_falls_on_live() -> void:
	_ball.advance(STEP * 10.0)
	_swat_here()
	_ball.call("_settle", INCOMPLETE)
	_db.end_leap()
	_db.global_position = Vector3(40, 0, 40)
	_ball.pass_tuning.tip_max = 1
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.catch_base = 0.0
	_ball.tuning.catch_rating_weight = 0.0
	_ball.tuning.clean_catch_radius_m = 0.0
	var landing := _ball.position_in(_ball.flight_time_left())
	_wr.global_position = Vector3(landing.x, 0.0, landing.z)
	var touched_live := false
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT:
			break
		_ball.advance(STEP)
		var y := _ball.global_position.y
		if _ball.state == Ball.State.IN_FLIGHT and y < _wr.hands_top_y() - 0.5 and y > 0.5:
			touched_live = true
	assert_bool(touched_live).is_true()
	assert_int(_incompletes).is_equal(1)


func test_a_swatting_defender_plays_the_pass_on_its_way() -> void:
	# He leaps in the lane halfway: the pass meets him there, not at the receiver.
	var total := _ball.flight_time_left()
	while _ball.flight_time_left() > total * 0.4:
		_ball.advance(STEP)
	_db.global_position = _ball.position_in(STEP * 2.0) * Vector3(1, 0, 1)
	_db.begin_leap(3.0)
	for i in 5:
		_ball.advance(STEP)
	assert_array(_tips).has_size(1)
	assert_object(_tips[0]).is_same(_db)


func test_tips_off_or_zero_chance_leave_the_pass_incomplete() -> void:
	_ball.advance(STEP * 10.0)
	_swat_here()
	_ball.pass_tuning.tip_enabled = false
	_ball.call("_settle", INCOMPLETE)
	assert_array(_tips).is_empty()
	assert_int(_incompletes).is_equal(1)


func test_zero_swat_chance_never_tips() -> void:
	_ball.advance(STEP * 10.0)
	_swat_here()
	_ball.pass_tuning.swat_tip_chance = 0.0
	_ball.call("_settle", INCOMPLETE)
	assert_array(_tips).is_empty()
	assert_int(_incompletes).is_equal(1)


func test_a_contested_ball_can_pop_up_off_both_sets_of_hands() -> void:
	# The toss-up: receiver and defender both reach it, it bounces off live.
	_ball.pass_tuning.contest_pop_chance = 1.0
	var landing := _ball.position_in(_ball.flight_time_left())
	_wr.global_position = Vector3(landing.x, 0.0, landing.z)
	_db.global_position = Vector3(landing.x + 0.5, 0.0, landing.z)
	_fly_until_played()
	assert_array(_tips).has_size(1)
	assert_object(_tips[0]).is_same(_db)
	assert_bool(_ball.is_tipped()).is_true()


func test_no_toss_up_when_the_contest_pop_is_off() -> void:
	_ball.pass_tuning.contest_pop_chance = 0.0
	_ball.pass_tuning.tip_chance = 0.0
	_ball.pass_tuning.bobble_chance = 0.0
	var landing := _ball.position_in(_ball.flight_time_left())
	_wr.global_position = Vector3(landing.x, 0.0, landing.z)
	_db.global_position = Vector3(landing.x + 0.5, 0.0, landing.z)
	_fly_until_played()
	assert_array(_tips).is_empty()


func _fly_until_played() -> void:
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT or _ball.is_tipped():
			return
		_ball.advance(STEP)
