# Tests for scripts/match/match_state_machine.gd. Each test builds its own Events
# bus and machine, so the real Events autoload is untouched. Every legal
# transition is driven both by a direct call and by its Events request signal;
# every request is also tried in every phase where it is illegal.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase
const Outcome := MatchStateMachine.Outcome

var _bus: Node
var _machine: MatchStateMachine
## Everything the machine announced, as strings, in order.
var _log: Array[String] = []


func before_test() -> void:
	_setup()


func after_test() -> void:
	_teardown()


func _setup() -> void:
	_log.clear()
	_bus = EventsScript.new()
	_bus.match_phase_changed.connect(func(phase: int, previous: int, is_try: bool) -> void:
		_log.append("phase:%s>%s%s" % [_name(previous), _name(phase), " try" if is_try else ""]))
	_bus.match_play_resolved.connect(func(outcome: int, was_try: bool) -> void:
		_log.append("resolved:%s%s" % [Outcome.keys()[outcome], " try" if was_try else ""]))
	_bus.match_transition_rejected.connect(func(request: StringName, phase: int) -> void:
		_log.append("rejected:%s@%s" % [request, _name(phase)]))
	_machine = MatchStateMachine.new()
	_machine.events = _bus
	add_child(_machine)


func _teardown() -> void:
	if is_instance_valid(_machine):
		_machine.free()
	if is_instance_valid(_bus):
		_bus.free()


## A new bus and machine, for tests that loop over phases or outcomes.
func _fresh() -> void:
	_teardown()
	_setup()


func _name(phase: int) -> String:
	return Phase.keys()[phase]


## Moves a fresh machine to the given phase through legal requests, then clears the log.
func _go_to(phase: int) -> void:
	var steps: Array[Callable] = [_machine.start_match, _machine.lock_play_calls, _machine.snap_ball, _machine.end_play]
	for i in range(phase):
		assert_bool(steps[i].call()).is_true()
	assert_int(_machine.get_phase()).is_equal(phase)
	_log.clear()


## The four requests, each as a direct call and as its Events signal.
func _requests() -> Dictionary:
	return {
		&"play_calls_locked": [Phase.PLAY_CALL, _machine.lock_play_calls, _bus.match_play_calls_locked.emit],
		&"ball_snapped": [Phase.PRE_SNAP, _machine.snap_ball, _bus.match_ball_snapped.emit],
		&"play_ended": [Phase.LIVE, _machine.end_play, _bus.match_play_ended.emit],
		&"play_outcome_decided": [Phase.WHISTLE, _machine.decide_outcome.bind(Outcome.NORMAL), _bus.match_play_outcome_decided.emit.bind(Outcome.NORMAL)],
	}


# --- Legal transitions ---


func test_starts_in_none_and_not_a_try() -> void:
	assert_int(_machine.get_phase()).is_equal(Phase.NONE)
	assert_bool(_machine.is_try()).is_false()
	assert_array(_log).is_empty()


func test_start_match_enters_play_call() -> void:
	assert_bool(_machine.start_match()).is_true()
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_array(_log).contains_exactly(["phase:NONE>PLAY_CALL"])


func test_play_call_to_pre_snap_by_call() -> void:
	_go_to(Phase.PLAY_CALL)
	assert_bool(_machine.lock_play_calls()).is_true()
	assert_array(_log).contains_exactly(["phase:PLAY_CALL>PRE_SNAP"])


func test_play_call_to_pre_snap_by_signal() -> void:
	_go_to(Phase.PLAY_CALL)
	_bus.match_play_calls_locked.emit()
	assert_int(_machine.get_phase()).is_equal(Phase.PRE_SNAP)
	assert_array(_log).contains_exactly(["phase:PLAY_CALL>PRE_SNAP"])


func test_pre_snap_to_live_by_call() -> void:
	_go_to(Phase.PRE_SNAP)
	assert_bool(_machine.snap_ball()).is_true()
	assert_array(_log).contains_exactly(["phase:PRE_SNAP>LIVE"])


func test_pre_snap_to_live_by_signal() -> void:
	_go_to(Phase.PRE_SNAP)
	_bus.match_ball_snapped.emit()
	assert_int(_machine.get_phase()).is_equal(Phase.LIVE)
	assert_array(_log).contains_exactly(["phase:PRE_SNAP>LIVE"])


func test_live_to_whistle_by_call() -> void:
	_go_to(Phase.LIVE)
	assert_bool(_machine.end_play()).is_true()
	assert_array(_log).contains_exactly(["phase:LIVE>WHISTLE"])


func test_live_to_whistle_by_signal() -> void:
	_go_to(Phase.LIVE)
	_bus.match_play_ended.emit()
	assert_int(_machine.get_phase()).is_equal(Phase.WHISTLE)
	assert_array(_log).contains_exactly(["phase:LIVE>WHISTLE"])


func test_whistle_normal_play_back_to_play_call() -> void:
	_go_to(Phase.WHISTLE)
	assert_bool(_machine.decide_outcome(Outcome.NORMAL)).is_true()
	assert_bool(_machine.is_try()).is_false()
	assert_array(_log).contains_exactly(["resolved:NORMAL", "phase:WHISTLE>PLAY_CALL"])


func test_whistle_turnover_back_to_play_call() -> void:
	_go_to(Phase.WHISTLE)
	assert_bool(_machine.decide_outcome(Outcome.TURNOVER)).is_true()
	assert_bool(_machine.is_try()).is_false()
	assert_array(_log).contains_exactly(["resolved:TURNOVER", "phase:WHISTLE>PLAY_CALL"])


func test_whistle_touchdown_next_play_is_a_try() -> void:
	_go_to(Phase.WHISTLE)
	assert_bool(_machine.decide_outcome(Outcome.TOUCHDOWN)).is_true()
	assert_bool(_machine.is_try()).is_true()
	assert_array(_log).contains_exactly(["resolved:TOUCHDOWN", "phase:WHISTLE>PLAY_CALL try"])


func test_whistle_outcome_by_signal() -> void:
	for outcome: int in Outcome.values():
		_fresh()
		_go_to(Phase.WHISTLE)
		_bus.match_play_outcome_decided.emit(outcome)
		assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
		assert_str(_log[0]).is_equal("resolved:%s" % Outcome.keys()[outcome])


func test_try_runs_through_every_phase_as_a_try() -> void:
	_go_to(Phase.WHISTLE)
	_machine.decide_outcome(Outcome.TOUCHDOWN)
	_machine.lock_play_calls()
	_machine.snap_ball()
	_machine.end_play()
	assert_array(_log).contains_exactly([
		"resolved:TOUCHDOWN", "phase:WHISTLE>PLAY_CALL try",
		"phase:PLAY_CALL>PRE_SNAP try", "phase:PRE_SNAP>LIVE try", "phase:LIVE>WHISTLE try",
	])


func test_after_a_try_every_outcome_restarts_with_a_normal_play() -> void:
	# Includes a touchdown on the try (a successful try, or a defensive return):
	# it must not earn another try.
	for outcome: int in Outcome.values():
		_fresh()
		_go_to(Phase.WHISTLE)
		_machine.decide_outcome(Outcome.TOUCHDOWN)
		_machine.lock_play_calls()
		_machine.snap_ball()
		_machine.end_play()
		_log.clear()
		assert_bool(_machine.decide_outcome(outcome)).is_true()
		assert_bool(_machine.is_try()).is_false()
		assert_array(_log).contains_exactly(["resolved:%s try" % Outcome.keys()[outcome], "phase:WHISTLE>PLAY_CALL"])


func test_full_loop_twice() -> void:
	_go_to(Phase.PLAY_CALL)
	for i in 2:
		_bus.match_play_calls_locked.emit()
		_bus.match_ball_snapped.emit()
		_bus.match_play_ended.emit()
		_bus.match_play_outcome_decided.emit(Outcome.NORMAL)
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_int(_log.size()).is_equal(10)
	assert_bool(_log.any(func(e: String) -> bool: return e.begins_with("rejected"))).is_false()


# --- Illegal transitions ---


func test_every_request_is_rejected_in_every_other_phase() -> void:
	# The period-end phases are covered in match_clock_test.gd.
	for phase: int in range(Phase.WHISTLE + 1):
		for request: StringName in _requests():
			if _requests()[request][0] == phase:
				continue
			for how in [1, 2]:
				_fresh()
				_go_to(phase)
				var entry: Array = _requests()[request]
				var returned: Variant = (entry[how] as Callable).call()
				if how == 1:
					assert_bool(returned).override_failure_message("%s by call in %s" % [request, _name(phase)]).is_false()
				assert_int(_machine.get_phase()).override_failure_message("%s in %s moved the machine" % [request, _name(phase)]).is_equal(phase)
				assert_array(_log).override_failure_message("%s in %s" % [request, _name(phase)]).contains_exactly(["rejected:%s@%s" % [request, _name(phase)]])


func test_start_match_twice_is_rejected() -> void:
	_go_to(Phase.PLAY_CALL)
	assert_bool(_machine.start_match()).is_false()
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_array(_log).contains_exactly(["rejected:start_match@PLAY_CALL"])


func test_start_match_is_rejected_mid_play() -> void:
	for phase: int in [Phase.PRE_SNAP, Phase.LIVE, Phase.WHISTLE]:
		_fresh()
		_go_to(phase)
		assert_bool(_machine.start_match()).is_false()
		assert_int(_machine.get_phase()).is_equal(phase)


func test_unknown_outcome_is_rejected_at_the_whistle() -> void:
	_go_to(Phase.WHISTLE)
	assert_bool(_machine.decide_outcome(99)).is_false()
	_bus.match_play_outcome_decided.emit(-1)
	assert_int(_machine.get_phase()).is_equal(Phase.WHISTLE)
	assert_array(_log).contains_exactly(["rejected:play_outcome_decided@WHISTLE", "rejected:play_outcome_decided@WHISTLE"])


func test_rejection_does_not_change_try_state() -> void:
	_go_to(Phase.WHISTLE)
	_machine.decide_outcome(Outcome.TOUCHDOWN)
	_machine.snap_ball()
	_machine.decide_outcome(Outcome.NORMAL)
	assert_bool(_machine.is_try()).is_true()
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)


# --- Ordering and wiring ---


func test_request_from_a_listener_waits_until_everyone_heard_the_change() -> void:
	# An AI that locks its play the moment PLAY_CALL starts must not make a later
	# listener hear PRE_SNAP before PLAY_CALL.
	_bus.match_phase_changed.connect(func(phase: int, _previous: int, _is_try: bool) -> void:
		if phase == Phase.PLAY_CALL:
			_bus.match_play_calls_locked.emit())
	var heard: Array[int] = []
	_bus.match_phase_changed.connect(func(phase: int, _previous: int, _is_try: bool) -> void:
		heard.append(phase))
	_machine.start_match()
	assert_array(heard).contains_exactly([Phase.PLAY_CALL, Phase.PRE_SNAP])
	assert_int(_machine.get_phase()).is_equal(Phase.PRE_SNAP)


func test_queued_illegal_request_is_still_rejected() -> void:
	_bus.match_phase_changed.connect(func(phase: int, _previous: int, _is_try: bool) -> void:
		if phase == Phase.PLAY_CALL:
			_bus.match_ball_snapped.emit())
	_machine.start_match()
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_array(_log).contains_exactly(["phase:NONE>PLAY_CALL", "rejected:ball_snapped@PLAY_CALL"])


func test_request_from_play_resolved_listener_runs_after_the_phase_change() -> void:
	_bus.match_play_resolved.connect(func(_outcome: int, _was_try: bool) -> void:
		_bus.match_play_calls_locked.emit())
	_go_to(Phase.WHISTLE)
	_machine.decide_outcome(Outcome.TURNOVER)
	assert_array(_log).contains_exactly(["resolved:TURNOVER", "phase:WHISTLE>PLAY_CALL", "phase:PLAY_CALL>PRE_SNAP"])


func test_machine_outside_the_tree_ignores_signals() -> void:
	_go_to(Phase.PLAY_CALL)
	remove_child(_machine)
	_bus.match_play_calls_locked.emit()
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_array(_log).is_empty()
	add_child(_machine)
	_bus.match_play_calls_locked.emit()
	assert_int(_machine.get_phase()).is_equal(Phase.PRE_SNAP)


func test_uses_the_events_autoload_by_default() -> void:
	var machine := MatchStateMachine.new()
	add_child(machine)
	var heard: Array[int] = []
	var listener := func(phase: int, _previous: int, _is_try: bool) -> void: heard.append(phase)
	Events.match_phase_changed.connect(listener)
	machine.start_match()
	Events.match_play_calls_locked.emit()
	Events.match_phase_changed.disconnect(listener)
	machine.free()
	assert_array(heard).contains_exactly([Phase.PLAY_CALL, Phase.PRE_SNAP])


func test_several_queued_requests_run_in_order() -> void:
	_bus.match_phase_changed.connect(func(phase: int, _previous: int, _is_try: bool) -> void:
		if phase == Phase.PLAY_CALL:
			_bus.match_play_calls_locked.emit()
			_bus.match_ball_snapped.emit())
	_machine.start_match()
	assert_int(_machine.get_phase()).is_equal(Phase.LIVE)
	assert_array(_log).contains_exactly(["phase:NONE>PLAY_CALL", "phase:PLAY_CALL>PRE_SNAP", "phase:PRE_SNAP>LIVE"])


func test_queued_request_returns_true_even_if_rejected_later() -> void:
	var returned: Array[bool] = []
	_bus.match_phase_changed.connect(func(phase: int, _previous: int, _is_try: bool) -> void:
		if phase == Phase.PLAY_CALL:
			returned.append(_machine.end_play()))
	_machine.start_match()
	assert_array(returned).contains_exactly([true])
	assert_array(_log).contains_exactly(["phase:NONE>PLAY_CALL", "rejected:play_ended@PLAY_CALL"])


func test_start_match_from_a_listener_is_rejected_after_the_change() -> void:
	_bus.match_phase_changed.connect(func(phase: int, _previous: int, _is_try: bool) -> void:
		if phase == Phase.PLAY_CALL:
			_machine.start_match())
	_machine.start_match()
	assert_array(_log).contains_exactly(["phase:NONE>PLAY_CALL", "rejected:start_match@PLAY_CALL"])


func test_rejection_listener_can_make_a_request() -> void:
	_go_to(Phase.PLAY_CALL)
	_bus.match_transition_rejected.connect(func(_request: StringName, _phase: int) -> void:
		_bus.match_play_calls_locked.emit())
	_machine.snap_ball()
	assert_int(_machine.get_phase()).is_equal(Phase.PRE_SNAP)
	assert_array(_log).contains_exactly(["rejected:ball_snapped@PLAY_CALL", "phase:PLAY_CALL>PRE_SNAP"])


func test_leaving_the_tree_mid_announcement_drops_queued_requests() -> void:
	_bus.match_phase_changed.connect(func(phase: int, _previous: int, _is_try: bool) -> void:
		if phase == Phase.PLAY_CALL:
			_bus.match_play_calls_locked.emit()
			remove_child(_machine))
	_machine.start_match()
	assert_int(_machine.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_array(_log).contains_exactly(["phase:NONE>PLAY_CALL"])


func test_reset_to_game_end_from_play_resolved_is_not_overwritten() -> void:
	_machine.never_end_game = true
	_bus.match_play_resolved.connect(func(_outcome: int, _was_try: bool) -> void:
		_machine.reset_to_phase(Phase.GAME_END))
	_go_to(Phase.WHISTLE)
	_machine.decide_outcome(Outcome.NORMAL)
	assert_int(_machine.get_phase()).is_equal(Phase.GAME_END)
	assert_array(_log).contains_exactly(["resolved:NORMAL", "phase:WHISTLE>GAME_END"])


func test_freeing_events_bus_before_state_machine_exits_tree_cleanly() -> void:
	var bus := EventsScript.new()
	var machine := MatchStateMachine.new()
	machine.events = bus
	add_child(machine)
	bus.free()
	remove_child(machine)
	machine.free()
