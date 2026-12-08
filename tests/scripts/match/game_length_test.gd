# Tests for the game length modes in scripts/match/rules.gd and
# match_state_machine.gd (issue #123): overtime, "First to X" and the mercy rule.
# Plays whole scripted games through a real clock, state machine and rules on a
# private Events bus.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase
const CAPSULE := "res://data/arenas/capsule_7v7.tres"
## A play of this many seconds ends a quarter.
const QUARTER_SEC := 4.0

var _bus: Node
var _clock: MatchClock
var _machine: MatchStateMachine
var _rules: MatchRules
var _config: RulesConfig
var _arena: ArenaData
var _phases: Array[int] = []


func after_test() -> void:
	for node: Variant in [_rules, _machine, _clock, _bus]:
		if is_instance_valid(node):
			(node as Node).free()


func _start(game_length := RulesConfig.GameLength.TIMED, mercy := false, first_to := 21) -> void:
	_phases.clear()
	_config = load("res://data/rules/default_rules.tres").duplicate() as RulesConfig
	_config.runoff_sec = 0.0
	_arena = load(CAPSULE) as ArenaData
	_bus = EventsScript.new()
	_bus.match_phase_changed.connect(func(phase: int, _p: int, _t: bool) -> void: _phases.append(phase))
	_clock = MatchClock.new()
	_clock.events = _bus
	_clock.rules = _config
	_clock.auto_advance = false
	_clock.quarter_length_override_sec = QUARTER_SEC
	add_child(_clock)
	_machine = MatchStateMachine.new()
	_machine.events = _bus
	_machine.clock = _clock
	add_child(_machine)
	_rules = MatchRules.new()
	_rules.events = _bus
	_rules.rules = _config
	_rules.arena = _arena
	add_child(_rules)
	_rules.game_length = game_length
	_rules.mercy_enabled = mercy
	_rules.first_to_points = first_to
	_machine.rules = _rules
	_machine.start_match()


## One play: call, snap, run seconds_live, whistle, then spot the ball. Goes on
## through a quarter or half break, so the next call is ready to be made.
func _play(spot_yd: float, defense_has_ball := false, seconds_live := 0.05) -> void:
	_machine.lock_play_calls()
	_machine.snap_ball()
	_clock.advance(seconds_live)
	_machine.end_play()
	_rules.spot_ball(spot_yd, defense_has_ball)
	if _machine.get_phase() == Phase.QUARTER_END or _machine.get_phase() == Phase.HALF_END:
		_machine.continue_match()


func _goal() -> float:
	return _arena.field_length_yd


## The offense scores a touchdown and its run try.
func _score_with_try() -> void:
	_play(_goal() + 1.0)
	_play(_goal() + 1.0)


## Four failed downs: the ball ends up with the other team.
func _fail_downs() -> void:
	for i in 4:
		_play(_rules.get_spot_yd() + 0.1)


## Plays out regulation tied 7 to 7 (one touchdown and try each).
func _tie_in_regulation() -> void:
	_score_with_try()  # team 0
	_score_with_try()  # team 1
	assert_int(_rules.get_score(0)).is_equal(_rules.get_score(1))
	while _machine.get_phase() != Phase.GAME_END and not _rules.is_overtime() and _clock.get_quarter() <= 4:
		_play(_rules.get_spot_yd() + 0.1, false, QUARTER_SEC)
		# A short gain that ends a period; possession changes are irrelevant.


func test_data_has_mode_numbers() -> void:
	var rules: RulesConfig = load("res://data/rules/default_rules.tres")
	assert_int(rules.game_length).is_equal(RulesConfig.GameLength.TIMED)
	assert_bool(rules.mercy_rule_enabled).is_false()
	assert_int(rules.mercy_lead_points).is_equal(35)
	assert_int(rules.mercy_after_quarter).is_equal(3)
	assert_float(rules.overtime_spot_yd).is_equal(30.0)
	assert_int(rules.first_to_points).is_equal(21)


# --- Overtime ---

func test_tie_at_the_end_of_regulation_goes_to_overtime() -> void:
	_start()
	_tie_in_regulation()
	assert_bool(_rules.is_overtime()).is_true()
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_bool(_clock.untimed).is_true()
	assert_float(_clock.get_game_clock_sec()).is_equal(0.0)


func test_a_lead_at_the_end_of_regulation_ends_the_game() -> void:
	_start()
	_score_with_try()
	while _machine.get_phase() != Phase.GAME_END and _clock.get_quarter() <= 4:
		_play(_rules.get_spot_yd() + 0.1, false, QUARTER_SEC)
	assert_int(_machine.get_phase()).is_equal(Phase.GAME_END)
	assert_bool(_rules.is_overtime()).is_false()


func test_overtime_starts_at_the_opponent_30_for_the_team_that_did_not_open() -> void:
	_start()
	_tie_in_regulation()
	assert_int(_rules.get_offense()).is_equal(1)  # first_offense is 0
	assert_float(_rules.get_spot_yd()).is_equal(_goal() - 30.0)
	assert_int(_rules.get_down()).is_equal(1)


func test_overtime_has_no_game_clock_but_runs_the_play_clock() -> void:
	_start()
	_tie_in_regulation()
	_machine.lock_play_calls()
	_machine.snap_ball()
	_clock.advance(30.0)
	assert_float(_clock.get_game_clock_sec()).is_equal(0.0)
	_machine.end_play()
	_rules.spot_ball(_rules.get_spot_yd() + 1.0, false)
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_float(_clock.get_play_clock_sec()).is_equal(_config.play_clock_sec)
	_clock.advance(_config.play_clock_sec + 1.0)
	assert_float(_clock.get_play_clock_sec()).is_equal(0.0)


func test_overtime_touchdown_then_try_hands_the_other_team_its_turn() -> void:
	_start()
	_tie_in_regulation()
	_score_with_try()  # team 1: 8
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_int(_rules.get_offense()).is_equal(0)
	assert_float(_rules.get_spot_yd()).is_equal(_goal() - 30.0)


func test_overtime_ends_when_one_team_leads_after_equal_turns() -> void:
	_start()
	_tie_in_regulation()
	_score_with_try()  # team 1 scores
	_fail_downs()  # team 0 fails
	assert_int(_machine.get_phase()).is_equal(Phase.GAME_END)
	assert_int(_rules.get_score(1)).is_greater(_rules.get_score(0))


func test_overtime_does_not_end_after_the_first_turn() -> void:
	_start()
	_tie_in_regulation()
	_score_with_try()
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_bool(_rules.is_game_over()).is_false()


func test_overtime_tied_after_both_turns_plays_another_round() -> void:
	_start()
	_tie_in_regulation()
	_fail_downs()  # team 1 stops
	assert_int(_rules.get_offense()).is_equal(0)
	_fail_downs()  # team 0 stops
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_bool(_rules.is_overtime()).is_true()
	assert_int(_rules.get_offense()).is_equal(1)
	assert_float(_rules.get_spot_yd()).is_equal(_goal() - 30.0)
	_score_with_try()
	_score_with_try()  # team 0 answers, round two tied again
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	_fail_downs()
	_score_with_try()
	assert_int(_machine.get_phase()).is_equal(Phase.GAME_END)


func test_overtime_interception_ends_the_turn() -> void:
	_start()
	_tie_in_regulation()
	_play(_rules.get_spot_yd() - 5.0, true)  # team 1's pass is picked, no return
	assert_int(_rules.get_offense()).is_equal(0)
	assert_float(_rules.get_spot_yd()).is_equal(_goal() - 30.0)


func test_overtime_defensive_touchdown_with_its_try_decides_the_game() -> void:
	_start()
	_tie_in_regulation()
	_play(0.0, true)  # team 0 returns a takeaway to the end zone
	_play(0.0, true)  # and the try
	assert_int(_machine.get_phase()).is_equal(Phase.GAME_END)
	assert_int(_rules.get_score(0)).is_greater(_rules.get_score(1))


func test_a_full_simulated_game_goes_to_overtime_and_ends() -> void:
	_start()
	_tie_in_regulation()
	var plays := 0
	while _machine.get_phase() != Phase.GAME_END and plays < 200:
		_fail_downs()
		plays += 4
		if _machine.get_phase() == Phase.GAME_END:
			break
		_score_with_try()
		plays += 2
	assert_int(_machine.get_phase()).is_equal(Phase.GAME_END)
	assert_bool(_phases.has(Phase.QUARTER_END)).is_true()
	assert_int(_rules.get_score(0)).is_not_equal(_rules.get_score(1))


# --- First to X ---

func test_first_to_has_no_game_clock() -> void:
	_start(RulesConfig.GameLength.FIRST_TO)
	assert_bool(_clock.untimed).is_true()
	_play(_rules.get_spot_yd() + 1.0, false, 100.0)
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_float(_clock.get_game_clock_sec()).is_equal(0.0)


func test_first_to_ends_the_game_when_the_target_is_reached() -> void:
	_start(RulesConfig.GameLength.FIRST_TO, false, 21)
	# 7 a touchdown with its try: 7, 14, 21 for team 0; team 1 gets the ball in between.
	_score_with_try()
	assert_int(_rules.get_score(0)).is_equal(7)
	_fail_downs()  # team 1 stops
	assert_int(_rules.get_offense()).is_equal(0)
	_score_with_try()
	assert_int(_rules.get_score(0)).is_equal(14)
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	_fail_downs()
	_play(_goal() + 1.0)  # touchdown: 20, the try is still to come
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	_play(_goal() + 1.0)  # try: 21
	assert_int(_rules.get_score(0)).is_equal(21)
	assert_int(_machine.get_phase()).is_equal(Phase.GAME_END)


func test_first_to_target_by_touchdown_skips_the_try() -> void:
	_start(RulesConfig.GameLength.FIRST_TO, false, 6)
	_play(_goal() + 1.0)
	assert_int(_machine.get_phase()).is_equal(Phase.GAME_END)
	assert_bool(_machine.is_try()).is_false()
	assert_int(_rules.get_score(0)).is_equal(6)


func test_first_to_counts_a_defensive_score() -> void:
	_start(RulesConfig.GameLength.FIRST_TO, false, 6)
	_play(0.0, true)  # takeaway returned for a touchdown by team 1
	assert_int(_machine.get_phase()).is_equal(Phase.GAME_END)
	assert_int(_rules.get_score(1)).is_equal(6)


func test_first_to_never_goes_to_overtime() -> void:
	_start(RulesConfig.GameLength.FIRST_TO, false, 21)
	for i in 30:
		_play(_rules.get_spot_yd() + 0.1)
	assert_bool(_rules.is_overtime()).is_false()
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)


func test_a_full_simulated_first_to_game() -> void:
	_start(RulesConfig.GameLength.FIRST_TO, false, 28)
	var rounds := 0
	while _machine.get_phase() != Phase.GAME_END and rounds < 60:
		_score_with_try()
		if _machine.get_phase() == Phase.GAME_END:
			break
		_fail_downs()
		rounds += 1
	assert_int(_machine.get_phase()).is_equal(Phase.GAME_END)
	assert_int(maxi(_rules.get_score(0), _rules.get_score(1))).is_greater_equal(28)
	assert_int(_rules.get_score(1)).is_equal(0)  # team 1 never had the points


# --- Mercy rule ---

## Team 0 scores five touchdowns with tries (35 points) while team 1 stops.
func _build_lead_of_35() -> void:
	for i in 5:
		_score_with_try()
		if i < 4:
			_fail_downs()


func test_mercy_rule_is_off_by_default() -> void:
	_start()
	assert_bool(_rules.mercy_enabled).is_false()
	_build_lead_of_35()
	# Plays on through quarter 3 and into 4 without ending.
	while _clock.get_quarter() < 4:
		_play(_rules.get_spot_yd() + 0.1, false, QUARTER_SEC)
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)


func test_mercy_rule_does_not_end_the_game_before_the_end_of_quarter_3() -> void:
	_start(RulesConfig.GameLength.TIMED, true)
	_build_lead_of_35()
	assert_int(_rules.get_score(0)).is_equal(35)
	assert_int(_clock.get_quarter()).is_less(4)
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)


func test_mercy_rule_ends_the_game_after_the_third_quarter() -> void:
	_start(RulesConfig.GameLength.TIMED, true)
	_build_lead_of_35()
	while _machine.get_phase() != Phase.GAME_END and _clock.get_quarter() <= 3:
		_play(_rules.get_spot_yd() + 0.1, false, QUARTER_SEC)
	assert_int(_machine.get_phase()).is_equal(Phase.GAME_END)
	assert_int(_clock.get_quarter()).is_equal(3)


func test_mercy_rule_needs_the_full_lead() -> void:
	_start(RulesConfig.GameLength.TIMED, true)
	for i in 4:
		_score_with_try()
		_fail_downs()
	assert_int(_rules.get_score(0)).is_equal(28)
	for i in 12:
		if _machine.get_phase() == Phase.GAME_END:
			break
		_play(_rules.get_spot_yd() + 0.1, false, QUARTER_SEC)
	# The 28-point lead never reached 35: the game ended by the clock in quarter 4.
	assert_int(_clock.get_quarter()).is_equal(4)


func test_mercy_rule_in_quarter_4_ends_at_the_whistle_of_the_play_that_reaches_it() -> void:
	_start(RulesConfig.GameLength.TIMED, true)
	for i in 4:
		_score_with_try()
		_fail_downs()
	while _clock.get_quarter() < 4:
		_play(_rules.get_spot_yd() + 0.1, false, QUARTER_SEC)
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	_fail_downs()
	_score_with_try()  # 35 reached with the try
	assert_int(_machine.get_phase()).is_equal(Phase.GAME_END)


func test_mercy_rule_waits_for_the_try_after_a_touchdown() -> void:
	_start(RulesConfig.GameLength.TIMED, true)
	for i in 4:
		_score_with_try()
		_fail_downs()
	while _clock.get_quarter() < 4:
		_play(_rules.get_spot_yd() + 0.1, false, QUARTER_SEC)
	_fail_downs()
	_play(_goal() + 1.0)  # touchdown: 34, lead short of 35 until the try
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_bool(_machine.is_try()).is_true()


# --- Settings ---

func test_apply_settings_reads_the_options() -> void:
	_start()
	var settings := GameSettingsFake.new()
	settings.values = {&"game_length": &"first_to", &"first_to_points": 35, &"mercy_rule": true}
	_rules.apply_settings(settings)
	settings.free()
	assert_int(_rules.game_length).is_equal(RulesConfig.GameLength.FIRST_TO)
	assert_int(_rules.first_to_points).is_equal(35)
	assert_bool(_rules.mercy_enabled).is_true()


func test_default_settings_have_the_option_names() -> void:
	var defaults: SettingsDefaults = load("res://data/settings/default_settings.tres")
	var gameplay: Dictionary = defaults.values[&"gameplay"]
	assert_that(gameplay[&"game_length"]).is_equal(&"timed")
	assert_that(gameplay[&"first_to_points"]).is_equal(21)
	assert_that(gameplay[&"mercy_rule"]).is_equal(false)


class GameSettingsFake extends Node:
	var values: Dictionary = {}

	func has_setting(_section: StringName, key: StringName) -> bool:
		return values.has(key)

	func get_value(_section: StringName, key: StringName) -> Variant:
		return values[key]


func test_a_reused_clock_is_timed_again_in_the_next_match() -> void:
	_start(RulesConfig.GameLength.FIRST_TO)
	assert_bool(_clock.untimed).is_true()
	_rules.game_length = RulesConfig.GameLength.TIMED
	var fresh := MatchStateMachine.new()
	fresh.events = _bus
	fresh.clock = _clock
	fresh.rules = _rules
	add_child(fresh)
	fresh.start_match()  # the first machine is still in PLAY_CALL, so this is a new start
	assert_bool(_clock.untimed).is_false()
	fresh.free()
