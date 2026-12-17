# Tests for scripts/match/rules.gd: downs, first-down lines, possession and
# scoring, driven through a real MatchStateMachine on a private Events bus (the
# real Events autoload is untouched). Each play is snapped, whistled and then
# spotted, as the ball and tackle systems will do.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase
const Outcome := MatchStateMachine.Outcome
const Kind := MatchScore.Kind
const CAPSULE := "res://data/arenas/capsule_7v7.tres"
const STANDARD := "res://data/arenas/standard_11v11.tres"
## Fixed-line arena for the 20/40/60 first-down system (decision 0011). The capsule
## used it on an 80 yd field before #278 and ArenaData still supports it, so most
## of these rules tests keep running on it. An empty path in _start() means this.
const FIXED_LINES := ""

var _bus: Node
var _machine: MatchStateMachine
var _rules: MatchRules
var _clock: MatchClock
var _config: RulesConfig
## Outcomes the state machine resolved, in order.
var _outcomes: Array[int] = []
## match_downs_changed arguments, in order.
var _downs: Array[Array] = []
## match_scored arguments, in order.
var _scores: Array[Array] = []


func before_test() -> void:
	_config = null


func after_test() -> void:
	for node: Variant in [_rules, _machine, _clock, _bus]:
		if is_instance_valid(node):
			(node as Node).free()
	_rules = null
	_machine = null
	_clock = null
	_bus = null


## A match on the default rules and the given arena, started. With
## quarter_length above 0 a clock with quarters that long is added.
func _start(arena_path: String = FIXED_LINES, quarter_length: float = 0.0, first_offense: int = 0) -> void:
	_outcomes.clear()
	_downs.clear()
	_scores.clear()
	if _config == null:
		_config = load("res://data/rules/default_rules.tres") as RulesConfig
	_bus = EventsScript.new()
	_bus.match_play_resolved.connect(func(outcome: int, _was_try: bool) -> void: _outcomes.append(outcome))
	_bus.match_downs_changed.connect(func(offense: int, down: int, spot: float, line: float) -> void:
		_downs.append([offense, down, spot, line]))
	_bus.match_scored.connect(func(team: int, kind: int, points: int, s0: int, s1: int) -> void:
		_scores.append([team, kind, points, s0, s1]))
	if quarter_length > 0.0:
		var clock_rules := _config.duplicate() as RulesConfig
		clock_rules.quarter_length_sec = quarter_length
		_clock = MatchClock.new()
		_clock.events = _bus
		_clock.rules = clock_rules
		_clock.auto_advance = false
		add_child(_clock)
	_rules = MatchRules.new()
	_rules.events = _bus
	_rules.rules = _config
	_rules.arena = _fixed_line_arena() if arena_path == FIXED_LINES else load(arena_path) as ArenaData
	_rules.first_offense = first_offense
	add_child(_rules)
	_machine = MatchStateMachine.new()
	_machine.events = _bus
	_machine.clock = _clock
	add_child(_machine)
	_machine.start_match()


## The pre-#278 capsule: 80 yd field, fixed first-down lines at 20, 40 and 60.
func _fixed_line_arena() -> ArenaData:
	var arena := (load(CAPSULE) as ArenaData).duplicate() as ArenaData
	arena.field_length_yd = 80.0
	arena.end_zone_depth_yd = 10.0
	arena.field_width_yd = 40.0
	arena.first_down_distance_yd = 0.0
	arena.first_down_lines_yd = PackedFloat32Array([20.0, 40.0, 60.0])
	return arena


## Snaps, whistles and spots one play. Returns what spot_ball returned.
func _play(spot_yd: float, defense_has_ball: bool = false, seconds: float = 1.0) -> bool:
	_machine.lock_play_calls()
	_machine.snap_ball()
	if _clock != null:
		_clock.advance(seconds)
	_machine.end_play()
	return _rules.spot_ball(spot_yd, defense_has_ball)


func _assert_ball(offense: int, down: int, spot: float, line: float) -> void:
	assert_int(_rules.get_offense()).is_equal(offense)
	assert_int(_rules.get_down()).is_equal(down)
	assert_float(_rules.get_spot_yd()).is_equal(spot)
	assert_float(_rules.get_line_to_gain_yd()).is_equal(line)


func test_drive_starts_at_own_10_with_the_first_line_to_gain() -> void:
	_start()
	_assert_ball(0, 1, 10.0, 20.0)
	assert_float(_rules.get_yards_to_go()).is_equal(10.0)
	assert_array(_downs).contains_exactly([[0, 1, 10.0, 20.0]])


func test_first_offense_comes_from_the_caller() -> void:
	_start(FIXED_LINES, 0.0, 1)
	_assert_ball(1, 1, 10.0, 20.0)


func test_defaults_load_from_data() -> void:
	_bus = EventsScript.new()
	_rules = MatchRules.new()
	_rules.events = _bus
	add_child(_rules)
	# The shipped capsule: 50 yd field, 15 yd to gain (#278).
	assert_float(_rules.arena.field_length_yd).is_equal(50.0)
	assert_float(_rules.arena.first_down_distance_yd).is_equal(15.0)
	assert_int(_rules.rules.downs_per_series).is_equal(4)


func test_short_gain_moves_to_the_next_down() -> void:
	_start()
	assert_bool(_play(15.0)).is_true()
	_assert_ball(0, 2, 15.0, 20.0)
	assert_float(_rules.get_yards_to_go()).is_equal(5.0)
	assert_array(_outcomes).contains_exactly([Outcome.NORMAL])
	assert_array(_downs.back()).is_equal([0, 2, 15.0, 20.0])


func test_loss_counts_as_a_down() -> void:
	_start()
	_play(7.0)
	_assert_ball(0, 2, 7.0, 20.0)


func test_reaching_the_line_gives_a_fresh_set_to_the_next_line() -> void:
	_start()
	_play(14.0)
	_play(20.0)
	_assert_ball(0, 1, 20.0, 40.0)
	assert_array(_outcomes).contains_exactly([Outcome.NORMAL, Outcome.NORMAL])


func test_crossing_two_lines_on_one_play_skips_ahead() -> void:
	_start()
	_play(45.0)
	_assert_ball(0, 1, 45.0, 60.0)


func test_past_the_last_line_the_goal_line_is_the_target() -> void:
	_start()
	_play(63.0)
	_assert_ball(0, 1, 63.0, 80.0)


func test_turnover_on_downs_at_the_spot() -> void:
	_start()
	for spot: float in [12.0, 14.0, 16.0]:
		_play(spot)
	_assert_ball(0, 4, 16.0, 20.0)
	_play(18.0)
	# Team 1 takes over at the spot: 18 from team 0's goal is 62 from its own.
	_assert_ball(1, 1, 62.0, 80.0)
	assert_array(_outcomes).contains_exactly([Outcome.NORMAL, Outcome.NORMAL, Outcome.NORMAL, Outcome.TURNOVER])
	assert_array(_downs.back()).is_equal([1, 1, 62.0, 80.0])
	assert_array(_scores).is_empty()


func test_touchdown_scores_6_then_try_then_other_team_at_own_10() -> void:
	_start()
	_play(80.0)
	assert_array(_outcomes).contains_exactly([Outcome.TOUCHDOWN])
	assert_array(_scores).contains_exactly([[0, Kind.TOUCHDOWN, 6, 6, 0]])
	assert_int(_rules.get_score(0)).is_equal(6)
	assert_bool(_machine.is_try()).is_true()
	assert_int(_rules.get_offense()).is_equal(0)
	# No down and distance is announced for the try.
	assert_int(_downs.size()).is_equal(1)
	_play(2.0)
	assert_bool(_machine.is_try()).is_false()
	_assert_ball(1, 1, 10.0, 20.0)
	assert_array(_downs.back()).is_equal([1, 1, 10.0, 20.0])
	# The try's points are the conversions issue's job.
	assert_int(_rules.get_score(0)).is_equal(6)


func test_try_reaching_the_end_zone_is_reported_as_a_touchdown() -> void:
	_start()
	_play(80.0)
	_play(81.0)
	assert_array(_outcomes).contains_exactly([Outcome.TOUCHDOWN, Outcome.TOUCHDOWN])
	assert_bool(_machine.is_try()).is_false()
	_assert_ball(1, 1, 10.0, 20.0)


func test_safety_scores_2_for_the_defense_who_restart_at_own_10() -> void:
	_start()
	_play(-1.0)
	assert_array(_outcomes).contains_exactly([Outcome.TURNOVER])
	assert_array(_scores).contains_exactly([[1, Kind.SAFETY, 2, 0, 2]])
	assert_bool(_machine.is_try()).is_false()
	_assert_ball(1, 1, 10.0, 20.0)


func test_safety_on_the_goal_line_counts() -> void:
	_start()
	_play(0.0)
	assert_int(_rules.get_score(1)).is_equal(2)


func test_interception_gives_the_ball_to_the_defense_at_the_spot() -> void:
	_start()
	_play(30.0, true)
	assert_array(_outcomes).contains_exactly([Outcome.TURNOVER])
	_assert_ball(1, 1, 50.0, 60.0)


func test_takeaway_returned_for_a_touchdown_scores_for_the_defense() -> void:
	_start()
	_play(-3.0, true)
	assert_array(_outcomes).contains_exactly([Outcome.TOUCHDOWN])
	assert_array(_scores).contains_exactly([[1, Kind.TOUCHDOWN, 6, 0, 6]])
	assert_int(_rules.get_offense()).is_equal(1)
	assert_bool(_machine.is_try()).is_true()
	_play(5.0)
	_assert_ball(0, 1, 10.0, 20.0)


func test_takeaway_downed_in_own_end_zone_is_a_touchback() -> void:
	_start()
	_play(82.0, true)
	assert_array(_outcomes).contains_exactly([Outcome.TURNOVER])
	assert_array(_scores).is_empty()
	_assert_ball(1, 1, 10.0, 20.0)


func test_point_values_come_from_rules_config() -> void:
	_config = (load("res://data/rules/default_rules.tres") as RulesConfig).duplicate()
	_config.touchdown_points = 7
	_config.safety_points = 3
	_config.safety_restart_yd = 15.0
	_config.downs_per_series = 2
	_start()
	_play(12.0)
	_play(13.0)
	# Two downs only: team 1 takes over at its own 67.
	_assert_ball(1, 1, 67.0, 80.0)
	_play(80.0)
	assert_int(_rules.get_score(1)).is_equal(7)
	_play(0.0)  # the try
	_play(-1.0)
	assert_int(_rules.get_score(1)).is_equal(10)
	_assert_ball(1, 1, 15.0, 20.0)


func test_11v11_line_to_gain_is_10_past_the_line_of_scrimmage() -> void:
	_start(STANDARD)
	_assert_ball(0, 1, 10.0, 20.0)
	_play(14.0)
	_assert_ball(0, 2, 14.0, 20.0)
	_play(27.4)
	# The new line of scrimmage is the spot of the new 1st down, on a whole yard.
	_assert_ball(0, 1, 27.0, 37.0)
	_play(37.6)
	_assert_ball(0, 1, 38.0, 48.0)
	_play(95.0)
	_assert_ball(0, 1, 95.0, 100.0)
	_play(100.0)
	assert_int(_rules.get_score(0)).is_equal(6)


func test_capsule_line_to_gain_is_15_past_the_line_of_scrimmage() -> void:
	_start(CAPSULE)
	# Drives start at the own 10, so the first line is the 25.
	_assert_ball(0, 1, 10.0, 25.0)
	_play(14.0)
	_assert_ball(0, 2, 14.0, 25.0)
	_play(27.4)
	_assert_ball(0, 1, 27.0, 42.0)
	_play(41.6)
	_assert_ball(0, 2, 41.6, 42.0)
	_play(48.0)
	# Within 15 yd of the goal line, goal to go: the target is the goal line.
	_assert_ball(0, 1, 48.0, 50.0)
	_play(50.0)
	assert_int(_rules.get_score(0)).is_equal(6)


func test_11v11_line_of_scrimmage_rounds_and_stays_off_the_goal_lines() -> void:
	_start(STANDARD)
	_play(99.7)
	_assert_ball(0, 1, 99.0, 100.0)
	# Intercepted 0.3 yd from team 1's goal line: team 1 starts on its own 1.
	_play(99.7, true)
	_assert_ball(1, 1, 1.0, 11.0)
	# Down spots inside a set are not rounded.
	_play(4.6)
	_assert_ball(1, 2, 4.6, 11.0)


func test_spot_outside_the_whistle_or_twice_is_ignored() -> void:
	_start()
	assert_bool(_rules.spot_ball(50.0, false)).is_false()
	_machine.lock_play_calls()
	_machine.snap_ball()
	assert_bool(_rules.spot_ball(50.0, false)).is_false()
	_machine.end_play()
	assert_bool(_rules.spot_ball(15.0, false)).is_true()
	assert_bool(_rules.spot_ball(50.0, false)).is_false()
	_assert_ball(0, 2, 15.0, 20.0)
	assert_array(_outcomes).contains_exactly([Outcome.NORMAL])


func test_spot_by_signal_decides_the_outcome() -> void:
	_start()
	_machine.lock_play_calls()
	_machine.snap_ball()
	_machine.end_play()
	_bus.match_ball_spotted.emit(21.0, false)
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	_assert_ball(0, 1, 21.0, 40.0)


func test_spot_from_a_whistle_listener_waits_for_the_announcement() -> void:
	_start()
	_bus.match_phase_changed.connect(func(phase: int, _previous: int, _is_try: bool) -> void:
		if phase == Phase.WHISTLE:
			_bus.match_ball_spotted.emit(16.0, false))
	_machine.lock_play_calls()
	_machine.snap_ball()
	_machine.end_play()
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	_assert_ball(0, 2, 16.0, 20.0)


func test_quarter_end_keeps_the_ball_and_second_half_goes_to_the_other_team() -> void:
	_start(FIXED_LINES, 10.0)
	_play(15.0, false, 10.0)
	assert_int(_machine.get_phase()).is_equal(Phase.QUARTER_END)
	_machine.continue_match()
	_assert_ball(0, 2, 15.0, 20.0)
	assert_array(_downs.back()).is_equal([0, 2, 15.0, 20.0])
	_play(30.0, true, 10.0)
	assert_int(_machine.get_phase()).is_equal(Phase.HALF_END)
	_machine.continue_match()
	# Team 0 had the first drive, so team 1 gets the second half's.
	_assert_ball(1, 1, 10.0, 20.0)


func test_touchdown_on_the_last_play_of_the_half_gets_its_try() -> void:
	_start(FIXED_LINES, 10.0)
	_play(15.0, false, 10.0)
	_machine.continue_match()
	_play(80.0, false, 10.0)
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_bool(_machine.is_try()).is_true()
	_play(3.0)
	assert_int(_machine.get_phase()).is_equal(Phase.HALF_END)
	_machine.continue_match()
	_assert_ball(1, 1, 10.0, 20.0)
	assert_int(_rules.get_score(0)).is_equal(6)


func test_new_match_resets_the_score() -> void:
	_start()
	_play(80.0)
	var bus := _bus
	_machine.free()
	_machine = MatchStateMachine.new()
	_machine.events = bus
	add_child(_machine)
	_machine.start_match()
	assert_int(_rules.get_score(0)).is_equal(0)
	_assert_ball(0, 1, 10.0, 20.0)


func test_freeing_events_bus_before_rules_exits_tree_cleanly() -> void:
	var bus := EventsScript.new()
	var rules := MatchRules.new()
	rules.events = bus
	add_child(rules)
	bus.free()
	remove_child(rules)
	rules.free()
