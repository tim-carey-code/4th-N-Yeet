# Tests for the tries in scripts/match/rules.gd (issue #109): spot, run or pass
# rule, points and what follows. Driven through a real MatchStateMachine on a
# private Events bus, like rules_test.gd.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const Outcome := MatchStateMachine.Outcome
const Kind := MatchScore.Kind
const TryKind := MatchRules.TryKind
const CAPSULE := "res://data/arenas/capsule_7v7.tres"
const STANDARD := "res://data/arenas/standard_11v11.tres"

var _bus: Node
var _machine: MatchStateMachine
var _rules: MatchRules
var _config: RulesConfig
## Set before _start_at_try to play on other numbers.
var _config_override: RulesConfig
var _arena: ArenaData
var _outcomes: Array[int] = []
var _scores: Array[Array] = []


func after_test() -> void:
	_config_override = null
	for node: Variant in [_rules, _machine, _bus]:
		if is_instance_valid(node):
			(node as Node).free()


## A started match with team 0's touchdown scored and the try about to be called.
func _start_at_try(arena_path: String = CAPSULE) -> void:
	_outcomes.clear()
	_scores.clear()
	_config = _config_override if _config_override != null else load("res://data/rules/default_rules.tres") as RulesConfig
	_arena = load(arena_path) as ArenaData
	_bus = EventsScript.new()
	_bus.match_play_resolved.connect(func(outcome: int, _was_try: bool) -> void: _outcomes.append(outcome))
	_bus.match_scored.connect(func(team: int, kind: int, points: int, s0: int, s1: int) -> void:
		_scores.append([team, kind, points, s0, s1]))
	_rules = MatchRules.new()
	_rules.events = _bus
	_rules.rules = _config
	_rules.arena = _arena
	add_child(_rules)
	_machine = MatchStateMachine.new()
	_machine.events = _bus
	add_child(_machine)
	_machine.start_match()
	_machine.lock_play_calls()
	_machine.snap_ball()
	_machine.end_play()
	_rules.spot_ball(_arena.field_length_yd + 1.0, false)
	_scores.clear()  # the touchdown itself is rules_test's business


## Plays the try: picks it, snaps, optionally completes a forward pass, whistles
## and spots. Returns spot_ball's result.
func _play_try(kind: int, spot_yd: float, pass_completed := false, defense_has_ball := false) -> bool:
	assert_bool(_rules.choose_try(kind)).is_true()
	_machine.lock_play_calls()
	_machine.snap_ball()
	if pass_completed:
		_rules.report_forward_pass_completed()
	_machine.end_play()
	return _rules.spot_ball(spot_yd, defense_has_ball)


func _goal() -> float:
	return _arena.field_length_yd


func test_run_try_spot_is_the_opponent_5_from_data() -> void:
	_start_at_try()
	assert_int(_rules.get_offense()).is_equal(0)
	assert_int(_rules.get_try_kind()).is_equal(TryKind.RUN)
	assert_float(_rules.get_spot_yd()).is_equal(_goal() - _config.run_try_spot_yd)
	assert_float(_rules.get_spot_yd()).is_equal(_goal() - 5.0)


func test_pass_try_spot_is_the_opponent_10_from_data() -> void:
	_start_at_try()
	assert_bool(_rules.choose_try(TryKind.PASS)).is_true()
	assert_float(_rules.get_spot_yd()).is_equal(_goal() - _config.pass_try_spot_yd)
	assert_float(_rules.get_spot_yd()).is_equal(_goal() - 10.0)
	# Changing the choice moves the ball back.
	assert_bool(_rules.choose_try(TryKind.RUN)).is_true()
	assert_float(_rules.get_spot_yd()).is_equal(_goal() - 5.0)


func test_try_spots_follow_the_data_on_both_arenas() -> void:
	for path in [CAPSULE, STANDARD]:
		after_test()
		_config_override = (load("res://data/rules/default_rules.tres") as RulesConfig).duplicate()
		_config_override.run_try_spot_yd = 3.0
		_config_override.pass_try_spot_yd = 12.0
		_start_at_try(path)
		_rules.choose_try(TryKind.RUN)
		assert_float(_rules.get_spot_yd()).is_equal(_goal() - 3.0)
		_rules.choose_try(TryKind.PASS)
		assert_float(_rules.get_spot_yd()).is_equal(_goal() - 12.0)


func test_11v11_try_spots_are_whole_yards_from_the_goal() -> void:
	_start_at_try(STANDARD)
	assert_float(_rules.get_spot_yd()).is_equal(_goal() - 5.0)
	assert_float(_rules.get_spot_yd()).is_equal(roundf(_rules.get_spot_yd()))
	_rules.choose_try(TryKind.PASS)
	assert_float(_rules.get_spot_yd()).is_equal(_goal() - 10.0)


func test_choose_try_is_refused_outside_a_try_play_call() -> void:
	_start_at_try()
	assert_bool(_rules.choose_try(99)).is_false()
	_play_try(TryKind.RUN, _goal() - 1.0)
	assert_bool(_rules.choose_try(TryKind.PASS)).is_false()


func test_run_try_across_the_goal_line_scores_1() -> void:
	_start_at_try()
	_play_try(TryKind.RUN, _goal())
	assert_array(_scores).contains_exactly([[0, Kind.TRY_RUN, 1, 7, 0]])
	assert_array(_outcomes).contains_exactly([Outcome.TOUCHDOWN, Outcome.TOUCHDOWN])
	assert_bool(_machine.is_try()).is_false()
	assert_int(_rules.get_score(0)).is_equal(7)


func test_run_try_stopped_short_scores_nothing_and_the_other_team_starts_at_own_10() -> void:
	_start_at_try()
	_play_try(TryKind.RUN, _goal() - 1.0)
	assert_array(_scores).is_empty()
	assert_int(_rules.get_score(0)).is_equal(6)
	assert_int(_rules.get_offense()).is_equal(1)
	assert_int(_rules.get_down()).is_equal(1)
	assert_float(_rules.get_spot_yd()).is_equal(10.0)
	assert_bool(_machine.is_try()).is_false()


func test_run_try_ignores_a_completed_pass_flag() -> void:
	_start_at_try()
	_play_try(TryKind.RUN, _goal(), true)
	assert_array(_scores).contains_exactly([[0, Kind.TRY_RUN, 1, 7, 0]])


func test_pass_try_with_a_completed_pass_across_the_line_scores_2() -> void:
	_start_at_try()
	_play_try(TryKind.PASS, _goal() + 2.0, true)
	assert_array(_scores).contains_exactly([[0, Kind.TRY_PASS, 2, 8, 0]])
	assert_int(_rules.get_score(0)).is_equal(8)
	assert_int(_rules.get_offense()).is_equal(1)
	assert_float(_rules.get_spot_yd()).is_equal(10.0)


func test_pass_try_with_a_run_across_the_line_scores_0() -> void:
	_start_at_try()
	_play_try(TryKind.PASS, _goal(), false)
	assert_array(_scores).is_empty()
	assert_array(_outcomes).contains_exactly([Outcome.TOUCHDOWN, Outcome.NORMAL])
	assert_int(_rules.get_score(0)).is_equal(6)


func test_pass_try_complete_but_short_of_the_line_scores_0() -> void:
	_start_at_try()
	_play_try(TryKind.PASS, _goal() - 0.5, true)
	assert_array(_scores).is_empty()


func test_pass_try_incomplete_is_spotted_at_the_try_spot_and_fails() -> void:
	_start_at_try()
	_play_try(TryKind.PASS, _goal() - 10.0)
	assert_array(_scores).is_empty()
	assert_int(_rules.get_offense()).is_equal(1)
	assert_float(_rules.get_spot_yd()).is_equal(10.0)


func test_pass_completion_from_an_earlier_play_does_not_count() -> void:
	_start_at_try()
	# A pass reported before the snap (stale) is cleared at the snap.
	_rules.choose_try(TryKind.PASS)
	_rules.report_forward_pass_completed()
	_machine.lock_play_calls()
	_machine.snap_ball()
	_machine.end_play()
	_rules.spot_ball(_goal(), false)
	assert_array(_scores).is_empty()


func test_defensive_return_on_a_run_try_scores_2_for_the_defense() -> void:
	_start_at_try()
	_play_try(TryKind.RUN, 0.0, false, true)
	assert_array(_scores).contains_exactly([[1, Kind.TRY_RETURN, 2, 6, 2]])
	assert_array(_outcomes).contains_exactly([Outcome.TOUCHDOWN, Outcome.TOUCHDOWN])
	# The try is over: the other team than the try's offense starts at its own 10.
	assert_int(_rules.get_offense()).is_equal(1)
	assert_float(_rules.get_spot_yd()).is_equal(10.0)


func test_defensive_return_on_a_pass_try_scores_2_for_the_defense() -> void:
	_start_at_try()
	_play_try(TryKind.PASS, -3.0, false, true)
	assert_array(_scores).contains_exactly([[1, Kind.TRY_RETURN, 2, 6, 2]])


func test_takeaway_not_returned_to_the_end_zone_scores_nothing() -> void:
	_start_at_try()
	_play_try(TryKind.PASS, 60.0, false, true)
	assert_array(_scores).is_empty()
	assert_array(_outcomes).contains_exactly([Outcome.TOUCHDOWN, Outcome.TURNOVER])
	assert_int(_rules.get_offense()).is_equal(1)
	assert_float(_rules.get_spot_yd()).is_equal(10.0)


func test_try_points_come_from_rules_config() -> void:
	_config_override = (load("res://data/rules/default_rules.tres") as RulesConfig).duplicate()
	_config_override.run_try_points = 3
	_start_at_try()
	_play_try(TryKind.RUN, _goal())
	assert_array(_scores).contains_exactly([[0, Kind.TRY_RUN, 3, 9, 0]])


func test_defense_touchdown_then_its_own_try() -> void:
	# A pick-six: the defense (team 1) scores and then runs the try.
	_start_at_try()
	_play_try(TryKind.RUN, _goal())
	# Now team 1 has the ball at own 10; give team 1 a normal-play takeaway TD.
	_machine.lock_play_calls()
	_machine.snap_ball()
	_machine.end_play()
	_rules.spot_ball(-2.0, true)
	assert_int(_rules.get_offense()).is_equal(0)
	assert_bool(_machine.is_try()).is_true()
	assert_float(_rules.get_spot_yd()).is_equal(_goal() - 5.0)
	_scores.clear()
	_play_try(TryKind.RUN, _goal())
	assert_array(_scores).contains_exactly([[0, Kind.TRY_RUN, 1, 14, 0]])
