# Tests for scripts/match/match_clock.gd and the period-end phases of
# scripts/match/match_state_machine.gd. Each test builds its own Events bus,
# machine and clock, so the real Events autoload is untouched. Time is moved
# with advance(); nothing here waits for real frames.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase
const Outcome := MatchStateMachine.Outcome
const PeriodEnd := MatchClock.PeriodEnd

var _bus: Node
var _machine: MatchStateMachine
var _clock: MatchClock
var _rules: RulesConfig
## play_clock_expired phases and ball_snapped counts heard on the bus.
var _expired: Array[int] = []
var _snaps := 0
var _timeouts_used: Array[Array] = []


func before_test() -> void:
	_setup(100.0)


func after_test() -> void:
	_teardown()


## A match on the default rules, but with quarters of quarter_length seconds.
func _setup(quarter_length: float) -> void:
	_expired.clear()
	_snaps = 0
	_timeouts_used.clear()
	_rules = (load("res://data/rules/default_rules.tres") as RulesConfig).duplicate()
	_rules.quarter_length_sec = quarter_length
	_bus = EventsScript.new()
	_bus.match_play_clock_expired.connect(func(phase: int) -> void: _expired.append(phase))
	_bus.match_ball_snapped.connect(func() -> void: _snaps += 1)
	_bus.match_timeout_used.connect(func(team: int, left: int) -> void: _timeouts_used.append([team, left]))
	_clock = MatchClock.new()
	_clock.events = _bus
	_clock.rules = _rules
	_clock.auto_advance = false
	_machine = MatchStateMachine.new()
	_machine.events = _bus
	_machine.clock = _clock
	# The clock goes in first so it hears every phase change before anyone else.
	add_child(_clock)
	add_child(_machine)
	_machine.start_match()


func _teardown() -> void:
	for node: Node in [_machine, _clock, _bus]:
		if is_instance_valid(node):
			node.free()


func _to_live() -> void:
	_machine.lock_play_calls()
	_machine.snap_ball()


## Snap, let `seconds` of live play run, whistle. Leaves the machine in WHISTLE.
func _play(seconds: float) -> void:
	_to_live()
	_clock.advance(seconds)
	_machine.end_play()


## A whole play: _play, then the outcome. Leaves the machine at the next phase.
func _full_play(seconds: float, outcome: int = Outcome.NORMAL) -> void:
	_play(seconds)
	_machine.decide_outcome(outcome)


# --- Game clock ---


func test_match_starts_with_a_full_quarter_and_timeouts() -> void:
	assert_int(_clock.get_quarter()).is_equal(1)
	assert_float(_clock.get_game_clock_sec()).is_equal(100.0)
	assert_int(_clock.get_timeouts_left(0)).is_equal(2)
	assert_int(_clock.get_timeouts_left(1)).is_equal(2)
	assert_float(_clock.get_play_clock_sec()).is_equal(15.0)


func test_default_quarter_is_three_minutes_from_the_data_file() -> void:
	_teardown()
	_setup(180.0)
	assert_float(_clock.get_game_clock_sec()).is_equal(180.0)


func test_quarter_length_override() -> void:
	_teardown()
	_setup(180.0)
	_machine.free()
	_clock.free()
	_clock = MatchClock.new()
	_clock.events = _bus
	_clock.rules = _rules
	_clock.auto_advance = false
	_clock.quarter_length_override_sec = 120.0
	_machine = MatchStateMachine.new()
	_machine.events = _bus
	_machine.clock = _clock
	add_child(_clock)
	add_child(_machine)
	_machine.start_match()
	assert_float(_clock.get_game_clock_sec()).is_equal(120.0)


func test_game_clock_runs_only_during_live_play() -> void:
	_clock.advance(10.0)  # PLAY_CALL
	assert_float(_clock.get_game_clock_sec()).is_equal(100.0)
	_machine.lock_play_calls()
	_clock.advance(10.0)  # PRE_SNAP
	assert_float(_clock.get_game_clock_sec()).is_equal(100.0)
	_machine.snap_ball()
	_clock.advance(10.0)  # LIVE
	assert_float(_clock.get_game_clock_sec()).is_equal(90.0)
	_machine.end_play()
	_clock.advance(10.0)  # WHISTLE
	assert_float(_clock.get_game_clock_sec()).is_equal(90.0)


func test_runoff_comes_off_the_clock_after_each_play() -> void:
	_full_play(10.0)
	assert_float(_clock.get_game_clock_sec()).is_equal(85.0)  # 100 - 10 - 5
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)


func test_runoff_applies_in_the_last_minute_of_the_first_and_third_quarters() -> void:
	# The exception is for the end of a half only.
	_full_play(45.0)  # 100 - 45 - 5 = 50, inside the last minute of Q1
	assert_float(_clock.get_game_clock_sec()).is_equal(50.0)
	_full_play(10.0)
	assert_float(_clock.get_game_clock_sec()).is_equal(35.0)


func test_no_runoff_in_the_last_minute_of_a_half() -> void:
	_go_to_quarter(2)
	_full_play(30.0)  # 100 - 30 - 5 = 65, more than a minute left
	assert_float(_clock.get_game_clock_sec()).is_equal(65.0)
	_full_play(10.0)  # 55 left at the whistle: no runoff
	assert_float(_clock.get_game_clock_sec()).is_equal(55.0)


func test_runoff_exception_includes_exactly_one_minute_left() -> void:
	_go_to_quarter(2)
	_full_play(40.0)  # 100 - 40 = 60 left at the whistle: no runoff
	assert_float(_clock.get_game_clock_sec()).is_equal(60.0)


func test_no_runoff_in_the_last_minute_of_the_game() -> void:
	_go_to_quarter(4)
	_full_play(45.0)  # 55 left at the whistle
	assert_float(_clock.get_game_clock_sec()).is_equal(55.0)


func test_runoff_never_takes_the_clock_below_zero() -> void:
	_full_play(97.0)  # 3 left at the whistle, runoff takes 3
	assert_float(_clock.get_game_clock_sec()).is_equal(0.0)


# --- Timeouts ---


func test_timeout_during_a_play_cancels_its_runoff() -> void:
	_to_live()
	assert_bool(_clock.call_timeout(0)).is_true()
	assert_bool(_clock.is_timeout_pending()).is_true()
	_clock.advance(10.0)
	_machine.end_play()
	_machine.decide_outcome(Outcome.NORMAL)
	assert_float(_clock.get_game_clock_sec()).is_equal(90.0)
	assert_bool(_clock.is_timeout_pending()).is_false()
	assert_int(_clock.get_timeouts_left(0)).is_equal(1)
	assert_int(_clock.get_timeouts_left(1)).is_equal(2)
	assert_array(_timeouts_used).contains_exactly([[0, 1]])


func test_timeout_at_the_whistle_cancels_its_runoff() -> void:
	_play(10.0)
	assert_bool(_clock.call_timeout(1)).is_true()
	_machine.decide_outcome(Outcome.NORMAL)
	assert_float(_clock.get_game_clock_sec()).is_equal(90.0)


func test_timeout_after_the_whistle_gives_the_runoff_back() -> void:
	_full_play(10.0)
	assert_float(_clock.get_game_clock_sec()).is_equal(85.0)
	assert_bool(_clock.call_timeout(0)).is_true()  # PLAY_CALL
	assert_float(_clock.get_game_clock_sec()).is_equal(90.0)


func test_timeout_on_the_line_gives_the_runoff_back_once() -> void:
	_full_play(10.0)
	_machine.lock_play_calls()
	assert_bool(_clock.call_timeout(0)).is_true()  # PRE_SNAP
	assert_float(_clock.get_game_clock_sec()).is_equal(90.0)
	assert_bool(_clock.call_timeout(0)).is_true()
	assert_float(_clock.get_game_clock_sec()).is_equal(90.0)


func test_runoff_is_charged_again_after_the_next_play() -> void:
	_to_live()
	_clock.call_timeout(0)
	_clock.advance(10.0)
	_machine.end_play()
	_machine.decide_outcome(Outcome.NORMAL)
	_full_play(10.0)
	assert_float(_clock.get_game_clock_sec()).is_equal(75.0)  # 90 - 10 - 5


func test_timeout_in_the_first_play_call_of_a_quarter_adds_no_time() -> void:
	_full_play(97.0)  # runoff takes the last 3 s and ends the quarter
	_machine.continue_match()
	assert_bool(_clock.call_timeout(0)).is_true()
	assert_float(_clock.get_game_clock_sec()).is_equal(100.0)
	_go_to_quarter(3)  # across the half too
	_machine.lock_play_calls()
	assert_bool(_clock.call_timeout(1)).is_true()
	assert_float(_clock.get_game_clock_sec()).is_equal(100.0)


func test_two_timeouts_per_team_per_half() -> void:
	assert_bool(_clock.call_timeout(0)).is_true()
	assert_bool(_clock.call_timeout(0)).is_true()
	assert_bool(_clock.call_timeout(0)).is_false()
	assert_int(_clock.get_timeouts_left(0)).is_equal(0)
	assert_int(_clock.get_timeouts_left(1)).is_equal(2)
	assert_bool(_clock.call_timeout(1)).is_true()
	assert_array(_timeouts_used).contains_exactly([[0, 1], [0, 0], [1, 1]])


func test_timeouts_carry_from_the_first_to_the_second_quarter_and_reset_at_the_half() -> void:
	_clock.call_timeout(0)
	_clock.call_timeout(1)
	_go_to_quarter(2)
	assert_int(_clock.get_timeouts_left(0)).is_equal(1)
	assert_int(_clock.get_timeouts_left(1)).is_equal(1)
	_go_to_quarter(3)
	assert_int(_clock.get_timeouts_left(0)).is_equal(2)
	assert_int(_clock.get_timeouts_left(1)).is_equal(2)


func test_timeout_request_signal_works() -> void:
	_bus.match_timeout_requested.emit(1)
	assert_int(_clock.get_timeouts_left(1)).is_equal(1)


func test_unknown_team_and_wrong_phases_are_refused() -> void:
	assert_bool(_clock.call_timeout(2)).is_false()
	assert_bool(_clock.call_timeout(-1)).is_false()
	assert_int(_clock.get_timeouts_left(5)).is_equal(0)
	_full_play(100.0)  # the quarter ends
	assert_int(_machine.get_phase()).is_equal(Phase.QUARTER_END)
	assert_bool(_clock.call_timeout(0)).is_false()
	assert_int(_clock.get_timeouts_left(0)).is_equal(2)
	assert_array(_timeouts_used).is_empty()


func test_no_timeout_before_the_match_starts() -> void:
	_teardown()
	_setup(100.0)
	var fresh := MatchClock.new()
	fresh.events = _bus
	fresh.rules = _rules
	fresh.auto_advance = false
	add_child(fresh)
	assert_bool(fresh.call_timeout(0)).is_false()
	fresh.free()


# --- Play clock ---


func test_play_clock_starts_at_forty_at_the_whistle() -> void:
	_full_play(10.0)
	assert_float(_clock.get_play_clock_sec()).is_equal(15.0)
	_clock.advance(5.0)
	assert_float(_clock.get_play_clock_sec()).is_equal(10.0)


func test_play_clock_keeps_running_from_play_selection_to_the_line() -> void:
	_clock.advance(10.0)
	_machine.lock_play_calls()
	_clock.advance(2.0)
	assert_float(_clock.get_play_clock_sec()).is_equal(3.0)
	assert_array(_expired).is_empty()
	assert_int(_snaps).is_equal(0)


func test_play_clock_expiring_during_selection_asks_for_the_suggested_play() -> void:
	_clock.advance(14.0)
	assert_array(_expired).is_empty()
	_clock.advance(1.0)
	assert_array(_expired).contains_exactly([Phase.PLAY_CALL])
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	_clock.advance(5.0)  # asked once, not every frame
	assert_array(_expired).contains_exactly([Phase.PLAY_CALL])
	assert_int(_snaps).is_equal(0)


func test_after_the_auto_pick_the_line_gets_the_grace_time() -> void:
	_clock.advance(15.0)
	_machine.lock_play_calls()  # what the play-call screen does after the auto-pick
	assert_float(_clock.get_play_clock_sec()).is_equal(1.5)
	_clock.advance(1.0)
	assert_int(_snaps).is_equal(0)
	_clock.advance(0.5)
	assert_int(_snaps).is_equal(1)
	assert_int(_machine.get_phase()).is_equal(Phase.LIVE)


func test_play_clock_expiring_on_the_line_snaps_the_ball() -> void:
	_clock.advance(5.0)
	_machine.lock_play_calls()
	_clock.advance(9.0)
	assert_int(_snaps).is_equal(0)
	_clock.advance(1.0)
	assert_int(_snaps).is_equal(1)
	assert_array(_expired).is_empty()
	assert_int(_machine.get_phase()).is_equal(Phase.LIVE)


func test_auto_snap_is_asked_for_once() -> void:
	_machine.lock_play_calls()
	_clock.advance(15.0)
	_clock.advance(1.0)
	assert_int(_snaps).is_equal(1)


func test_play_clock_is_back_to_forty_for_the_next_play() -> void:
	_clock.advance(15.0)
	_machine.lock_play_calls()
	_clock.advance(1.5)  # auto snap
	_machine.end_play()
	_machine.decide_outcome(Outcome.NORMAL)
	assert_float(_clock.get_play_clock_sec()).is_equal(15.0)
	_clock.advance(15.0)
	assert_array(_expired).contains_exactly([Phase.PLAY_CALL, Phase.PLAY_CALL])


func test_play_clock_does_not_run_while_live_or_between_periods() -> void:
	_to_live()
	var before := _clock.get_play_clock_sec()
	_clock.advance(10.0)
	assert_float(_clock.get_play_clock_sec()).is_equal(before)
	_clock.advance(0.0)
	_clock.advance(-5.0)
	assert_float(_clock.get_game_clock_sec()).is_equal(90.0)


# --- Quarter, half and game end ---


## Plays quarters to their ends until the machine is at the start of `quarter`.
func _go_to_quarter(quarter: int) -> void:
	while _clock.get_quarter() < quarter:
		_full_play(_clock.get_game_clock_sec())
		assert_bool(_machine.continue_match()).is_true()


func test_quarter_ends_at_the_whistle_after_the_clock_hits_zero() -> void:
	_to_live()
	_clock.advance(100.0)
	assert_float(_clock.get_game_clock_sec()).is_equal(0.0)
	assert_int(_machine.get_phase()).is_equal(Phase.LIVE)  # the play finishes
	_clock.advance(10.0)
	_machine.end_play()
	_machine.decide_outcome(Outcome.NORMAL)
	assert_int(_machine.get_phase()).is_equal(Phase.QUARTER_END)
	assert_int(_clock.get_quarter()).is_equal(1)


func test_quarter_end_continues_into_the_next_quarter_with_a_full_clock() -> void:
	_full_play(100.0)
	assert_int(_machine.get_phase()).is_equal(Phase.QUARTER_END)
	assert_bool(_machine.continue_match()).is_true()
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_int(_clock.get_quarter()).is_equal(2)
	assert_float(_clock.get_game_clock_sec()).is_equal(100.0)
	assert_float(_clock.get_play_clock_sec()).is_equal(15.0)


func test_runoff_can_end_the_quarter() -> void:
	_full_play(97.0)
	assert_int(_machine.get_phase()).is_equal(Phase.QUARTER_END)


func test_end_of_second_quarter_is_the_half() -> void:
	_go_to_quarter(2)
	_full_play(100.0)
	assert_int(_machine.get_phase()).is_equal(Phase.HALF_END)
	assert_int(_clock.get_quarter()).is_equal(2)
	assert_bool(_machine.continue_match()).is_true()
	assert_int(_clock.get_quarter()).is_equal(3)
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)


func test_end_of_fourth_quarter_is_the_game_and_it_is_final() -> void:
	_go_to_quarter(4)
	_full_play(100.0)
	assert_int(_machine.get_phase()).is_equal(Phase.GAME_END)
	assert_int(_clock.get_quarter()).is_equal(4)
	assert_bool(_machine.continue_match()).is_false()
	assert_bool(_machine.lock_play_calls()).is_false()
	assert_int(_machine.get_phase()).is_equal(Phase.GAME_END)


func test_continue_by_signal_and_period_phase_announcements() -> void:
	var log: Array[String] = []
	_bus.match_phase_changed.connect(func(phase: int, previous: int, _t: bool) -> void:
		log.append("%s>%s" % [Phase.keys()[previous], Phase.keys()[phase]]))
	_full_play(100.0)
	_bus.match_period_continued.emit()
	assert_array(log).contains_exactly([
		"PLAY_CALL>PRE_SNAP", "PRE_SNAP>LIVE", "LIVE>WHISTLE",
		"WHISTLE>QUARTER_END", "QUARTER_END>PLAY_CALL"])


func test_continue_is_rejected_in_every_phase_that_is_not_a_break() -> void:
	var rejected: Array[String] = []
	_bus.match_transition_rejected.connect(func(request: StringName, phase: int) -> void:
		rejected.append("%s@%s" % [request, Phase.keys()[phase]]))
	assert_bool(_machine.continue_match()).is_false()  # PLAY_CALL
	_machine.lock_play_calls()
	assert_bool(_machine.continue_match()).is_false()  # PRE_SNAP
	_machine.snap_ball()
	_bus.match_period_continued.emit()  # LIVE
	_machine.end_play()
	assert_bool(_machine.continue_match()).is_false()  # WHISTLE
	assert_array(rejected).contains_exactly([
		"period_continued@PLAY_CALL", "period_continued@PRE_SNAP",
		"period_continued@LIVE", "period_continued@WHISTLE"])


func test_continue_before_the_match_is_rejected() -> void:
	var idle := MatchStateMachine.new()
	idle.events = _bus
	add_child(idle)
	assert_bool(idle.continue_match()).is_false()
	idle.free()


func test_touchdown_on_the_last_play_of_a_period_still_gets_its_try() -> void:
	_full_play(100.0, Outcome.TOUCHDOWN)
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_bool(_machine.is_try()).is_true()
	assert_int(_clock.get_quarter()).is_equal(1)
	# The quarter ends at the try's whistle, whatever the try's outcome.
	_full_play(3.0, Outcome.TOUCHDOWN)
	assert_int(_machine.get_phase()).is_equal(Phase.QUARTER_END)
	assert_bool(_machine.is_try()).is_false()
	_machine.continue_match()
	assert_int(_clock.get_quarter()).is_equal(2)
	assert_bool(_machine.is_try()).is_false()


func test_touchdown_on_the_last_play_of_the_game_still_gets_its_try() -> void:
	for quarter in 3:
		_full_play(100.0)
		_machine.continue_match()
	_full_play(100.0, Outcome.TOUCHDOWN)
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_bool(_machine.is_try()).is_true()
	_full_play(3.0, Outcome.NORMAL)
	assert_int(_machine.get_phase()).is_equal(Phase.GAME_END)


func test_clock_runs_during_a_try_and_takes_its_runoff() -> void:
	_full_play(10.0, Outcome.TOUCHDOWN)
	# 100 - 10 live - 5 runoff.
	assert_float(_clock.get_game_clock_sec()).is_equal(85.0)
	assert_bool(_machine.is_try()).is_true()
	_full_play(4.0)
	assert_float(_clock.get_game_clock_sec()).is_equal(76.0)


func test_touchdown_mid_quarter_still_gets_a_try() -> void:
	_full_play(10.0, Outcome.TOUCHDOWN)
	assert_bool(_machine.is_try()).is_true()


func test_a_machine_without_a_clock_never_ends_a_period() -> void:
	var bare_bus: Node = EventsScript.new()
	var bare := MatchStateMachine.new()
	bare.events = bare_bus
	add_child(bare)
	bare.start_match()
	bare.lock_play_calls()
	bare.snap_ball()
	bare.end_play()
	bare.decide_outcome(Outcome.NORMAL)
	assert_int(bare.get_phase()).is_equal(Phase.PLAY_CALL)
	bare.free()
	bare_bus.free()


func test_clock_numbers_all_come_from_the_rules() -> void:
	_teardown()
	_setup(60.0)
	_rules.runoff_sec = 8.0
	_rules.timeouts_per_half = 3
	_rules.quarters_per_game = 2  # a half is one quarter
	_machine.free()
	_clock.free()
	_clock = MatchClock.new()
	_clock.events = _bus
	_clock.rules = _rules
	_clock.auto_advance = false
	_machine = MatchStateMachine.new()
	_machine.events = _bus
	_machine.clock = _clock
	add_child(_clock)
	add_child(_machine)
	_machine.start_match()
	assert_int(_clock.get_timeouts_left(0)).is_equal(3)
	_full_play(10.0)  # 60 - 10 = 50, in the last minute of the half: no runoff
	assert_float(_clock.get_game_clock_sec()).is_equal(50.0)
	_full_play(50.0)
	assert_int(_machine.get_phase()).is_equal(Phase.HALF_END)


func test_freeing_events_bus_before_clock_exits_tree_cleanly() -> void:
	var bus := EventsScript.new()
	var clock := MatchClock.new()
	clock.events = bus
	clock.auto_advance = false
	add_child(clock)
	bus.free()
	remove_child(clock)
	clock.free()
