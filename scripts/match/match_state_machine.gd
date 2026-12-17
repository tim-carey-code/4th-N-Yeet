# The match flow from docs/gdd/14-godot-technical-architecture.md: four phases
# (PlayCall, PreSnap, Live, Whistle) and three outcomes at the whistle (normal
# play, turnover, touchdown). Every outcome loops back to the next play call; a
# touchdown makes that next play a try, and the play after a try is a normal one
# again ("Try, then restart at own 10").
#
# The machine knows nothing about rendering, players, the ball or the rules. It
# only checks that each request fits the current phase and announces the result:
# - Other systems ask for a transition by emitting a request signal on Events
#   (match_play_calls_locked, match_ball_snapped, match_play_ended,
#   match_play_outcome_decided). The request methods below do the same thing for
#   code that holds the machine.
# - The machine announces every change on Events (match_phase_changed,
#   match_play_resolved) and every refused request (match_transition_rejected).
#
# A request made while a change is being announced (for example an AI that locks
# its play the moment PLAY_CALL starts) waits until every listener has heard the
# change, so listeners always hear phases in order. Such a request method returns
# true because it was only queued; it can still be rejected when it runs, so code
# inside a listener should watch Events.match_transition_rejected, not the return
# value.
#
# Quarter, half and game ends: when a MatchClock is set, the whistle asks it
# whether the quarter just ended. If so, the machine goes to QUARTER_END,
# HALF_END or GAME_END instead of PLAY_CALL. QUARTER_END and HALF_END go on to
# PLAY_CALL when match_period_continued arrives; GAME_END is final. A touchdown
# on the last play of a period still gets its try (Tim, issue #22): the machine
# goes to PLAY_CALL for the try, and the period ends at the try's whistle, when
# the clock (still at 0) reports the end again. With no clock set, the machine
# never ends a period.
#
# Game length modes (issue #123): when a MatchRules is set, it also has a say in
# how the game ends. "First to X" and the mercy rule end it at a whistle (GAME_END
# in place of the period end); a tie when regulation ends goes to QUARTER_END and
# then to overtime, which the rules run with the clock untimed. A touchdown that
# reaches the "First to X" target ends the game at once, without its try.
#
# Downs, lines, possession and scoring are MatchRules (scripts/match/rules.gd).
class_name MatchStateMachine
extends Node

## NONE is before start_match(); the next four are the GDD's phases. The last
## three follow a whistle that ended a period (see the top).
enum Phase { NONE, PLAY_CALL, PRE_SNAP, LIVE, WHISTLE, QUARTER_END, HALF_END, GAME_END }
## What the whistle decided (GDD 14, "What happened?").
enum Outcome { NORMAL, TURNOVER, TOUCHDOWN }

const EventsBus := preload("res://scripts/autoload/events.gd")

## The bus to listen and emit on. Null means the Events autoload; tests pass
## their own. Set it before the machine enters the tree.
var events: EventsBus = null
## The clock that decides when a period ends. Null means no period ever ends.
## Set it before the match starts.
var clock: MatchClock = null
## The rules that decide the game length modes. Null means a timed game with no
## overtime, mercy rule or "First to X". Set it before the match starts.
var rules: MatchRules = null
## When true (Practice / Mini-Games), periods and games never end automatically
## and touchdowns do not trigger tries.
var never_end_game := false

var _phase: Phase = Phase.NONE
var _is_try := false
## True while a phase change or outcome is being announced.
var _announcing := false
var _reset_epoch := 0
## Requests that arrived while announcing, run in order afterwards.
var _pending: Array[Callable] = []
## The bus this machine is connected to, so it can disconnect from the same one.
var _connected_bus: EventsBus = null


func _enter_tree() -> void:
	_connected_bus = _bus()
	_connected_bus.match_play_calls_locked.connect(lock_play_calls)
	_connected_bus.match_ball_snapped.connect(snap_ball)
	_connected_bus.match_play_ended.connect(end_play)
	_connected_bus.match_play_outcome_decided.connect(decide_outcome)
	_connected_bus.match_period_continued.connect(continue_match)


func _exit_tree() -> void:
	# Requests queued during an announcement are dropped with the connections, so
	# nothing runs against a machine that is no longer listening.
	_pending.clear()
	if is_instance_valid(_connected_bus):
		if _connected_bus.match_play_calls_locked.is_connected(lock_play_calls):
			_connected_bus.match_play_calls_locked.disconnect(lock_play_calls)
		if _connected_bus.match_ball_snapped.is_connected(snap_ball):
			_connected_bus.match_ball_snapped.disconnect(snap_ball)
		if _connected_bus.match_play_ended.is_connected(end_play):
			_connected_bus.match_play_ended.disconnect(end_play)
		if _connected_bus.match_play_outcome_decided.is_connected(decide_outcome):
			_connected_bus.match_play_outcome_decided.disconnect(decide_outcome)
		if _connected_bus.match_period_continued.is_connected(continue_match):
			_connected_bus.match_period_continued.disconnect(continue_match)
	_connected_bus = null


func get_phase() -> Phase:
	return _phase


## True when the current play (being called, lined up, run or whistled) is a try
## after a touchdown.
func is_try() -> bool:
	return _is_try


## Starts the first play call. Only works once, from NONE.
func start_match() -> bool:
	return _request(&"start_match", Phase.NONE, _do_start)


## PLAY_CALL -> PRE_SNAP. Also runs on Events.match_play_calls_locked.
## Returns false if rejected now; true if applied, or queued (see the top).
func lock_play_calls() -> bool:
	return _request(&"play_calls_locked", Phase.PLAY_CALL, _change_phase.bind(Phase.PRE_SNAP))


## PRE_SNAP -> LIVE. Also runs on Events.match_ball_snapped.
## Returns false if rejected now; true if applied, or queued (see the top).
func snap_ball() -> bool:
	return _request(&"ball_snapped", Phase.PRE_SNAP, _change_phase.bind(Phase.LIVE))


## LIVE -> WHISTLE. Also runs on Events.match_play_ended.
## Returns false if rejected now; true if applied, or queued (see the top).
func end_play() -> bool:
	return _request(&"play_ended", Phase.LIVE, _change_phase.bind(Phase.WHISTLE))


## WHISTLE -> PLAY_CALL with an Outcome. Also runs on
## Events.match_play_outcome_decided. An unknown outcome is rejected.
## Returns false if rejected now; true if applied, or queued (see the top).
func decide_outcome(outcome: int) -> bool:
	if not Outcome.values().has(outcome):
		if _announcing:
			_pending.append(decide_outcome.bind(outcome))
			return true
		_reject(&"play_outcome_decided")
		return false
	return _request(&"play_outcome_decided", Phase.WHISTLE, _do_resolve.bind(outcome))


## QUARTER_END or HALF_END -> PLAY_CALL. Also runs on
## Events.match_period_continued. Rejected in every other phase, GAME_END too.
## Returns false if rejected now; true if applied, or queued (see the top).
func continue_match() -> bool:
	if _announcing:
		_pending.append(continue_match)
		return true
	if _phase != Phase.QUARTER_END and _phase != Phase.HALF_END:
		_reject(&"period_continued")
		return false
	return _request(&"period_continued", _phase, _change_phase.bind(Phase.PLAY_CALL))


## Forces a transition to phase (used by Practice instant reset and Mini-Game round end).
func reset_to_phase(phase: Phase) -> void:
	_reset_epoch += 1
	_pending.clear()
	_is_try = false
	var was_announcing := _announcing
	_announcing = true
	_change_phase(phase)
	_announcing = was_announcing
	if not was_announcing:
		_run_pending()


## Runs action if the machine is in from_phase, else announces a rejection.
## While a change is being announced the request is queued and checked when it
## runs, so this returns true for it.
func _request(request: StringName, from_phase: Phase, action: Callable) -> bool:
	if _announcing:
		_pending.append(_request.bind(request, from_phase, action))
		return true
	if _phase != from_phase:
		_reject(request)
		return false
	_announcing = true
	action.call()
	_announcing = false
	_run_pending()
	return true


func _do_start() -> void:
	_is_try = false
	# Rules state from an earlier match must not leak: only the mode counts here.
	if clock != null and rules != null:
		clock.untimed = never_end_game or rules.game_length == RulesConfig.GameLength.FIRST_TO
	_change_phase(Phase.PLAY_CALL)


func _do_resolve(outcome: int) -> void:
	var was_try := _is_try
	var period_end := MatchClock.PeriodEnd.NONE
	if clock != null:
		period_end = clock.end_play_and_check()
	# A touchdown on a normal play earns a try; anything after a try restarts.
	# The try is played even when the period just ended; the period ends after it.
	_is_try = outcome == Outcome.TOUCHDOWN and not was_try
	if _is_try:
		period_end = MatchClock.PeriodEnd.NONE
	if rules != null:
		var quarter := clock.get_quarter() if clock != null else 0
		if rules.is_game_over():
			# "First to X" reached: no try, the game is over.
			_is_try = false
			period_end = MatchClock.PeriodEnd.GAME
		else:
			period_end = rules.decide_period_end(period_end, quarter, _is_try) as MatchClock.PeriodEnd
		_sync_clock_mode()
	if never_end_game:
		_is_try = false
		period_end = MatchClock.PeriodEnd.NONE
	var epoch := _reset_epoch
	_bus().match_play_resolved.emit(outcome, was_try)
	if _reset_epoch != epoch:
		return
	match period_end:
		MatchClock.PeriodEnd.QUARTER:
			_change_phase(Phase.QUARTER_END)
		MatchClock.PeriodEnd.HALF:
			_change_phase(Phase.HALF_END)
		MatchClock.PeriodEnd.GAME:
			_change_phase(Phase.GAME_END)
		_:
			_change_phase(Phase.PLAY_CALL)


## The clock has no game clock in "First to X" and in overtime. Set both ways,
## so a clock reused for a second match starts timed again.
func _sync_clock_mode() -> void:
	if clock != null and rules != null:
		clock.untimed = never_end_game or rules.is_untimed()


func _change_phase(phase: Phase) -> void:
	var previous := _phase
	_phase = phase
	_bus().match_phase_changed.emit(phase, previous, _is_try)


func _reject(request: StringName) -> void:
	_bus().match_transition_rejected.emit(request, _phase)


func _run_pending() -> void:
	while not _pending.is_empty() and not _announcing:
		var next: Callable = _pending.pop_front()
		next.call()


func _bus() -> EventsBus:
	if events != null:
		return events
	return get_node("/root/Events") as EventsBus
