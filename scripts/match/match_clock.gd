# The game clock, timeouts and play clock from docs/gdd/03-rules-of-the-game.md
# ("Clocks"). Every number comes from RulesConfig (data/rules/default_rules.tres).
#
# - Game clock: counts down only while the phase is LIVE. When a play ends, the
#   runoff comes off the clock at once, unless a timeout was called for that
#   play or the play ended in the last runoff_exempt_final_sec of a half. The
#   clock never stops a play in progress: a quarter ends at the whistle that
#   follows the clock reaching 0.
#   A try is a normal play here: the clock runs while it is live and the runoff
#   comes off after it (Tim, issue #22).
# - Timeouts: timeouts_per_half per team, reset at the half. One cancels the
#   runoff of the play it was called for (called during the play or at the
#   whistle: no runoff is charged; called after the whistle: the runoff is
#   given back).
# - Play clock: starts at the whistle (when PLAY_CALL begins) and covers play
#   selection and the line. At 0 in PLAY_CALL it announces
#   Events.match_play_clock_expired so the suggested play is picked; at 0 in
#   PRE_SNAP it emits Events.match_ball_snapped. No penalty either way.
#
# Pausing: the clock only moves in _process, so pausing the scene tree (the pause
# menu) stops it. Leave this node's process mode on the default for that.
#
# The clock follows the match through Events.match_phase_changed and is driven
# by advance(delta), which _process calls unless auto_advance is false (tests).
# The MatchStateMachine asks end_play_and_check() at the whistle to learn
# whether a quarter, half or game just ended.
class_name MatchClock
extends Node

## What ended at a whistle. NONE means play on to the next play call.
enum PeriodEnd { NONE, QUARTER, HALF, GAME }

## Two teams, numbered 0 and 1. Which is home or away is up to the caller.
const TEAM_COUNT := 2
const EventsBus := preload("res://scripts/autoload/events.gd")
const DEFAULT_RULES := "res://data/rules/default_rules.tres"

## The bus to listen and emit on. Null means the Events autoload; tests pass
## their own. Set it before the clock enters the tree.
var events: EventsBus = null
## The numbers to use. Null loads data/rules/default_rules.tres.
var rules: RulesConfig = null
## Set above 0 to use this quarter length instead of the rules' (the game
## length option). Set it before the match starts.
var quarter_length_override_sec := 0.0
## True when there is no game clock: "First to X" and overtime. The game clock
## stays at 0, no runoff is charged and no period ever ends by the clock; the
## play clock still runs. Set by the MatchStateMachine (from the MatchRules).
var untimed := false
## False to stop _process from advancing the clock (tests call advance()).
var auto_advance := true
## False disables the play clock countdown (used in Practice mode).
var play_clock_enabled := true

var _phase: int = MatchStateMachine.Phase.NONE
var _quarter := 1
var _game_clock := 0.0
var _play_clock := 0.0
var _timeouts_left: Array[int] = [0, 0]
## A timeout was called for the play that is live or just whistled.
var _timeout_pending := false
## Runoff taken at the last whistle, which a timeout called afterwards gives back.
var _runoff_charged := 0.0
## The play clock ran out in PLAY_CALL and the suggested play was requested.
var _auto_picked := false
## The auto snap was requested for this PRE_SNAP, so it is asked for only once.
var _snap_sent := false
var _connected_bus: EventsBus = null


func _enter_tree() -> void:
	if rules == null:
		rules = load(DEFAULT_RULES) as RulesConfig
	_connected_bus = _bus()
	_connected_bus.match_phase_changed.connect(_on_phase_changed)
	_connected_bus.match_timeout_requested.connect(call_timeout)


func _exit_tree() -> void:
	if is_instance_valid(_connected_bus):
		if _connected_bus.match_phase_changed.is_connected(_on_phase_changed):
			_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		if _connected_bus.match_timeout_requested.is_connected(call_timeout):
			_connected_bus.match_timeout_requested.disconnect(call_timeout)
	_connected_bus = null


func _process(delta: float) -> void:
	if auto_advance:
		advance(delta)


## Moves the clocks on by delta seconds, according to the current phase.
func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	match _phase:
		MatchStateMachine.Phase.LIVE:
			if not untimed:
				_game_clock = maxf(_game_clock - delta, 0.0)
		MatchStateMachine.Phase.PLAY_CALL:
			if not play_clock_enabled or _auto_picked:
				return
			_play_clock = maxf(_play_clock - delta, 0.0)
			if _play_clock <= 0.0:
				_auto_picked = true
				_bus().match_play_clock_expired.emit(_phase)
		MatchStateMachine.Phase.PRE_SNAP:
			if not play_clock_enabled:
				return
			_play_clock = maxf(_play_clock - delta, 0.0)
			if _play_clock <= 0.0 and not _snap_sent:
				_snap_sent = true
				_bus().match_ball_snapped.emit()


## Quarter now being played (1 to quarters_per_game). Stays on the quarter that
## just ended during QUARTER_END, HALF_END and GAME_END.
func get_quarter() -> int:
	return _quarter


## Seconds left in the quarter.
func get_game_clock_sec() -> float:
	return _game_clock


## Seconds left on the play clock.
func get_play_clock_sec() -> float:
	return _play_clock


## Timeouts a team (0 or 1) has left in this half.
func get_timeouts_left(team: int) -> int:
	if team < 0 or team >= TEAM_COUNT:
		return 0
	return _timeouts_left[team]


## True when a timeout was called for the play now live or just whistled, so
## its runoff will not be charged.
func is_timeout_pending() -> bool:
	return _timeout_pending


## True when call_timeout(team) would be accepted now (the team has one left,
## the phase allows it and the quarter has time left). The pause menu (#122)
## lists Timeout only when this is true.
func can_call_timeout(team: int) -> bool:
	if team < 0 or team >= TEAM_COUNT or _timeouts_left[team] <= 0:
		return false
	if _phase == MatchStateMachine.Phase.NONE or _phase > MatchStateMachine.Phase.WHISTLE:
		return false
	return _game_clock > 0.0


## Calls a timeout for a team. Also runs on Events.match_timeout_requested.
## Allowed in PLAY_CALL, PRE_SNAP, LIVE and WHISTLE while the team has one left
## and the quarter has time left. Returns false (and changes nothing) otherwise.
func call_timeout(team: int) -> bool:
	if not can_call_timeout(team):
		return false
	var phase := _phase
	_timeouts_left[team] -= 1
	if phase == MatchStateMachine.Phase.LIVE or phase == MatchStateMachine.Phase.WHISTLE:
		_timeout_pending = true
	else:
		_game_clock += _runoff_charged
		_runoff_charged = 0.0
	_bus().match_timeout_used.emit(team, _timeouts_left[team])
	return true


## Called by the MatchStateMachine at the whistle, once the play is resolved.
## Applies the runoff and says what ended. After a non-NONE result the machine
## goes to QUARTER_END, HALF_END or GAME_END instead of PLAY_CALL.
func end_play_and_check() -> PeriodEnd:
	_runoff_charged = 0.0
	if untimed:
		_timeout_pending = false
		return PeriodEnd.NONE
	if not _timeout_pending and not _is_runoff_exempt():
		_runoff_charged = minf(rules.runoff_sec, _game_clock)
		_game_clock -= _runoff_charged
	_timeout_pending = false
	if _game_clock > 0.0:
		return PeriodEnd.NONE
	if _quarter >= rules.quarters_per_game:
		return PeriodEnd.GAME
	if _quarter == _quarters_per_half():
		return PeriodEnd.HALF
	return PeriodEnd.QUARTER


func _is_runoff_exempt() -> bool:
	return _is_last_quarter_of_half() and _game_clock <= rules.runoff_exempt_final_sec


func _is_last_quarter_of_half() -> bool:
	return _quarter == _quarters_per_half() or _quarter == rules.quarters_per_game


func _quarters_per_half() -> int:
	return rules.quarters_per_game / 2


func _on_phase_changed(phase: int, previous: int, _is_try: bool) -> void:
	_phase = phase
	match phase:
		MatchStateMachine.Phase.PLAY_CALL:
			if previous == MatchStateMachine.Phase.NONE:
				_start_match()
			elif previous == MatchStateMachine.Phase.QUARTER_END or previous == MatchStateMachine.Phase.HALF_END:
				_start_next_quarter(previous == MatchStateMachine.Phase.HALF_END)
			_play_clock = rules.play_clock_sec
			_auto_picked = false
		MatchStateMachine.Phase.PRE_SNAP:
			_snap_sent = false
			if _auto_picked:
				_play_clock = rules.play_clock_after_auto_pick_sec
		MatchStateMachine.Phase.LIVE:
			_runoff_charged = 0.0


func _start_match() -> void:
	_quarter = 1
	_game_clock = 0.0 if untimed else _quarter_length()
	_reset_timeouts()


func _start_next_quarter(new_half: bool) -> void:
	_quarter += 1
	_runoff_charged = 0.0
	_game_clock = 0.0 if untimed else _quarter_length()
	if new_half:
		_reset_timeouts()


func _reset_timeouts() -> void:
	_timeouts_left = [rules.timeouts_per_half, rules.timeouts_per_half]


func _quarter_length() -> float:
	if quarter_length_override_sec > 0.0:
		return quarter_length_override_sec
	return rules.quarter_length_sec


func _bus() -> EventsBus:
	if events != null:
		return events
	return get_node("/root/Events") as EventsBus
